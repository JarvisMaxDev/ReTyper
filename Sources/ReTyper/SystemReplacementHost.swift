import Cocoa
import Carbon.HIToolbox

/// Real side effects of one replacement: key presses, the general pasteboard and read-only
/// Accessibility queries. Create one per hotkey; call it from a background queue.
final class SystemReplacementHost: ReplacementHost, EditorMetadataHost {
    private let pid: pid_t
    private let startKeyDownCount: Int
    private let startRevision: Int?
    private var editorContext: EditorFocusContext?
    /// The field the operation started in; nil when the application does not identify it reliably.
    private var startField: AXUIElement?
    private var copiedText: String?
    private let clipboard = ClipboardSession { KeyboardMonitor.shared?.clipboardShortcutCount }

    init(pid: pid_t, keyDownCount: Int) {
        self.pid = pid
        startKeyDownCount = keyDownCount
        startRevision = KeyboardMonitor.shared?.contextRevision
    }

    func selection() -> TextSelection? {
        if let selection = selectionInStartField() { return selection }
        // Electron apps expose text fields only after a request; give the tree a moment.
        guard FocusedText.requestAccessibility(pid: pid) else { return nil }
        let deadline = ProcessInfo.processInfo.systemUptime + 0.3
        while ProcessInfo.processInfo.systemUptime < deadline {
            usleep(20_000)
            if let selection = selectionInStartField() { return selection }
        }
        return nil
    }

    private func selectionInStartField() -> TextSelection? {
        guard let selection = FocusedText.selection() else { return nil }
        startField = FocusedText.stableFocusedElement()
        return selection
    }

    func settledSelectionLength(expected: Int?) -> Int? {
        guard var length = FocusedText.selection()?.length else {
            usleep(100_000) // 0.9.0 timing for fields that do not report a selection
            return nil
        }
        let isSettled: (Int) -> Bool = { length in expected.map { length == $0 } ?? (length > 0) }
        let deadline = ProcessInfo.processInfo.systemUptime + (expected == nil ? 0.4 : 0.5)
        while !isSettled(length), ProcessInfo.processInfo.systemUptime < deadline {
            usleep(10_000)
            guard let next = FocusedText.selection()?.length else { return nil }
            length = next
        }
        return length
    }

    func isSecureField() -> Bool {
        // Editors copy an explicitly selected field; a global secure-input owner may belong
        // to another application. Typed terminal recording keeps its separate global guard.
        FocusedText.isSecure()
    }

    func press(_ key: EditingKey) {
        guard contextIsUnchanged(), recipientIsUnchanged() else { return }
        switch key {
        case .selectToLineStart:
            KeyboardMonitor.press(keyCode: CGKeyCode(kVK_LeftArrow), flags: [.maskCommand, .maskShift])
        case .shrinkSelectionFromStart(let count):
            for _ in 0..<count {
                guard contextIsUnchanged(), recipientIsUnchanged() else { return }
                KeyboardMonitor.press(keyCode: CGKeyCode(kVK_RightArrow), flags: .maskShift, holdMicroseconds: 1_000)
            }
        case .collapseToEnd:
            KeyboardMonitor.press(keyCode: CGKeyCode(kVK_RightArrow))
        }
    }

    func copySelection() -> String? {
        guard contextIsUnchanged(), recipientIsUnchanged() else { return nil }
        let before = onMain { clipboard.prepareForCopy() }
        KeyboardMonitor.press(keyCode: CGKeyCode(kVK_ANSI_C), flags: .maskCommand)

        // A native Copy can be followed by a second renderer write (for example OpenChamber).
        // Do not publish the replacement until the latest copy generation has settled.
        var copy = ClipboardCopyStability(initialChangeCount: before)
        var sawChange = false
        let deadline = ProcessInfo.processInfo.systemUptime + 0.35
        while ProcessInfo.processInfo.systemUptime < deadline {
            usleep(10_000)
            let state = onMain { () -> (count: Int, text: String?) in
                let pasteboard = NSPasteboard.general
                let count = pasteboard.changeCount
                let text = pasteboard.string(forType: .string)
                // Do not combine a value from one generation with another generation's count.
                let state = pasteboard.changeCount == count ? (count, text) : (pasteboard.changeCount, nil)
                if state.0 != before { clipboard.expectedChangeCount = state.0 }
                return state
            }
            if state.count != before { sawChange = true }
            if copy.observe(changeCount: state.count, hasText: state.text != nil,
                            now: ProcessInfo.processInfo.systemUptime) {
                copiedText = state.text
                return state.text
            }
        }
        Logger.shared.log(sawChange ? "Copy did not settle with text" : "Copy did not change the pasteboard")
        return nil
    }

