import AppKit

/// The user's clipboard during one replacement: saved before ReTyper's first Cmd+C and put back
/// after the paste. Main thread only, so a due restore can never interleave with a new copy.
final class ClipboardSession {
    /// The session whose restore is still due. A replacement started before that takes it over:
    /// otherwise it would save ReTyper's temporary text as the user's clipboard.
    private static var pending: ClipboardSession?

    /// The pasteboard state ReTyper caused last; restore only if nobody changed it since.
    var expectedChangeCount: Int?
    private let pasteboard: NSPasteboard
    private let restoreDelay: TimeInterval
    private let userShortcutCount: () -> Int?
    private var startShortcutCount: Int?
    private var snapshot: ClipboardSnapshot?
    private var earliestRestore: TimeInterval = 0

    /// The target application needs time to read the paste (0.9.0 waited 500 ms as well).
    init(pasteboard: NSPasteboard = .general, restoreDelay: TimeInterval = 0.5,
         userShortcutCount: @escaping () -> Int?) {
        self.pasteboard = pasteboard
        self.restoreDelay = restoreDelay
        self.userShortcutCount = userShortcutCount
        startShortcutCount = userShortcutCount()
    }

    /// Call right before Cmd+C. Returns the change count that the copy has to move past.
    func prepareForCopy() -> Int {
        if snapshot == nil, !takeOverPendingRestore() { snapshot = ClipboardSnapshot(pasteboard) }
        return pasteboard.changeCount
    }

    /// Replaces the copied text with the converted one. False, leaving the clipboard alone, when
    /// somebody else wrote to it after the copy. An application may repeat its own copy with the
    /// same text (for example OpenChamber); that is still our copy.
    func replaceCopy(of copied: String, with text: String) -> Bool {
        let isOurCopy = pasteboard.changeCount == expectedChangeCount
            || pasteboard.string(forType: .string) == copied
        guard isOurCopy else { return false }
        writeTemporary(text)
        return true
    }

    func writeTemporary(_ text: String) {
        expectedChangeCount = ClipboardSnapshot.writeTemporary(text, to: pasteboard)
    }

    func didPaste() {
        earliestRestore = ProcessInfo.processInfo.systemUptime + restoreDelay
    }

    /// Puts the user's clipboard back unless something else was copied in the meantime.
    func scheduleRestore() {
        guard snapshot != nil, expectedChangeCount != nil else { return }
        Self.pending = self
        let delay = max(0, earliestRestore - ProcessInfo.processInfo.systemUptime)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.restoreIfStillPending() }
    }

    /// False when nothing is due or somebody else has changed the clipboard: that is user content.
    private func takeOverPendingRestore() -> Bool {
        guard let previous = Self.pending, previous.pasteboard.name == pasteboard.name else { return false }
        // Even an obsolete restore must not fire while the new copy is awaited: its write would
        // look like the copied text.
        Self.pending = nil
        guard pasteboard.changeCount == previous.expectedChangeCount else { return false }
        snapshot = previous.snapshot
        expectedChangeCount = previous.expectedChangeCount
        startShortcutCount = previous.startShortcutCount
        earliestRestore = previous.earliestRestore
        return true
    }

    private func restoreIfStillPending() {
        guard Self.pending === self, let snapshot, let expectedChangeCount else { return }
        Self.pending = nil
        guard userShortcutCount() == startShortcutCount else {
            Logger.shared.log("Clipboard restore skipped: user copied or cut during replacement")
            return
        }
        if !snapshot.restore(to: pasteboard, ifUnchangedSince: expectedChangeCount) {
            Logger.shared.log("Clipboard restore skipped: pasteboard changed by another copy")
        }
    }
}
