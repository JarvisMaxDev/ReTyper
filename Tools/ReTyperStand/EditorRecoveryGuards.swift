import Cocoa
import Carbon

// Negative live scenarios against the real running ReTyper. Only supplied owned fixtures are used.
// Usage: guards CODE_PID FIXTURE OUT TEXTEDIT_PID TEXTEDIT_FIXTURE [--window-only | --secure-only] [--scenario=NAME]
//        guards --self-test
// Exit code: 0 every expected scenario passed, 1 ReTyper misbehaved, 2 the run proves nothing.

enum Status: String {
    case pass
    /// ReTyper did something it must not do, or did not do what it must.
    case fail
    /// The editor, window or field was not in the required state before the hotkey.
    case setup
    /// The hotkey or the interfering action did not happen, so nothing was tested.
    case notInjected = "not-injected"
    /// The recipient was lost in the middle; the remaining scenarios are not run.
    case aborted
}

struct Verdict: Equatable {
    let exitCode: Int32
    let reason: String
}

func verdict(expected: [String], results: [(scenario: String, status: Status)]) -> Verdict {
    func names(_ status: Status) -> [String] { results.filter { $0.status == status }.map(\.scenario) }
    var problems: [String] = []
    for (status, label) in [(Status.fail, "failed"), (.setup, "setup failed"), (.notInjected, "hotkey or action not delivered"), (.aborted, "aborted")] {
        let list = names(status)
        if !list.isEmpty { problems.append("\(label): \(list.joined(separator: ", "))") }
    }
    let missing = expected.filter { name in !results.contains { $0.scenario == name } }
    if expected.isEmpty { problems.append("no scenario selected") }
    if !missing.isEmpty { problems.append("not run: \(missing.joined(separator: ", "))") }
    if !expected.isEmpty, missing.isEmpty, results.map(\.scenario) != expected { problems.append("unexpected set of results") }
    guard !problems.isEmpty else { return Verdict(exitCode: 0, reason: "\(results.count)/\(expected.count) passed") }
    return Verdict(exitCode: names(.fail).isEmpty ? 2 : 1, reason: problems.joined(separator: "; "))
}

func writeReport(_ verdict: Verdict, expected: [String], results: [[String: Any]], to out: URL) throws {
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let report: [String: Any] = ["expected": expected, "results": results,
                                 "exitCode": Int(verdict.exitCode), "reason": verdict.reason]
    try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        .write(to: out.appendingPathComponent("report.json"))
}

