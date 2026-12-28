import Cocoa
import Carbon

// Drives ReTyperStand like a user: prepares the field, presses a double ⌥ and checks the result.
// Keys are posted only while the stand is the active app; otherwise the run stops.

let standBundleID = "com.retyper.stand"
let reTyperBundleID = "com.retyper.app"
let latinLayout = "com.apple.keylayout.PolishPro"
let cyrillicLayout = "com.apple.keylayout.RussianWin"
let lastWordKey = "switchOnlyLastWord" as CFString
let logURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Caches/com.retyper.app/retyper.log")

struct Scenario {
    let number: Int
    let title: String
    /// Layout to select first; nil continues from the previous scenario.
    let layout: String?
    /// Field content to set first; nil keeps the field as the previous scenario left it.
    let text: String?
    var selection: NSRange? = nil
    var lastWord = false
    var richClipboard = false
    let expectedText: String
    let expectedLayout: String
    /// Fragment of ReTyper's "Replacement outcome:" line that must appear.
    var expectedOutcome = "replaced("
    /// Scenario that must pass first; otherwise this one is skipped.
    var dependsOn: Int? = nil
    /// Presses the hotkey again this long after the first outcome and expects the text back.
    var secondPressDelay: TimeInterval? = nil
    /// Copies something else right after the last outcome, before ReTyper's restore is due.
    var foreignCopy = false
    /// Extra stand settings and the clipboard they leave; nil expects the original clipboard.
    var standOptions: [String: String] = [:]
    var expectedClipboardText: String? = nil
    var checksLayout = true
    /// Why this machine cannot run the scenario; it is reported as skipped and never as passed.
    var limitation: String? = nil
}

/// Which keys the physical keyboard has, according to the same system call ReTyper uses.
/// Unlike ReTyper, the stand does not take an unknown type for ANSI.
enum KeyboardFamily: String {
    case ansi = "ANSI", iso = "ISO", jis = "JIS", unknown

    init(keyboardType: Int) {
        switch UInt32(KBGetLayoutType(Int16(truncatingIfNeeded: keyboardType))) {
        case UInt32(kKeyboardANSI): self = .ansi
        case UInt32(kKeyboardISO): self = .iso
        case UInt32(kKeyboardJIS): self = .jis
        default: self = .unknown
        }
    }
}

/// The key left of 1 prints ё on Russian – PC: ` on ANSI and § on ISO. Expectations are written
/// by hand, not taken from ReTyper's conversion, so its regressions stay visible.
func yoScenarios(_ family: KeyboardFamily) -> [Scenario] {
    switch family {
    case .ansi: return [
        Scenario(number: 7, title: "` on PL (ANSI)", layout: latinLayout, text: "`",
                 expectedText: "ё", expectedLayout: cyrillicLayout),
        Scenario(number: 12, title: "§ on PL is no ANSI key", layout: latinLayout, text: "§",
                 expectedText: "§", expectedLayout: cyrillicLayout,
                 expectedOutcome: "layoutOnly(reason: \"nothing to convert\")"),
    ]
    case .iso: return [
        Scenario(number: 7, title: "§ on PL (ISO)", layout: latinLayout, text: "§",
                 expectedText: "ё", expectedLayout: cyrillicLayout),
    ]
    case .jis, .unknown: return [
        Scenario(number: 7, title: "ё key", layout: latinLayout, text: "",
                 expectedText: "ё", expectedLayout: cyrillicLayout,
                 limitation: "no verified ё key for keyboard type \(family.rawValue); run on an ANSI or ISO keyboard"),
    ]
    }
}