    func paste(_ text: String) -> Bool {
        guard let copiedText, contextIsUnchanged(), recipientIsUnchanged(),
              onMain({ clipboard.replaceCopy(of: copiedText, with: text) }),
              contextIsUnchanged(), recipientIsUnchanged(),
              onMain({ NSPasteboard.general.changeCount == clipboard.expectedChangeCount }) else { return false }
        KeyboardMonitor.press(keyCode: CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
        onMain { clipboard.didPaste() }
        return true
    }

    /// An application can move the focus itself, without a key press or a click. Only a proven
    /// change counts: a field that does not answer must not cancel ordinary replacements.
    private func recipientIsUnchanged() -> Bool {
        guard let current = FocusedText.focusedElement() else { return true }
        if FocusedText.isSecure(current) { return false }
        return startField.map { CFEqual($0, current) } ?? true
    }

    func contextIsUnchanged() -> Bool {
        let unchanged = onMain {
            NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
                && KeyboardMonitor.shared?.userKeyDownCount == startKeyDownCount
                && KeyboardMonitor.shared?.contextRevision == startRevision
        }
        return unchanged && (editorContext?.isCurrent() ?? true)
    }

    /// Restricts the metadata exception to a concrete, non-terminal VS Code editor field.
    /// A freshly started editor has no focused field until its accessibility tree is requested.
    func bindVSCodeEditor() -> Bool {
        if FocusedText.focusedElement() == nil {
            _ = FocusedText.requestAccessibility(pid: pid)
            let ready = EditorFieldWait.run(
                isBuilding: { FocusedText.isBuildingAccessibility(pid: pid) },
                hasField: { FocusedText.focusedElement() != nil },
                contextIsUnchanged: contextIsUnchanged,
                pause: { usleep(20_000) })
            Logger.shared.log("Editor accessibility: \(ready ? "ready" : "not ready")")
            guard ready else { return false }
        }
        guard contextIsUnchanged(), !isSecureField(),
              let context = EditorFocusContext.capture(pid: pid) else { return false }
        editorContext = context
        return contextIsUnchanged()
    }

    func copyEditorSelection() -> EditorCopy {
        guard editorContext != nil, contextIsUnchanged(), !isSecureField() else { return .unavailable }
        let initial = onMain { () -> (Int, UUID?) in
            let pb = NSPasteboard.general
            let before = clipboard.prepareForCopy()
            let previous = pb.data(forType: .init("org.chromium.web-custom-data")).flatMap(EditorCopyMetadata.decode)?.id
            return (before, previous)
        }
        guard contextIsUnchanged(), !isSecureField() else { return .unavailable }
        KeyboardMonitor.press(keyCode: CGKeyCode(kVK_ANSI_C), flags: .maskCommand)
        let deadline = ProcessInfo.processInfo.systemUptime + 0.35
        var cancelled = false
        while ProcessInfo.processInfo.systemUptime < deadline {
            usleep(10_000)
            // Copy was already sent. Observe its clipboard generation even after cancellation
            // so restoreClipboard can undo our copy without overwriting a later foreign copy.
            let copied = onMain { () -> EditorCopy? in
                let pb = NSPasteboard.general
                let count = pb.changeCount
                guard count != initial.0, let items = pb.pasteboardItems, items.count == 1,
                      let source = items[0].string(forType: .init("org.chromium.source-url")),
                      source.hasPrefix("vscode-file://vscode-app/") else { return nil }
                let metadata = items[0].data(forType: .init("org.chromium.web-custom-data")).flatMap(EditorCopyMetadata.decode)
                let text = items[0].string(forType: .string)
                guard pb.changeCount == count else { return nil }
                // Only restore a clipboard generation carrying the editor's source marker.
                clipboard.expectedChangeCount = count
                guard let metadata, metadata.id != initial.1, let text else { return nil }
                return metadata.isFromEmptySelection ? .empty : .selection(text)
            }
            if !contextIsUnchanged() || isSecureField() { cancelled = true }
            if let copied { return cancelled ? .unavailable : copied }
        }
        return .unavailable
    }

    func pasteEditorText(_ text: String) -> Bool {
        guard editorContext != nil, contextIsUnchanged(), !isSecureField(),
              let expected = onMain({ clipboard.expectedChangeCount }) else { return false }
        let wrote = onMain { () -> Bool in
            guard NSPasteboard.general.changeCount == expected else { return false }
            clipboard.writeTemporary(text)
            return true
        }
        guard wrote, contextIsUnchanged(), !isSecureField(),
              onMain({ NSPasteboard.general.changeCount == clipboard.expectedChangeCount }) else { return false }
        KeyboardMonitor.press(keyCode: CGKeyCode(kVK_ANSI_V), flags: .maskCommand)
        onMain { clipboard.didPaste() }
        return true
    }

    func restoreClipboard() {
        onMain { clipboard.scheduleRestore() }
    }

    private func onMain<T>(_ work: () -> T) -> T {
        Thread.isMainThread ? work() : DispatchQueue.main.sync(execute: work)
    }
}

/// Complete copy of the user's pasteboard, taken before ReTyper's first Cmd+C.
struct ClipboardSnapshot {
    /// nspasteboard.org markers: clipboard managers do not record ReTyper's own writes.
    static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")
    static let autoGeneratedType = NSPasteboard.PasteboardType("org.nspasteboard.AutoGeneratedType")