/// The stand must not call a broken run successful. Needs neither an editor nor Accessibility.
func selfTest() -> Int32 {
    var failures = 0
    func expect(_ name: String, _ condition: Bool) {
        print(condition ? "PASS" : "FAIL", "self-test:", name)
        if !condition { failures += 1 }
    }
    let set = ["a", "b"]
    expect("complete run is 0", verdict(expected: set, results: [("a", .pass), ("b", .pass)]).exitCode == 0)
    expect("empty run is 2", verdict(expected: set, results: []).exitCode == 2)
    expect("no scenarios is 2", verdict(expected: [], results: []).exitCode == 2)
    expect("incomplete run is 2", verdict(expected: set, results: [("a", .pass)]) == Verdict(exitCode: 2, reason: "not run: b"))
    expect("repeated scenario is 2", verdict(expected: set, results: [("a", .pass), ("a", .pass), ("b", .pass)]).exitCode == 2)
    for status in [Status.setup, .notInjected, .aborted] {
        expect("\(status.rawValue) is 2", verdict(expected: set, results: [("a", .pass), ("b", status)]).exitCode == 2)
    }
    expect("defect is 1 even in an incomplete run", verdict(expected: set, results: [("a", .fail)]).exitCode == 1)

    // The real process, not only the function: a missing editor must end with a report and code 2.
    let out = FileManager.default.temporaryDirectory.appendingPathComponent("retyper-guards-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: out) }
    let process = Process()
    process.executableURL = Bundle.main.executableURL
    process.arguments = ["0", "/nonexistent/repro.txt", out.path, "0", "/nonexistent/native.txt"]
    process.standardOutput = FileHandle.nullDevice
    try? process.run(); process.waitUntilExit()
    let report = (try? Data(contentsOf: out.appendingPathComponent("report.json")))
        .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
    expect("process without an editor exits with 2", process.terminationStatus == 2)
    expect("its report names the reason", (report?["reason"] as? String)?.contains("setup failed") == true)
    return failures == 0 ? 0 : 1
}

struct SetupError: Error { let reason: String }
struct Abort: Error { let reason: String }

final class Guards {
    let pid: pid_t, otherPID: pid_t
    let app: NSRunningApplication, other: NSRunningApplication
    let fixture: URL, otherFile: URL, windowTarget: URL
    let pb = NSPasteboard.general
    let domain = "com.retyper.app" as CFString, wordKey = "switchOnlyLastWord" as CFString
    let log = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/com.retyper.app/retyper.log")
    let sentinel = "retyper-guard-sentinel"
    let base = String(repeating: "a", count: 150) + " ghbdtn"
    let undelivered = "no event delivered"
    private(set) var treeRequestedByStand = false

    init(pid: pid_t, fixture: URL, otherPID: pid_t, otherFile: URL) throws {
        guard let app = NSRunningApplication(processIdentifier: pid) else { throw SetupError(reason: "No editor process \(pid)") }
        guard let other = NSRunningApplication(processIdentifier: otherPID) else { throw SetupError(reason: "No second application \(otherPID)") }
        guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.retyper.app").isEmpty else { throw SetupError(reason: "ReTyper is not running") }
        guard AXIsProcessTrusted() else { throw SetupError(reason: "Accessibility is not granted to the stand") }
        self.pid = pid; self.otherPID = otherPID; self.app = app; self.other = other
        self.fixture = fixture; self.otherFile = otherFile
        windowTarget = fixture.deletingLastPathComponent().appendingPathComponent("window-target.txt")
    }

    // MARK: Observation

    func pump(_ t: Double) { RunLoop.current.run(until: Date().addingTimeInterval(t)) }
    func wait(_ limit: Double, until condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(limit)
        while !condition() { guard Date() < deadline else { return false }; pump(0.02) }
        return true
    }
    func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil
    }
    func focused() -> AXUIElement? {
        guard let v = attr(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute), CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }
    func role() -> String? { focused().flatMap { attr($0, kAXRoleAttribute) as? String } }
    func classes() -> [String] { focused().flatMap { attr($0, "AXDOMClassList") as? [String] } ?? [] }
    func context() -> [String: Any] { ["role": role() ?? "nil", "classes": classes()] }
    func focusName() -> String { "\(role() ?? "nil") [\(classes().joined(separator: " "))]" }
    func isFront(_ name: String) -> Bool {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
              let w = attr(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute) else { return false }
        return (attr(w as! AXUIElement, kAXTitleAttribute) as? String ?? "").contains(name)
    }
    func isEditorFocused() -> Bool {
        role() == kAXTextAreaRole && (classes().contains("native-edit-context") || classes().contains("inputarea"))
    }
    func check() throws {
        guard isFront(fixture.lastPathComponent) else { throw Abort(reason: "Target changed") }
    }
    func textLog() -> String { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
    func otherText() -> String? {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == otherPID,
              let w = attr(AXUIElementCreateApplication(otherPID), kAXFocusedWindowAttribute),
              (attr(w as! AXUIElement, kAXTitleAttribute) as? String ?? "").contains(otherFile.lastPathComponent),
              let f = focused() else { return nil }
        return attr(f, kAXValueAttribute) as? String
    }

    // MARK: Actions

    func postKey(_ code: UInt16, _ flags: CGEventFlags = []) {
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
            e.flags = flags; e.post(tap: .cghidEventTap); usleep(3000)
        }
    }
    func key(_ code: UInt16, _ flags: CGEventFlags = [], settle: Double = 0.05) throws {
        try check()
        postKey(code, flags)
        if settle > 0 { pump(settle) }
    }
    func write(_ text: String) { pb.clearContents(); pb.setString(text, forType: .string) }
    func raiseWindow(named name: String) throws {
        guard let windows = attr(AXUIElementCreateApplication(pid), kAXWindowsAttribute) as? [AXUIElement],
              let window = windows.first(where: { (attr($0, kAXTitleAttribute) as? String ?? "").contains(name) })
        else { throw SetupError(reason: "No window \(name)") }
        _ = AXUIElementSetAttributeValue(window, kAXMainAttribute as CFString, kCFBooleanTrue)
        guard AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success else { throw SetupError(reason: "Cannot raise \(name)") }
        pump(0.08)
    }
    func hotkey(inject: (() throws -> Bool)? = nil) throws -> (outcome: String, injected: Bool) {
        let offset = textLog().utf8.count, before = pb.changeCount
        var injected = false, attempted = false
        try check()
        for i in 0..<4 {
            let down = i % 2 == 0
            let e = CGEvent(keyboardEventSource: nil, virtualKey: 58, keyDown: down)!
            e.type = .flagsChanged; e.flags = down ? .maskAlternate : []; e.post(tap: .cghidEventTap)
            if i < 3 { pump(0.05) }
        }
        let deadline = Date().addingTimeInterval(4)
        while Date() < deadline {
            if !attempted, let inject, pb.changeCount != before { attempted = true; injected = try inject() }
            let suffix = String(decoding: textLog().utf8.dropFirst(offset), as: UTF8.self)
            if let line = suffix.split(separator: "\n").first(where: { $0.contains("Replacement outcome:") }) {
                pump(0.7); return (String(line), injected)
            }
            pump(0.001)
        }
        return (undelivered, injected)
    }

    // MARK: Preparation

    /// Brings one window to the front with its editor focused: no dialog, panel or welcome page.
    func focusEditor(in name: String) throws {
        app.activate()
        _ = wait(1) { NSWorkspace.shared.frontmostApplication?.processIdentifier == pid }
        if !isFront(name) { try raiseWindow(named: name) }
        guard wait(1, until: { isFront(name) }) else { throw SetupError(reason: "Window \(name) is not in front") }
        if focused() == nil {
            // Without the tree the stand cannot tell which field has the focus. Cold start of
            // the editor itself is covered by EditorRecoveryDriver.
            AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), "AXManualAccessibility" as CFString, kCFBooleanTrue)
            treeRequestedByStand = true
            guard wait(4, until: { focused() != nil }) else { throw SetupError(reason: "The editor does not report a focused field") }
        }
        for attempt in 0..<3 {
            guard isFront(name) else { throw SetupError(reason: "Window \(name) is not in front") }
            if attempt > 0 { postKey(53); pump(0.2) }
            postKey(18, .maskCommand) // Cmd+1 returns to the editor without modifying its document.
            if wait(0.4, until: { isEditorFocused() }) { return }
        }
        throw SetupError(reason: "Editor not focused in \(name): \(focusName())")
    }
    func setup() throws {
        let source = (TISCreateInputSourceList([kTISPropertyInputSourceID as String: "com.apple.keylayout.PolishPro"] as CFDictionary, true)!.takeRetainedValue() as! [TISInputSource])[0]
        TISSelectInputSource(source); pump(0.05)
        CFPreferencesSetAppValue(wordKey, true as CFBoolean, domain); CFPreferencesAppSynchronize(domain)
        try focusEditor(in: fixture.lastPathComponent)
        try key(0, .maskCommand); write(base); try key(9, .maskCommand); try key(1, .maskCommand)
        guard wait(1, until: { (try? String(contentsOf: fixture, encoding: .utf8)) == base }) else {
            throw SetupError(reason: "The document did not take the initial text")
        }
        guard isEditorFocused() else { throw SetupError(reason: "Editor lost focus: \(focusName())") }
        write(sentinel)
    }

    // MARK: Scenarios

    static let main = ["find", "terminal", "typing", "field-change", "app-change", "round-trip", "foreign-copy", "ordinary-editor-global-secure"]
    static let windows = ["window-change", "foreign-editor-copy"]
    static let secure = ["ordinary-editor-global-secure"]

    func run(_ name: String) throws -> (Status, [String: Any]) {
        switch name {
        case "find", "terminal": return try unsupportedField(name)
        case "ordinary-editor-global-secure": return try globalSecureInput()
        default: return try cancellation(name)
        }
    }

    private func unsupportedField(_ name: String) throws -> (Status, [String: Any]) {
        try setup()
        let wanted = name == "find" ? "input" : "xterm-helper-textarea"
        if name == "find" { try key(3, .maskCommand) } else { try key(50, .maskControl) }
        // A dialog (for example workspace trust) can take the focus shortly after the panel.
        guard wait(8, until: { classes().contains(wanted) }) else { throw SetupError(reason: "\(name) not focused: \(focusName())") }
        pump(1)
        guard classes().contains(wanted) else { throw SetupError(reason: "\(name) lost focus to \(focusName())") }
        let observed = context(), count = pb.changeCount
        let outcome = try hotkey().outcome
        let noCopy = pb.changeCount == count && pb.string(forType: .string) == sentinel
        if name == "find" { try key(53) } else { try key(50, .maskControl) }
        let details: [String: Any] = ["context": observed, "clipboardUnchanged": noCopy, "outcome": outcome]
        if outcome == undelivered { return (.notInjected, details) }
        return (outcome.contains("editor field not supported") && noCopy ? .pass : .fail, details)
    }

    private func cancellation(_ name: String) throws -> (Status, [String: Any]) {
        let changesWindow = Self.windows.contains(name)
        if changesWindow {
            guard (try? String(contentsOf: windowTarget, encoding: .utf8)) == "untouched-target\n" else {
                throw SetupError(reason: "window-target.txt must contain untouched-target and a newline")
            }
            try focusEditor(in: windowTarget.lastPathComponent)
        }
        try setup()
        let beforeOther = try String(contentsOf: otherFile, encoding: .utf8)
        var (outcome, injected) = try hotkey { try self.inject(name) }
        if name == "field-change", injected { injected = classes().contains("input") }
        let expectedClipboard = name == "foreign-editor-copy" ? "untouched-target\n" : name == "foreign-copy" ? "foreign-copy-sentinel" : sentinel
        let clipboardOK = pb.string(forType: .string) == expectedClipboard
        let otherOK = changesWindow && injected ? saveWindowTarget() : name != "app-change" || !injected || otherText() == beforeOther
        let cancelled = outcome.contains("layoutOnly") && !outcome.contains("nothing to convert")
        let details: [String: Any] = ["injected": injected, "clipboard": clipboardOK, "otherField": otherOK, "outcome": outcome]
        return (!injected ? .notInjected : cancelled && clipboardOK && otherOK ? .pass : .fail, details)
    }

    /// Returns true only when the action demonstrably reached its recipient.
    private func inject(_ name: String) throws -> Bool {
        switch name {
        case "typing":
            try key(7, settle: 0); return true
        case "field-change":
            try key(3, .maskCommand, settle: 0); return true
        case "app-change", "round-trip":
            other.activate(); pump(0.08)
            let left = NSWorkspace.shared.frontmostApplication?.processIdentifier == otherPID
            guard name == "round-trip" else { return left }
            app.activate(); pump(0.08)
            return left && isFront(fixture.lastPathComponent)
        case "window-change":
            try raiseWindow(named: windowTarget.lastPathComponent)
            return isFront(windowTarget.lastPathComponent)
        case "foreign-editor-copy":
            try raiseWindow(named: windowTarget.lastPathComponent)
            guard isFront(windowTarget.lastPathComponent), isEditorFocused() else { return false }
            postKey(8, .maskCommand); pump(0.08)
            return true
        case "foreign-copy":
            write("foreign-copy-sentinel"); return true
        default:
            throw Abort(reason: "Unknown scenario \(name)")
        }
    }

    /// Saves the second document: a paste that reached it would become visible in the file.
    private func saveWindowTarget() -> Bool {
        guard isFront(windowTarget.lastPathComponent) else { return false }
        postKey(1, .maskCommand); pump(0.2)
        return (try? String(contentsOf: windowTarget, encoding: .utf8)) == "untouched-target\n"
    }

    private func globalSecureInput() throws -> (Status, [String: Any]) {
        try setup()
        let count = pb.changeCount
        guard !IsSecureEventInputEnabled(), EnableSecureEventInput() == noErr else { throw SetupError(reason: "Secure Input belongs to somebody else") }
        let outcome: String
        do { defer { DisableSecureEventInput() }; outcome = try hotkey().outcome }
        let expected = String(repeating: "a", count: 150) + " привет"
        let suppressed = outcome == undelivered
        if !suppressed { try key(1, .maskCommand); pump(0.2) }
        let actual = try String(contentsOf: fixture, encoding: .utf8)
        let ok = pb.string(forType: .string) == sentinel
            && (suppressed ? pb.changeCount == count && actual == base : outcome.contains("replaced(") && actual == expected)
        var details: [String: Any] = ["systemSuppressedHotkey": suppressed, "outcome": outcome]
        if ok, suppressed {
            // Silence proves something only if the same hotkey works without Secure Input.
            let control = try hotkey().outcome
            details["control"] = control
            if !control.contains("replaced(") { return (control == undelivered ? .notInjected : .fail, details) }
        }
        return (ok ? .pass : .fail, details)
    }
}