/// Needs neither the stand app nor ReTyper.
func selfTest() -> Int32 {
    var failures = 0
    func expect(_ name: String, _ condition: Bool) {
        print(condition ? "PASS" : "FAIL", "self-test:", name)
        if !condition { failures += 1 }
    }
    for (type, family) in [(40, KeyboardFamily.ansi), (198, .ansi), (41, .iso), (199, .iso), (42, .jis), (0, .unknown)] {
        expect("keyboard type \(type) is \(family.rawValue)", KeyboardFamily(keyboardType: type) == family)
    }
    func table(_ family: KeyboardFamily) -> [String] { yoScenarios(family).map { "\($0.text ?? "") → \($0.expectedText)" } }
    expect("ANSI checks ` → ё and keeps §", table(.ansi) == ["` → ё", "§ → §"])
    expect("ISO checks § → ё", table(.iso) == ["§ → ё"])
    expect("ANSI and ISO are not skipped", (yoScenarios(.ansi) + yoScenarios(.iso)).allSatisfy { $0.limitation == nil })
    for family in [KeyboardFamily.jis, .unknown] {
        expect("\(family.rawValue) explains the limitation", yoScenarios(family).allSatisfy { $0.limitation != nil })
    }
    for family in [KeyboardFamily.ansi, .iso, .jis, .unknown] {
        let numbers = nativeScenarios(family).map(\.number)
        expect("\(family.rawValue) set has 1...11 once each", numbers.filter { $0 <= 11 }.sorted() == Array(1...11))
    }
    return failures == 0 ? 0 : 1
}

func nativeScenarios(_ family: KeyboardFamily) -> [Scenario] {
    [
        Scenario(number: 1, title: "^) on PL", layout: latinLayout, text: "^)",
                 expectedText: ":)", expectedLayout: cyrillicLayout),
        Scenario(number: 2, title: "second press right after 1", layout: nil, text: nil,
                 expectedText: "^)", expectedLayout: latinLayout, dependsOn: 1),
        Scenario(number: 3, title: ":) on RU", layout: cyrillicLayout, text: ":)",
                 expectedText: "^)", expectedLayout: latinLayout),
        Scenario(number: 4, title: "Ghbdtn^) on PL", layout: latinLayout, text: "Ghbdtn^)",
                 expectedText: "Привет:)", expectedLayout: cyrillicLayout),
        Scenario(number: 5, title: "& on PL", layout: latinLayout, text: "&",
                 expectedText: "?", expectedLayout: cyrillicLayout),
        Scenario(number: 6, title: "))) unchanged, layout switches", layout: latinLayout, text: ")))",
                 expectedText: ")))", expectedLayout: cyrillicLayout,
                 expectedOutcome: "layoutOnly(reason: \"nothing to convert\")"),
        Scenario(number: 8, title: "last word mode: ок ^)", layout: latinLayout, text: "ок ^)", lastWord: true,
                 expectedText: "ок :)", expectedLayout: cyrillicLayout),
        Scenario(number: 9, title: "user selection ^) ^)", layout: latinLayout, text: "abc ^) ^)",
                 selection: NSRange(location: 4, length: 5),
                 expectedText: "abc :) :)", expectedLayout: cyrillicLayout),
        Scenario(number: 10, title: "empty field", layout: latinLayout, text: "",
                 expectedText: "", expectedLayout: cyrillicLayout,
                 expectedOutcome: "layoutOnly(reason: \"nothing before caret\")"),
        Scenario(number: 11, title: "RTF + text clipboard restored", layout: latinLayout, text: "^)",
                 richClipboard: true, expectedText: ":)", expectedLayout: cyrillicLayout),
    ] + yoScenarios(family)
}

