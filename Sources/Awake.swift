import AppKit
import IOKit.ps
import IOKit.pwr_mgt

/// Next time the clock shows this hour and minute. A time that has passed means tomorrow.
func nextOccurrence(of time: Date, after now: Date, calendar: Calendar = .current) -> Date {
    let parts = calendar.dateComponents([.hour, .minute], from: time)
    return calendar.nextDate(after: now, matching: parts, matchingPolicy: .nextTime)!
}

struct Conditions {
    var batteryPercent: Int?  // nil when running on the power adapter
    var lidClosed: Bool
    var hot: Bool

    /// Why keep-awake must not run, or nil when it may.
    var stopReason: String? {
        if let batteryPercent, batteryPercent <= 20 { return "Battery is at \(batteryPercent)%. Plug in to keep awake." }
        if lidClosed && hot { return "Stopped because the Mac got too hot with the lid closed." }
        return nil
    }
}

final class Awake {
    private(set) var isOn = false
    private(set) var endsAt: Date?  // nil while on means "until turned off"
    private(set) var message: String?
    private(set) var lidMode = UserDefaults.standard.bool(forKey: "lidMode") {
        didSet { UserDefaults.standard.set(lidMode, forKey: "lidMode") }
    }
    var keepScreenOn = UserDefaults.standard.bool(forKey: "keepScreenOn") {
        didSet {
            UserDefaults.standard.set(keepScreenOn, forKey: "keepScreenOn")
            apply()
        }
    }
    var onChange: () -> Void = {}

