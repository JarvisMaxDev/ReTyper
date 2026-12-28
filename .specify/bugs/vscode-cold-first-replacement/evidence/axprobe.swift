import Cocoa
let pid = pid_t(CommandLine.arguments[1])!
let request = CommandLine.arguments[2]   // none | manual
func attr(_ e: AXUIElement, _ n: String) -> (CFTypeRef?, Int32) { var v: CFTypeRef?; let r = AXUIElementCopyAttributeValue(e, n as CFString, &v); return (v, r.rawValue) }
func describe(_ e: AXUIElement) -> String {
    let (v, err) = attr(e, kAXFocusedUIElementAttribute)
    guard let v else { return "err=\(err)" }
    let f = v as! AXUIElement
    let r = attr(f, kAXSelectedTextRangeAttribute).0
    return "role=\(attr(f, kAXRoleAttribute).0 as? String ?? "-") classes=\((attr(f, "AXDOMClassList").0 as? [String] ?? []).joined(separator: ".")) range=\(r.map{ "\($0)".suffix(40) } ?? "-") window=\(attr(f, kAXWindowAttribute).1)"
}
let app = AXUIElementCreateApplication(pid), sys = AXUIElementCreateSystemWide()
let start = ProcessInfo.processInfo.systemUptime
func t() -> Int { Int((ProcessInfo.processInfo.systemUptime - start) * 1000) }
print("front", NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1, "target", pid)
print("before sys:", describe(sys)); print("before app:", describe(app))
let m = attr(app, "AXManualAccessibility"), en = attr(app, "AXEnhancedUserInterface")
print("manual:", m.0 ?? "nil" as CFString, m.1, "enhanced:", en.0 ?? "nil" as CFString, en.1)
if request == "manual" { print("set", AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue).rawValue, "ms", t()) }
var last = ""
while t() < 5000 {
    let now = "sys[\(describe(sys))] app[\(describe(app))]"
    if now != last { print(t(), now); last = now }
    usleep(20_000)
}