let recipientScenarios = [
    Scenario(number: 1, title: "control: last word without interference", layout: latinLayout, text: "abc ghbdtn",
             lastWord: true, richClipboard: true, expectedText: "abc привет", expectedLayout: cyrillicLayout),
    Scenario(number: 2, title: "focus moves to another field after copy", layout: latinLayout, text: "ghbdtn",
             richClipboard: true, expectedText: "ghbdtn", expectedLayout: cyrillicLayout,
             expectedOutcome: "layoutOnly(", standOptions: ["focusAfterCopy": "text"]),
    // macOS may keep a Latin layout in a password field, so only the text matters here.
    Scenario(number: 3, title: "focus moves to a password field after copy", layout: latinLayout, text: "ghbdtn",
             richClipboard: true, expectedText: "ghbdtn", expectedLayout: cyrillicLayout,
             expectedOutcome: "layoutOnly(", standOptions: ["focusAfterCopy": "secure"], checksLayout: false),
    Scenario(number: 4, title: "foreign clipboard write between copy and paste", layout: latinLayout,
             text: "abc ghbdtn", lastWord: true, richClipboard: true, expectedText: "abc ghbdtn",
             expectedLayout: cyrillicLayout, expectedOutcome: "layoutOnly(",
             standOptions: ["foreignWriteOnShrink": "true"], expectedClipboardText: "copied-by-someone-else"),
]

let keyboardFamily = KeyboardFamily(keyboardType: Int(LMGetKbdType()))
if CommandLine.arguments.contains("--self-test") { exit(selfTest()) }

let scenarios: [Scenario] = CommandLine.arguments.contains("--recipient") ? recipientScenarios : CommandLine.arguments.contains("--rapid") ? [
    Scenario(number: 1, title: "rapid double conversion with RTF", layout: latinLayout,
             text: "ghbdtn", richClipboard: true, expectedText: "ghbdtn", expectedLayout: latinLayout,
             secondPressDelay: 0),
    Scenario(number: 2, title: "control: second conversion after the restore", layout: latinLayout,
             text: "ghbdtn", richClipboard: true, expectedText: "ghbdtn", expectedLayout: latinLayout,
             secondPressDelay: 0.9),
    Scenario(number: 3, title: "foreign copy after a rapid pair is kept", layout: latinLayout,
             text: "ghbdtn", richClipboard: true, expectedText: "ghbdtn", expectedLayout: latinLayout,
             secondPressDelay: 0, foreignCopy: true),
] : CommandLine.arguments.contains("--copy-race") ? [
    Scenario(number: 1, title: "native copy followed by delayed renderer copy", layout: latinLayout,
             text: "ghbdtn", richClipboard: true, expectedText: "привет", expectedLayout: cyrillicLayout),
] : CommandLine.arguments.contains("--secure-input") ? [
    Scenario(number: 1, title: "ordinary field with unrelated global secure input", layout: latinLayout,
             text: "ghbdtn", richClipboard: true, expectedText: "привет", expectedLayout: cyrillicLayout),
] : CommandLine.arguments.contains("--secure-field") ? [
    Scenario(number: 1, title: "real NSSecureTextField is never copied or replaced", layout: latinLayout,
             text: "ghbdtn", richClipboard: true, expectedText: "ghbdtn", expectedLayout: cyrillicLayout,
             expectedOutcome: "layoutOnly(reason: \"secure field\")"),
] : nativeScenarios(keyboardFamily)

// MARK: - Helpers

func fail(_ message: String, code: Int32) -> Never {
    FileHandle.standardError.write("stand-driver: \(message)\n".data(using: .utf8)!)
    exit(code)
}

/// Waits while letting the run loop deliver workspace updates.
func pump(_ seconds: TimeInterval) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
}

func currentLayout() -> String {
    guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
          let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "unknown" }
    return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
}

func enabledSource(_ id: String) -> TISInputSource? {
    let filter = [kTISPropertyInputSourceID as String: id] as CFDictionary
    return (TISCreateInputSourceList(filter, false)?.takeRetainedValue() as? [TISInputSource])?.first
}

func selectLayout(_ id: String) -> Bool {
    guard let source = enabledSource(id) else { return false }
    return TISSelectInputSource(source) == noErr
}

typealias PasteboardContents = [[(type: NSPasteboard.PasteboardType, data: Data)]]

func readPasteboard() -> PasteboardContents {
    (NSPasteboard.general.pasteboardItems ?? []).map { item in
        item.types.compactMap { type in item.data(forType: type).map { (type, $0) } }
    }
}