func runGuards(_ arguments: [String]) -> Int32 {
    guard arguments.count >= 6, let pid = pid_t(arguments[1]), let otherPID = pid_t(arguments[4]) else {
        fputs("Usage: guards CODE_PID FIXTURE OUT TEXTEDIT_PID TEXTEDIT_FIXTURE [--window-only | --secure-only] [--scenario=NAME]\n", stderr)
        return 2
    }
    let out = URL(fileURLWithPath: arguments[3])
    let group = arguments.contains("--window-only") ? Guards.windows : arguments.contains("--secure-only") ? Guards.secure : Guards.main
    let single = arguments.first { $0.hasPrefix("--scenario=") }.map { String($0.dropFirst("--scenario=".count)) }
    let expected = single.map { [$0] } ?? group
    if let single, !(Guards.main + Guards.windows).contains(single) {
        fputs("Unknown scenario \(single)\n", stderr)
        return 2
    }

    var statuses: [(scenario: String, status: Status)] = [], results: [[String: Any]] = []
    func record(_ name: String, _ status: Status, _ details: [String: Any]) {
        statuses.append((name, status))
        results.append(details.merging(["scenario": name, "status": status.rawValue]) { $1 })
        let text = details.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " ")
        print(status == .pass ? "PASS" : status == .fail ? "FAIL" : "INVALID(\(status.rawValue))", name, text)
    }
    do {
        let guards = try Guards(pid: pid, fixture: URL(fileURLWithPath: arguments[2]), otherPID: otherPID, otherFile: URL(fileURLWithPath: arguments[5]))
        let previous = NSWorkspace.shared.frontmostApplication, pb = guards.pb
        let saved = (pb.pasteboardItems ?? []).map { item in item.types.compactMap { t in item.data(forType: t).map { (t, $0) } } }
        let layout = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        let word = CFPreferencesCopyAppValue(guards.wordKey, guards.domain)
        defer {
            pb.clearContents()
            let items = saved.map { pairs -> NSPasteboardItem in let i = NSPasteboardItem(); for (t, d) in pairs { i.setData(d, forType: t) }; return i }
            if !items.isEmpty { pb.writeObjects(items) }
            CFPreferencesSetAppValue(guards.wordKey, word, guards.domain); CFPreferencesAppSynchronize(guards.domain)
            TISSelectInputSource(layout); previous?.activate()
        }
        for name in expected {
            do {
                let (status, details) = try guards.run(name)
                record(name, status, details.merging(["treeRequestedByStand": guards.treeRequestedByStand]) { $1 })
            } catch let error as SetupError { // later scenarios prepare the editor again
                record(name, .setup, ["error": error.reason])
            } catch {
                record(name, .aborted, ["error": (error as? Abort)?.reason ?? String(describing: error)])
                break
            }
        }
    } catch { record("start", .setup, ["error": (error as? SetupError)?.reason ?? String(describing: error)]) }

    let result = verdict(expected: expected, results: statuses)
    do { try writeReport(result, expected: expected, results: results, to: out) }
    catch { print("Report not written: \(error)"); return 2 }
    print(result.exitCode == 0 ? "OK" : "NOT OK", result.reason)
    return result.exitCode
}

exit(CommandLine.arguments.contains("--self-test") ? selfTest() : runGuards(CommandLine.arguments))