    private var systemAssertion = IOPMAssertionID(0)
    private var displayAssertion = IOPMAssertionID(0)
    private var timer: Timer?
    private var restorer: (process: Process, pipe: Pipe)?
    private let rootDomain = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))

    private static let ruleFile = "/etc/sudoers.d/notchawake"
    /// True while this app has disabled system sleep, so a launch after a power loss can undo it.
    private var sleepDisabledByUs: Bool {
        get { UserDefaults.standard.bool(forKey: "sleepDisabledByUs") }
        set { UserDefaults.standard.set(newValue, forKey: "sleepDisabledByUs") }
    }

    init() {
        if sleepDisabledByUs { restoreSleep() }
        observe()
    }

    // MARK: Actions

    func start(until end: Date?) {
        if let reason = conditions.stopReason {
            message = reason
            return onChange()
        }
        isOn = true
        endsAt = end
        message = nil
        schedule()
        apply()
    }

    func stop(_ reason: String? = nil) {
        guard isOn else { return }
        isOn = false
        endsAt = nil
        message = reason
        schedule()
        apply()
        // The lid already closed, so macOS will not act on it again by itself.
        if lidClosed && !hasExternalDisplay { run("/usr/bin/pmset", "sleepnow") }
    }

    /// Turning this on asks for the admin password the first time. `done` runs once that is settled.
    func setLidMode(_ on: Bool, done: @escaping () -> Void) {
        message = nil
        guard on, !FileManager.default.fileExists(atPath: Self.ruleFile) else {
            lidMode = on
            apply()
            return done()
        }
        installRule { installed in
            self.lidMode = installed
            if !installed { self.message = "Lid closed needs your one-time approval." }
            self.apply()
            done()
        }
    }

    // MARK: Applying state

    private func apply() {
        hold(&systemAssertion, kIOPMAssertPreventUserIdleSystemSleep, isOn)
        hold(&displayAssertion, kIOPMAssertPreventUserIdleDisplaySleep, isOn && keepScreenOn && !lidClosed)
        if isOn && systemAssertion == 0 {
            isOn = false
            message = "macOS refused the keep-awake request."
        }
        if isOn && lidMode { disableSleep() } else { restoreSleep() }
        onChange()
    }

    private func hold(_ id: inout IOPMAssertionID, _ type: String, _ wanted: Bool) {
        if wanted && id == 0 {
            let result = IOPMAssertionCreateWithName(
                type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "NotchAwake" as CFString, &id)
            if result != kIOReturnSuccess { id = 0 }
        } else if !wanted && id != 0 {
            IOPMAssertionRelease(id)
            id = 0
        }
    }

    /// Lid-close sleep ignores assertions, so it needs the system-wide switch.
    private func disableSleep() {
        // Already off: either by us, or by another tool whose setting is not ours to undo.
        guard restorer == nil, !rootFlag("SleepDisabled") else { return }
        sleepDisabledByUs = true
        // Restores sleep when the pipe closes, which also happens if this app crashes or is killed.
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "trap '' HUP INT TERM; read -r _; exec /usr/bin/sudo -n /usr/bin/pmset -a disablesleep 0"]
        process.standardInput = pipe
        do { try process.run() } catch { return lidModeFailed() }
        restorer = (process, pipe)
        if run("/usr/bin/sudo", "-n", "/usr/bin/pmset", "-a", "disablesleep", "1") != 0 { lidModeFailed() }
    }

    private func lidModeFailed() {
        restoreSleep()
        lidMode = false
        message = "Lid closed could not be turned on. Normal keep-awake is still on."
    }

    private func restoreSleep() {
        guard sleepDisabledByUs else { return }
        if let restorer {
            try? restorer.pipe.fileHandleForWriting.close()
            restorer.process.waitUntilExit()
            self.restorer = nil
        } else {
            run("/usr/bin/sudo", "-n", "/usr/bin/pmset", "-a", "disablesleep", "0")
        }
        sleepDisabledByUs = rootFlag("SleepDisabled")
        if sleepDisabledByUs { message = "Normal sleep could not be restored. See the README." }
    }

    private func installRule(done: @escaping (Bool) -> Void) {
        let rule = "#\(getuid()) ALL=(root) NOPASSWD: "
            + "/usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1"
        // sudo skips file names containing a dot, so the draft is inert until it is checked and moved.
        let shell = """
            set -e
            /bin/mkdir -p -m 755 /etc/sudoers.d
            f=$(/usr/bin/mktemp /etc/sudoers.d/.notchawake.XXXXXX)
            trap '/bin/rm -f "$f"' EXIT
            printf '%s\\n' '\(rule)' > "$f"
            /usr/sbin/visudo -cf "$f"
            /usr/sbin/chown root:wheel "$f"
            /bin/chmod 0440 "$f"
            /bin/mv "$f" \(Self.ruleFile)
            """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [
            "-e", "on run argv",
            "-e", "do shell script (item 1 of argv) with prompt (item 2 of argv) with administrator privileges",
            "-e", "end run",
            shell, "NotchAwake needs one-time approval to keep this Mac awake with the lid closed.",
        ]
        process.terminationHandler = { p in DispatchQueue.main.async { done(p.terminationStatus == 0) } }
        do { try process.run() } catch { done(false) }
    }

    @discardableResult
    private func run(_ path: String, _ arguments: String...) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        do { try process.run() } catch { return -1 }
        process.waitUntilExit()
        return process.terminationStatus
    }

    // MARK: Watching the Mac (all event driven, no polling)

    private func schedule() {
        timer?.invalidate()
        timer = endsAt.map { end in
            let timer = Timer(fire: end, interval: 0, repeats: false) { [weak self] _ in self?.check() }
            RunLoop.main.add(timer, forMode: .common)
            return timer
        }
    }

    private func check() {
        guard isOn else { return }
        if let endsAt, endsAt <= Date() {
            stop("Ended at \(endsAt.formatted(date: .omitted, time: .shortened)).")
        } else if let reason = conditions.stopReason {
            stop(reason)
        }
    }

    private func lidMoved() {
        if isOn && lidMode && lidClosed && !hasExternalDisplay { run("/usr/bin/pmset", "displaysleepnow") }
        check()
        apply()
    }

    private func observe() {
        let me = Unmanaged.passUnretained(self).toOpaque()

        let battery = IOPSNotificationCreateRunLoopSource({ context in
            Unmanaged<Awake>.fromOpaque(context!).takeUnretainedValue().check()
        }, me).takeRetainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), battery, .commonModes)

        let port = IONotificationPortCreate(kIOMainPortDefault)!
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
        var notifier = io_object_t()
        IOServiceAddInterestNotification(port, rootDomain, kIOGeneralInterest, { context, _, type, _ in
            // kIOPMMessageClamshellStateChange, a C macro Swift cannot import
            guard type == 0xE003_4100 else { return }
            Unmanaged<Awake>.fromOpaque(context!).takeUnretainedValue().lidMoved()
        }, me, &notifier)

        // thermalState must be read once before macOS sends changes.
        _ = ProcessInfo.processInfo.thermalState
        let recheck: (Notification) -> Void = { [weak self] _ in
            self?.schedule()
            self?.check()
        }
        for name in [ProcessInfo.thermalStateDidChangeNotification, .NSSystemClockDidChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main, using: recheck)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: recheck)
    }

    private var conditions: Conditions {
        Conditions(
            batteryPercent: batteryPercent, lidClosed: lidClosed,
            hot: ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue)
    }

    private var batteryPercent: Int? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        for source in sources {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                d[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            else { continue }
            return d[kIOPSCurrentCapacityKey] as? Int
        }
        return nil
    }

    private var lidClosed: Bool { rootFlag("AppleClamshellState") }

    private func rootFlag(_ key: String) -> Bool {
        IORegistryEntryCreateCFProperty(rootDomain, key as CFString, nil, 0)?.takeRetainedValue() as? Bool ?? false
    }

    private var hasExternalDisplay: Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetOnlineDisplayList(16, &ids, &count)
        return ids.prefix(Int(count)).contains { CGDisplayIsBuiltin($0) == 0 }
    }
}