func writePasteboard(_ contents: PasteboardContents) {
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    let items = contents.map { entries -> NSPasteboardItem in
        let item = NSPasteboardItem()
        for entry in entries { item.setData(entry.data, forType: entry.type) }
        return item
    }
    if !items.isEmpty { pasteboard.writeObjects(items) }
}

func richClipboardContents() -> PasteboardContents {
    let text = NSAttributedString(string: "stand bold sample",
                                  attributes: [.font: NSFont.boldSystemFont(ofSize: 14)])
    let rtf = text.rtf(from: NSRange(location: 0, length: text.length), documentAttributes: [:])!
    return [[(.rtf, rtf), (.string, "stand bold sample".data(using: .utf8)!)]]
}

func sentinelContents(_ number: Int) -> PasteboardContents {
    [[(.string, "retyper-stand-clipboard-\(number)".data(using: .utf8)!)]]
}

func sameContents(_ lhs: PasteboardContents, _ rhs: PasteboardContents) -> Bool {
    // ReTyper adds a transient marker to what it restores; compare only the original types.
    guard lhs.count == rhs.count else { return false }
    for (left, right) in zip(lhs, rhs) {
        for entry in left where !right.contains(where: { $0.type == entry.type && $0.data == entry.data }) {
            return false
        }
    }
    return true
}

func logSize() -> UInt64 {
    ((try? FileManager.default.attributesOfItem(atPath: logURL.path))?[.size] as? UInt64) ?? 0
}

func logLines(since offset: UInt64) -> [String] {
    guard let handle = try? FileHandle(forReadingFrom: logURL) else { return [] }
    defer { try? handle.close() }
    try? handle.seek(toOffset: offset)
    let data = handle.readDataToEndOfFile()
    return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
}

func outcomes(since offset: UInt64) -> [String] {
    logLines(since: offset).filter { $0.contains("Replacement outcome:") }
}

/// ReTyper's own log time of a line, for intervals the driver cannot observe directly.
func logTime(_ line: String?) -> Date? {
    guard let line, line.hasPrefix("["), let end = line.firstIndex(of: "]") else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
    return formatter.date(from: String(line[line.index(after: line.startIndex)..<end]))
}

// MARK: - Stand

let arguments = CommandLine.arguments
func argument(_ name: String) -> String? {
    guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
    return arguments[index + 1]
}
guard let standPath = argument("--stand"), let outPath = argument("--out") else {
    fail("usage: stand-driver --stand <ReTyperStand.app> --out <directory>", code: 2)
}
let outDirectory = URL(fileURLWithPath: outPath, isDirectory: true)
try? FileManager.default.createDirectory(at: outDirectory, withIntermediateDirectories: true)

var commandCounter = 0

/// Sends a command and waits for the stand to answer with its state file.
func stand(_ action: String, id: String? = nil, _ extra: [String: String] = [:],
           timeout: TimeInterval = 5) -> [String: Any]? {
    commandCounter += 1
    let id = id ?? "state-\(commandCounter)"
    let url = outDirectory.appendingPathComponent("\(id).json")
    try? FileManager.default.removeItem(at: url)
    var info = extra
    info["action"] = action
    info["id"] = id
    DistributedNotificationCenter.default().postNotificationName(
        Notification.Name("com.retyper.stand.command"), object: nil, userInfo: info, deliverImmediately: true)
    let deadline = Date(timeIntervalSinceNow: timeout)
    while Date() < deadline {
        if let data = try? Data(contentsOf: url),
           let state = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if action == "state" { try? FileManager.default.removeItem(at: url) }
            return state
        }
        pump(0.05)
    }
    return nil
}

func standIsReady(_ state: [String: Any]?) -> Bool {
    guard let state else { return false }
    return state["isActive"] as? Bool == true && state["isKeyWindow"] as? Bool == true
        && state["firstResponderIsText"] as? Bool == true
        && NSWorkspace.shared.frontmostApplication?.bundleIdentifier == standBundleID
}

