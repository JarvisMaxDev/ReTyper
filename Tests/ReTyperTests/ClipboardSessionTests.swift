import AppKit
import XCTest
@testable import ReTyper

/// Replacements in quick succession on a private pasteboard; the user's clipboard is never touched.
final class ClipboardSessionTests: XCTestCase {
    private let restoreDelay = 0.15
    private let rtf = Data("{\\rtf1 original}".utf8)
    private var pasteboard: NSPasteboard!
    private var userShortcutCount = 0

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard(name: NSPasteboard.Name("com.retyper.tests.\(UUID().uuidString)"))
        userShortcutCount = 0
        let first = NSPasteboardItem()
        first.setString("original", forType: .string)
        first.setData(rtf, forType: .rtf)
        let second = NSPasteboardItem()
        second.setString("second item", forType: .string)
        pasteboard.clearContents()
        pasteboard.writeObjects([first, second])
    }

    override func tearDown() {
        wait(restoreDelay * 1.5) // no timer may outlive its pasteboard
        pasteboard.releaseGlobally()
        super.tearDown()
    }

    func testSecondReplacementBeforeRestoreKeepsTheOriginalClipboard() {
        replace("ghbdtn", with: "converted")
        wait(restoreDelay / 3)
        replace("converted", with: "ghbdtn")
        wait(restoreDelay * 2)
        assertOriginalClipboard()
    }

    func testThreeReplacementsInARowKeepTheOriginalClipboard() {
        replace("one", with: "two")
        replace("two", with: "three")
        replace("three", with: "four")
        wait(restoreDelay * 2)
        assertOriginalClipboard()
    }

    func testControlSecondReplacementAfterRestore() {
        replace("ghbdtn", with: "converted")
        wait(restoreDelay * 2)
        assertOriginalClipboard()
        replace("converted", with: "ghbdtn")
        wait(restoreDelay * 2)
        assertOriginalClipboard()
    }

    func testPreviousRestoreNeverLooksLikeTheNextCopy() {
        replace("ghbdtn", with: "converted")
        let next = makeSession()
        let before = next.prepareForCopy()
        wait(restoreDelay * 2) // the application is slow to answer Cmd+C
        XCTAssertEqual(pasteboard.changeCount, before)
        XCTAssertEqual(pasteboard.string(forType: .string), "converted")
        next.scheduleRestore()
        wait(restoreDelay)
        assertOriginalClipboard()
    }

    func testRestoreWaitsForTheFirstPasteWhenTheSecondReplacementStopsEarly() {
        replace("ghbdtn", with: "converted")
        let next = makeSession()
        _ = next.prepareForCopy()
        next.scheduleRestore()
        wait(restoreDelay / 5)
        XCTAssertEqual(pasteboard.string(forType: .string), "converted")
        wait(restoreDelay * 2)
        assertOriginalClipboard()
    }

    func testCopyBetweenReplacementsIsTheClipboardToRestore() {
        replace("ghbdtn", with: "converted")
        copy("user copy")
        replace("converted", with: "ghbdtn")
        wait(restoreDelay * 2)
        XCTAssertEqual(pasteboard.string(forType: .string), "user copy")
        XCTAssertNil(pasteboard.data(forType: .rtf))
    }

    func testCopyAfterRapidReplacementsIsNeverOverwritten() {
        replace("ghbdtn", with: "converted")
        replace("converted", with: "ghbdtn")
        copy("user copy")
        wait(restoreDelay * 2)
        XCTAssertEqual(pasteboard.string(forType: .string), "user copy")
    }

    func testUserShortcutAfterTheFirstReplacementStillPreventsRestore() {
        replace("ghbdtn", with: "converted")
        userShortcutCount += 1 // Cmd+C or Cmd+X that has not reached the pasteboard yet
        replace("converted", with: "ghbdtn")
        wait(restoreDelay * 2)
        XCTAssertEqual(pasteboard.string(forType: .string), "ghbdtn")
    }

    func testForeignWriteAfterTheCopyIsNeitherReplacedNorRestoredOver() {
        let session = copiedSession("ghbdtn")
        copy("user copy")
        XCTAssertFalse(session.replaceCopy(of: "ghbdtn", with: "converted"))
        session.scheduleRestore()
        wait(restoreDelay)
        XCTAssertEqual(pasteboard.string(forType: .string), "user copy")
    }

    func testRepeatedWriteOfTheSameCopyIsStillOurs() {
        let session = copiedSession("ghbdtn")
        copy("ghbdtn") // the second write of one copy
        XCTAssertTrue(session.replaceCopy(of: "ghbdtn", with: "converted"))
        XCTAssertEqual(pasteboard.string(forType: .string), "converted")
        session.scheduleRestore()
        wait(restoreDelay)
        assertOriginalClipboard()
    }

    func testClipboardReturnsAtOnceWhenThePasteIsCancelledAfterTheWrite() {
        let session = copiedSession("ghbdtn")
        XCTAssertTrue(session.replaceCopy(of: "ghbdtn", with: "converted"))
        session.scheduleRestore() // no didPaste: nobody is going to read the temporary text
        wait(restoreDelay / 3)
        assertOriginalClipboard()
    }

    // MARK: - Helpers

    private func copiedSession(_ selected: String) -> ClipboardSession {
        let session = makeSession()
        _ = session.prepareForCopy()
        copy(selected)
        session.expectedChangeCount = pasteboard.changeCount
        return session
    }

    private func makeSession() -> ClipboardSession {
        ClipboardSession(pasteboard: pasteboard, restoreDelay: restoreDelay) { [unowned self] in userShortcutCount }
    }

    /// The pasteboard side of one replacement, in the order SystemReplacementHost drives it.
    private func replace(_ selected: String, with converted: String) {
        let session = makeSession()
        _ = session.prepareForCopy()
        copy(selected)
        session.expectedChangeCount = pasteboard.changeCount
        session.writeTemporary(converted)
        session.didPaste()
        session.scheduleRestore()
    }

    private func copy(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func wait(_ seconds: TimeInterval) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds))
    }

    private func assertOriginalClipboard(file: StaticString = #filePath, line: UInt = #line) {
        let items = pasteboard.pasteboardItems ?? []
        XCTAssertEqual(items.count, 2, file: file, line: line)
        XCTAssertEqual(items.first?.string(forType: .string), "original", file: file, line: line)
        XCTAssertEqual(items.first?.data(forType: .rtf), rtf, file: file, line: line)
        XCTAssertEqual(items.last?.string(forType: .string), "second item", file: file, line: line)
    }
}