    private let items: [[(type: NSPasteboard.PasteboardType, data: Data)]]

    init(_ pasteboard: NSPasteboard) {
        items = (pasteboard.pasteboardItems ?? []).map { item in
            item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
        }
    }

    /// Restores the snapshot unless something was copied after `expectedChangeCount`.
    @discardableResult
    func restore(to pasteboard: NSPasteboard, ifUnchangedSince expectedChangeCount: Int) -> Bool {
        guard pasteboard.changeCount == expectedChangeCount else { return false }
        restore(to: pasteboard)
        return true
    }

    func restore(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let restored = items.map { entries -> NSPasteboardItem in
            let item = NSPasteboardItem()
            for entry in entries { item.setData(entry.data, forType: entry.type) }
            // The original copy is already in any clipboard history.
            item.setData(Data(), forType: Self.transientType)
            return item
        }
        if !restored.isEmpty { pasteboard.writeObjects(restored) }
    }

    /// Writes ReTyper's temporary text and returns the resulting change count.
    static func writeTemporary(_ text: String, to pasteboard: NSPasteboard) -> Int {
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: transientType)
        item.setData(Data(), forType: autoGeneratedType)
        pasteboard.writeObjects([item])
        return pasteboard.changeCount
    }
}

/// Read-only Accessibility queries about the focused field; nil means the field does not tell.
enum FocusedText {
    /// Accessed only from the replacement queue.
    private static var requestedAccessibility: [pid_t: (launched: Date, at: TimeInterval)] = [:]

    static func selection() -> TextSelection? {
        guard let element = focusedElement(),
              let value = attribute(element, kAXSelectedTextRangeAttribute),
              CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        let rangeValue = value as! AXValue
        var range = CFRange()
        guard AXValueGetType(rangeValue) == .cfRange, AXValueGetValue(rangeValue, .cfRange, &range),
              range.location >= 0, range.length >= 0 else { return nil }
        return TextSelection(location: range.location, length: range.length)
    }

    static func isSecure() -> Bool {
        focusedElement().map(isSecure) ?? false
    }