func postOptionTap(hold: useconds_t = 40_000) {
    let down = CGEvent(keyboardEventSource: nil, virtualKey: 58, keyDown: true)!
    down.type = .flagsChanged
    down.flags = .maskAlternate
    down.post(tap: .cghidEventTap)
    usleep(hold)
    let up = CGEvent(keyboardEventSource: nil, virtualKey: 58, keyDown: false)!
    up.type = .flagsChanged
    up.flags = []
    up.post(tap: .cghidEventTap)
}

// MARK: - Preconditions

guard NSRunningApplication.runningApplications(withBundleIdentifier: reTyperBundleID).first != nil else {
    fail("ReTyper is not running", code: 3)
}
guard AXIsProcessTrusted() else { fail("this process may not post key events (Accessibility)", code: 3) }
guard enabledSource(latinLayout) != nil, enabledSource(cyrillicLayout) != nil else {
    fail("\(latinLayout) and \(cyrillicLayout) must both be enabled", code: 3)
}

let originalLayout = currentLayout()
let originalPasteboard = readPasteboard()
let originalLastWord = CFPreferencesCopyAppValue(lastWordKey, reTyperBundleID as CFString)
var ownsSecureInput = false

func restoreEverything() {
    if ownsSecureInput { DisableSecureEventInput(); ownsSecureInput = false }
    CFPreferencesSetAppValue(lastWordKey, originalLastWord, reTyperBundleID as CFString)
    CFPreferencesAppSynchronize(reTyperBundleID as CFString)
    writePasteboard(originalPasteboard)
    _ = selectLayout(originalLayout)
    _ = stand("quit", timeout: 1)
}

func setLastWord(_ enabled: Bool) {
    CFPreferencesSetAppValue(lastWordKey, enabled ? kCFBooleanTrue : kCFBooleanFalse, reTyperBundleID as CFString)
    CFPreferencesAppSynchronize(reTyperBundleID as CFString)
}

let configuration = NSWorkspace.OpenConfiguration()
configuration.activates = true
configuration.arguments = ["--out", outDirectory.path]
configuration.createsNewApplicationInstance = true
NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: standPath), configuration: configuration) { _, error in
    if let error { FileHandle.standardError.write("open failed: \(error)\n".data(using: .utf8)!) }
}
let readyURL = outDirectory.appendingPathComponent("ready.json")
var waited = 0.0
while !FileManager.default.fileExists(atPath: readyURL.path), waited < 10 { pump(0.1); waited += 0.1 }
guard FileManager.default.fileExists(atPath: readyURL.path) else {
    restoreEverything()
    fail("stand did not start", code: 3)
}
pump(0.5)

// MARK: - Run

var results: [[String: Any]] = []
var aborted: String?

