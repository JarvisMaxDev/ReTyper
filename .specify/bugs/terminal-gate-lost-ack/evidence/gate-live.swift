import Cocoa
import Carbon
// Terminal hotkey + queued keys, then Secure Input hides the replay and the user leaves the terminal.
// Afterwards a hotkey in another application must still be answered. Only for the test VM.
setbuf(stdout, nil)
let log = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/com.retyper.app/retyper.log")
func size() -> Int { (try? Data(contentsOf: log))?.count ?? 0 }
func since(_ n: Int) -> String { String(decoding: ((try? Data(contentsOf: log)) ?? Data()).dropFirst(n), as: UTF8.self) }
func pump(_ t: Double) { RunLoop.current.run(until: Date(timeIntervalSinceNow: t)) }
func app(_ id: String) -> NSRunningApplication { NSRunningApplication.runningApplications(withBundleIdentifier: id).first! }
func front(_ id: String) -> Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == id }
func key(_ c: UInt16, _ f: CGEventFlags = []) { for d in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: c, keyDown: d)!; e.flags = f; e.post(tap: .cghidEventTap); usleep(500) } }
func hotkey() { for i in 0..<4 { let d = i % 2 == 0; let e = CGEvent(keyboardEventSource: nil, virtualKey: 58, keyDown: d)!; e.type = .flagsChanged; e.flags = d ? .maskAlternate : []; e.post(tap: .cghidEventTap); if i < 3 { usleep(40_000) } } }
let terminal = "com.apple.Terminal", other = "com.apple.TextEdit"
if CommandLine.arguments.last == "close" { // only the window this check opened
    func attr(_ e: AXUIElement, _ n: String) -> CFTypeRef? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, n as CFString, &v) == .success ? v : nil }
    let mine = (attr(AXUIElementCreateApplication(app(terminal).processIdentifier), kAXWindowsAttribute) as? [AXUIElement] ?? []).filter { (attr($0, kAXTitleAttribute) as? String ?? "").contains("gate-lab.command") }
    for w in mine { if let b = attr(w, kAXCloseButtonAttribute) { AXUIElementPerformAction(b as! AXUIElement, kAXPressAction as CFString) } }
    print("closed windows:", mine.count); exit(0)
}
let delays = CommandLine.arguments.dropFirst().compactMap { Double($0) }
var stuck = 0
for ms in delays {
    app(terminal).activate(); pump(0.4)
    guard front(terminal) else { print("setup: terminal not active"); exit(2) }
    let source = (TISCreateInputSourceList([kTISPropertyInputSourceID as String: "com.apple.keylayout.PolishPro"] as CFDictionary, false).takeRetainedValue() as! [TISInputSource])[0]
    TISSelectInputSource(source); pump(0.1)
    key(36); pump(0.15); for c: UInt16 in [5, 4, 11, 2, 17, 45] { key(c); pump(0.01) }; pump(0.1)
    let start = size(); hotkey(); for _ in 0..<4 { key(7) }
    usleep(useconds_t(ms * 1000)); EnableSecureEventInput(); pump(0.1)
    app(other).activate(); pump(1.5); DisableSecureEventInput(); pump(0.2)
    let first = since(start)
    guard front(other) else { print("setup: other app not active"); exit(2) }
    let check = size(); hotkey(); pump(1.6)
    let alive = since(check).contains("Replacement outcome:")
    if !alive { stuck += 1 }
    let outcome = first.split(separator: "\n").first { $0.contains("outcome:") }.map { String($0.suffix(60)) } ?? "no outcome"
    print("\(alive ? "ALIVE" : "STUCK") secure after \(ms) ms, replayed=\(first.contains("input replayed")) \(outcome)")
    if !alive { break }
}
print("RESULT stuck=\(stuck)")
exit(stuck == 0 ? 0 : 1)