    /// Some applications hand out a new element for the same field on every query; nil then.
    static func stableFocusedElement() -> AXUIElement? {
        guard let first = focusedElement(), let second = focusedElement(), CFEqual(first, second) else { return nil }
        return second
    }

    static func isSecure(_ element: AXUIElement) -> Bool {
        attribute(element, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole
    }

    /// Electron apps build their accessibility tree only on request. Returns true once per launch.
    /// VS Code treats a second request as a screen reader, so a successful one is never repeated.
    static func requestAccessibility(pid: pid_t) -> Bool {
        guard let launchDate = NSRunningApplication(processIdentifier: pid)?.launchDate,
              requestedAccessibility[pid]?.launched != launchDate else { return false }
        let error = AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid),
                                                 "AXManualAccessibility" as CFString, kCFBooleanTrue)
        // A busy application may answer later; only a final answer ends the attempts.
        if error != .cannotComplete {
            requestedAccessibility[pid] = (launchDate, ProcessInfo.processInfo.systemUptime)
        }
        return error == .success
    }

    /// Electron delays the tree by two seconds after the request (measured: 2.1 s).
    static func isBuildingAccessibility(pid: pid_t) -> Bool {
        guard let request = requestedAccessibility[pid],
              request.launched == NSRunningApplication(processIdentifier: pid)?.launchDate else { return false }
        return ProcessInfo.processInfo.systemUptime - request.at < 3
    }

    /// The focused element across all apps, including panels that do not activate their app.
    static func focusedElement() -> AXUIElement? {
        let systemWide = AXUIElementCreateSystemWide()
        // Applies to this process: a hung application cannot stall a replacement for long.
        AXUIElementSetMessagingTimeout(systemWide, 0.25)
        guard let value = attribute(systemWide, kAXFocusedUIElementAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = value as! AXUIElement
        return element
    }

    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }
}

/// Waits for the field of an editor that is still building its accessibility tree.
enum EditorFieldWait {
    static func run(isBuilding: () -> Bool, hasField: () -> Bool, contextIsUnchanged: () -> Bool,
                    pause: () -> Void) -> Bool {
        while contextIsUnchanged() {
            if hasField() { return true }
            guard isBuilding() else { return false }
            pause()
        }
        return false
    }
}

/// A single editor recipient. AX is used for identity/role, never for the model's selection.
struct EditorFocusContext {
    let pid: pid_t
    let launched: Date
    let field: AXUIElement
    let window: AXUIElement

    static func supported(role: String?, classes: [String]?) -> Bool {
        guard role == kAXTextAreaRole, let classes else { return false }
        return classes.contains("native-edit-context") || classes.contains("inputarea")
    }

    static func capture(pid: pid_t) -> EditorFocusContext? {
        guard let app = NSRunningApplication(processIdentifier: pid), app.bundleIdentifier == "com.microsoft.VSCode",
              let launched = app.launchDate, let field = FocusedText.focusedElement() else { return nil }
        AXUIElementSetMessagingTimeout(field, 0.25)
        var owner: pid_t = 0
        guard AXUIElementGetPid(field, &owner) == .success, owner == pid,
              supported(role: FocusedText.attribute(field, kAXRoleAttribute) as? String,
                        classes: FocusedText.attribute(field, "AXDOMClassList") as? [String]) else { return nil }
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, 0.25)
        guard let rawWindow = FocusedText.attribute(field, kAXWindowAttribute)
                ?? FocusedText.attribute(appElement, kAXFocusedWindowAttribute),
              CFGetTypeID(rawWindow) == AXUIElementGetTypeID() else { return nil }
        let window = rawWindow as! AXUIElement
        guard AXUIElementGetPid(window, &owner) == .success, owner == pid else { return nil }
        return EditorFocusContext(pid: pid, launched: launched, field: field, window: window)
    }

    func isCurrent() -> Bool {
        guard let current = Self.capture(pid: pid) else { return false }
        return launched == current.launched && CFEqual(field, current.field) && CFEqual(window, current.window)
    }
}