for scenario in scenarios {
    if let dependency = scenario.dependsOn,
       results.first(where: { $0["scenario"] as? Int == dependency })?["status"] as? String != "PASS" {
        results.append(["scenario": scenario.number, "title": scenario.title, "status": "SKIP",
                        "problems": ["scenario \(dependency) did not pass"]])
        print("SKIP \(scenario.number). \(scenario.title) — scenario \(dependency) did not pass")
        continue
    }
    if let limitation = scenario.limitation {
        results.append(["scenario": scenario.number, "title": scenario.title, "status": "SKIP", "problems": [limitation]])
        print("SKIP \(scenario.number). \(scenario.title) — \(limitation)")
        continue
    }
    setLastWord(scenario.lastWord)
    if let layout = scenario.layout, !selectLayout(layout) { aborted = "cannot select \(layout)"; break }
    if let text = scenario.text {
        var extra = scenario.standOptions
        extra["text"] = text
        if arguments.contains("--copy-race") {
            extra["duplicateCopyMs"] = "35"
            extra["pasteReadMs"] = "45"
        }
        if arguments.contains("--secure-field") { extra["secureField"] = "true" }
        if let selection = scenario.selection {
            extra["selectionLocation"] = String(selection.location)
            extra["selectionLength"] = String(selection.length)
        }
        guard stand("set", extra) != nil else { aborted = "stand did not answer set"; break }
    }
    let clipboard = scenario.richClipboard ? richClipboardContents() : sentinelContents(scenario.number)
    writePasteboard(clipboard)
    pump(0.4)

    let prefix = String(format: "scenario-%02d", scenario.number)
    let before = stand("snapshot", id: "\(prefix)-before")
    guard standIsReady(before) else {
        aborted = "stand is not the active app before scenario \(scenario.number); no keys posted"
        break
    }
    let beforeText = before?["text"] as? String ?? ""
    // The caret input-source badge in screenshots lags behind programmatic switches;
    // the system value is the source of truth.
    let layoutBefore = currentLayout()
    let logOffset = logSize()

    // Last check right before the keys: never post into another app.
    guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == standBundleID else {
        aborted = "focus left the stand before scenario \(scenario.number); no keys posted"
        break
    }
    if arguments.contains("--secure-input") {
        guard !IsSecureEventInputEnabled(), EnableSecureEventInput() == noErr else {
            aborted = "cannot own secure-input fixture"; break
        }
        ownsSecureInput = true
        guard IsSecureEventInputEnabled() else { aborted = "secure-input fixture did not enable protection"; break }
    }
    postOptionTap()
    usleep(120_000)
    postOptionTap()

    var secondPressAt: Date?
    if let delay = scenario.secondPressDelay {
        let firstDeadline = Date(timeIntervalSinceNow: 4)
        while outcomes(since: logOffset).isEmpty, Date() < firstDeadline { pump(0.01) }
        guard outcomes(since: logOffset).count == 1 else {
            aborted = "scenario \(scenario.number): no first outcome, second hotkey not posted"; break
        }
        pump(delay)
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == standBundleID else {
            aborted = "focus left the stand in scenario \(scenario.number); second hotkey not posted"; break
        }
        // Quicker than the first gesture: a virtual machine stretches every pause.
        postOptionTap(hold: 15_000)
        usleep(40_000)
        postOptionTap(hold: 15_000)
        secondPressAt = Date()
        let secondDeadline = Date(timeIntervalSinceNow: 4)
        while outcomes(since: logOffset).count < 2, Date() < secondDeadline { pump(0.01) }
    }
    var expectedClipboard = scenario.expectedClipboardText.map { [[(.string, $0.data(using: .utf8)!)]] } ?? clipboard
    if scenario.foreignCopy {
        pump(0.15) // the field reads the paste first
        expectedClipboard = [[(.string, "copied-by-someone-else".data(using: .utf8)!)]]
        writePasteboard(expectedClipboard)
    }

    // Wait for ReTyper to report the outcome, then for its clipboard restore (0.5 s after paste).
    var outcomeLines: [String] = []
    let deadline = Date(timeIntervalSinceNow: 4)
    while Date() < deadline {
        outcomeLines = logLines(since: logOffset)
        if outcomeLines.contains(where: { $0.contains("Replacement outcome:") }) { break }
        pump(0.1)
    }
    pump(1.2)
    if ownsSecureInput { DisableSecureEventInput(); ownsSecureInput = false }
    outcomeLines = logLines(since: logOffset)

    let after = stand("snapshot", id: "\(prefix)-after")
    let afterText = after?["text"] as? String
    let layoutAfter = currentLayout()
    let clipboardRestored = sameContents(expectedClipboard, readPasteboard())
    let checkedStrings = [beforeText, scenario.expectedText, "привет"].filter { $0.count >= 2 }
    let logHasText = outcomeLines.contains { line in checkedStrings.contains { line.contains($0) } }

    var problems: [String] = []
    if afterText != scenario.expectedText {
        problems.append("text \(String(reflecting: afterText ?? "<no answer>")) != \(String(reflecting: scenario.expectedText))")
    }
    if let expected = scenario.layout, layoutBefore != expected {
        problems.append("layout before \(layoutBefore) != \(expected)")
    }
    let secureHotkeySuppressed = arguments.contains("--secure-field") && !outcomeLines.contains { $0.contains("Replacement outcome:") }
    if scenario.standOptions["focusAfterCopy"] != nil {
        if after?["otherFocused"] as? Bool != true { problems.append("setup: focus did not move") }
        if after?["otherText"] as? String != "other" {
            problems.append("other field received text \(String(reflecting: after?["otherText"] ?? "?"))")
        }
    }
    if scenario.checksLayout, layoutAfter != scenario.expectedLayout && !(secureHotkeySuppressed && layoutAfter == layoutBefore) {
        problems.append("layout \(layoutAfter) != \(scenario.expectedLayout)")
    }
    if !clipboardRestored { problems.append("clipboard not restored") }
    if let outcome = outcomeLines.last(where: { $0.contains("Replacement outcome:") }) {
        if !outcome.contains(scenario.expectedOutcome) {
            problems.append("outcome is not \(scenario.expectedOutcome): \(outcome)")
        }
    } else if !secureHotkeySuppressed {
        problems.append("no outcome in log")
    }
    if logHasText { problems.append("log contains scenario text") }

    var secondPressInterval: Double?
    if let delay = scenario.secondPressDelay {
        let reported = outcomeLines.filter { $0.contains("Replacement outcome:") }
        // The text ends where it began, so both conversions must be proven by the log.
        if reported.count != 2 || !reported[0].contains("replaced(targetLayoutID: \"\(cyrillicLayout)\"")
            || !reported[1].contains("replaced(targetLayoutID: \"\(latinLayout)\"") {
            problems.append("expected two conversions, there and back")
        }
        if let first = logTime(reported.first), let secondPressAt {
            secondPressInterval = secondPressAt.timeIntervalSince(first)
        }
        // A slow run would pass without testing the race. The restore is due 0.5 s after the paste.
        if let interval = secondPressInterval, delay == 0 ? interval < 0.4 : interval > 0.5 {} else {
            problems.append("setup: second hotkey missed the intended interval")
        }
    }

    let status = problems.isEmpty ? "PASS" : "FAIL"
    results.append([
        "scenario": scenario.number, "title": scenario.title, "status": status, "problems": problems,
        "before": beforeText, "after": afterText ?? NSNull(), "expected": scenario.expectedText,
        "layoutBefore": layoutBefore, "layoutAfter": layoutAfter, "clipboardRestored": clipboardRestored,
        "capture": after?["capture"] ?? "none", "log": outcomeLines,
        "secondHotkeyAfter": secondPressInterval ?? NSNull(),
    ])
    print("\(status) \(scenario.number). \(scenario.title): \(String(reflecting: beforeText)) → "
        + "\(String(reflecting: afterText ?? "?")), layout \(layoutBefore.split(separator: ".").last ?? "")"
        + " → \(layoutAfter.split(separator: ".").last ?? "")"
        + (problems.isEmpty ? "" : " — " + problems.joined(separator: "; ")))
}

restoreEverything()

let passed = results.filter { $0["status"] as? String == "PASS" }.count
let report: [String: Any] = [
    "date": ISO8601DateFormatter().string(from: Date()),
    "macOS": ProcessInfo.processInfo.operatingSystemVersionString,
    "keyboardType": Int(LMGetKbdType()), "keyboardFamily": keyboardFamily.rawValue,
    "results": results, "passed": passed, "total": scenarios.count,
    "aborted": aborted ?? NSNull(),
]
if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
    try? data.write(to: outDirectory.appendingPathComponent("report.json"))
}
print("\(passed)/\(scenarios.count) passed" + (aborted.map { ", aborted: \($0)" } ?? "")
    + " — report: \(outDirectory.appendingPathComponent("report.json").path)")
exit(aborted != nil ? 3 : (passed == scenarios.count ? 0 : 1))
