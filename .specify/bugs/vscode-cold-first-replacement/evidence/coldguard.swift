import Cocoa
import Carbon
// coldguard PID FIXTURE CASE [OTHER_PID]: first hotkey after a cold start must not touch anything.
let pid = pid_t(CommandLine.arguments[1])!, fixture = URL(fileURLWithPath: CommandLine.arguments[2]), name = CommandLine.arguments[3]
let app = NSRunningApplication(processIdentifier: pid)!, pb = NSPasteboard.general
let log = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/com.retyper.app/retyper.log")
func pump(_ t: Double) { RunLoop.current.run(until: Date().addingTimeInterval(t)) }
func text() -> String { (try? String(contentsOf: log, encoding: .utf8)) ?? "" }
func key(_ c: UInt16, _ f: CGEventFlags = [], _ s: String? = nil) {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { print(name, "SETUP target not in front"); exit(3) }
    for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: c, keyDown: down)!; e.flags = f
        if let s { let u = Array(s.utf16); e.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u) }
        e.post(tap: .cghidEventTap); usleep(5000) }
    pump(0.05) }
let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout.PolishPro"] as CFDictionary
TISSelectInputSource((TISCreateInputSourceList(filter, false).takeRetainedValue() as! [TISInputSource])[0])
app.activate(); pump(0.7)
let original = try! String(contentsOf: fixture, encoding: .utf8)
key(123, .maskCommand); for _ in 0..<7 { key(124) }; for _ in 0..<6 { key(124, .maskShift) }
if name == "find" { key(3, .maskCommand); pump(0.6) }
if name == "terminal" { key(50, .maskControl); pump(4); for c in "ghbdtn" { key(0, [], String(c)) }; pump(0.3) }
pb.clearContents(); pb.setString("sentinel", forType: .string)
let count = pb.changeCount, offset = text().utf8.count, start = ProcessInfo.processInfo.systemUptime
for _ in 0..<2 { for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 58, keyDown: down)!
    e.type = .flagsChanged; e.flags = down ? .maskAlternate : []; e.post(tap: .cghidEventTap); pump(0.05) } }
var expected = original
if name == "typing" { pump(0.7); key(0, [], "x"); expected = original.replacingOccurrences(of: "ghbdtn", with: "x") }
if name == "app-change" { pump(0.7); NSRunningApplication(processIdentifier: pid_t(CommandLine.arguments[4])!)!.activate() }
var lines: [Substring] = []
while ProcessInfo.processInfo.systemUptime - start < 5 { pump(0.02)
    lines = String(decoding: text().utf8.dropFirst(offset), as: UTF8.self).split(separator: "\n")
    if lines.contains(where: { $0.contains("Replacement outcome:") }) { break } }
let elapsed = ProcessInfo.processInfo.systemUptime - start
pump(0.8)
let clipboard = pb.changeCount == count
if name == "app-change" { app.activate(); pump(0.7) }
var v: CFTypeRef?; AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), kAXFocusedUIElementAttribute as CFString, &v)
var role: CFTypeRef?, classes: CFTypeRef?
if let v { AXUIElementCopyAttributeValue(v as! AXUIElement, kAXRoleAttribute as CFString, &role); AXUIElementCopyAttributeValue(v as! AXUIElement, "AXDOMClassList" as CFString, &classes) }
if name == "find" { key(53) }
if name == "terminal" { key(18, .maskCommand); pump(0.3) }
key(1, .maskCommand); pump(0.5)
let actual = try! String(contentsOf: fixture, encoding: .utf8)
let blocked = lines.contains { $0.contains("outcome: layoutOnly") }
print(name, blocked && clipboard && actual == expected ? "PASS" : "FAIL", "elapsed", String(format: "%.2f", elapsed), "clipboardUntouched", clipboard, "document", actual == expected,
      "focus", role as? String ?? "nil", (classes as? [String] ?? []).joined(separator: "."), lines.map { $0.dropFirst(26) }.joined(separator: " | "))
