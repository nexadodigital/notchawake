import AppKit

/// `NotchAwake --self-test` checks the end-time and stop rules.
func selfTest() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    func at(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    let now = at(22, 14, 30)
    precondition(nextOccurrence(of: at(1, 18, 30), after: now, calendar: calendar) == at(22, 18, 30), "later today")
    precondition(nextOccurrence(of: at(1, 7, 0), after: now, calendar: calendar) == at(23, 7, 0), "tomorrow")
    precondition(nextOccurrence(of: now, after: now, calendar: calendar) == at(23, 14, 30), "exactly now")

    func stops(_ battery: Int?, lid: Bool = false, hot: Bool = false) -> Bool {
        Conditions(batteryPercent: battery, lidClosed: lid, hot: hot).stopReason != nil
    }
    precondition(stops(19) && stops(20) && !stops(21) && !stops(nil), "battery")
    precondition(stops(nil, lid: true, hot: true) && !stops(nil, hot: true) && !stops(nil, lid: true), "heat")

    func left(_ seconds: Double) -> String { timeLeft(until: now.addingTimeInterval(seconds), from: now) }
    precondition(left(4800) == "1h 20m" && left(7200) == "2h" && left(3541) == "1h" && left(3540) == "59m", "time left")
    precondition(left(61) == "2m" && left(60) == "1m" && left(5) == "1m", "last minutes")
    print("self-test passed")
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let awake = Awake()
    private lazy var notch = NotchController(awake: awake)

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Opened at login: stay out of the way until the notch is clicked.
        let launch = NSAppleEventManager.shared().currentAppleEvent
        let atLogin = launch?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        if atLogin { _ = notch } else { notch.showPanel() }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        notch.showPanel()
        return false
    }
    func applicationWillTerminate(_ notification: Notification) { awake.stop() }
}

if CommandLine.arguments.contains("--self-test") {
    selfTest()
    exit(0)
}
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApp.setActivationPolicy(.accessory)
NSApp.run()
