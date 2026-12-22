import AppKit
import ServiceManagement

/// Borderless window that sits over the menu bar on every Space.
private final class OverlayPanel: NSPanel {
    var takesKeyboard = false
    var onCancel: () -> Void = {}

    init(content: NSView) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        contentView = content
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    override var canBecomeKey: Bool { takesKeyboard }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    override func cancelOperation(_ sender: Any?) { onCancel() }
}

func notchPath(in rect: NSRect) -> NSBezierPath {
    // Starts above the top edge so only the bottom corners look rounded.
    let radius: CGFloat = 10
    return NSBezierPath(
        roundedRect: NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + radius),
        xRadius: radius, yRadius: radius)
}

/// Black shape with rounded bottom corners, like the notch itself.
private final class NotchShape: NSView {
    var onClick: (() -> Void)?
    var onHover: ((Bool) -> Void)? {
        didSet {
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.setFill()
        notchPath(in: bounds).fill()
    }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return onClick != nil
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class NotchController: NSObject {
    private let awake: Awake
    private let glowView = GlowView()
    private lazy var glow = OverlayPanel(content: glowView)
    private let button = OverlayPanel(content: NotchShape())
    private let panel = OverlayPanel(content: NSView())
    private let shadowRoom: CGFloat = 30  // clear border, or the window clips the glass shadow

    private let onSwitch = NSSwitch(), screenSwitch = NSSwitch(), lidSwitch = NSSwitch(), loginSwitch = NSSwitch()
    /// Hours for each segment of `duration`: 0 is no limit, nil is the custom time in `picker`.
    private let durations: [Double?] = [1, 2, 0, nil]
    private let duration = NSSegmentedControl(
        labels: ["1 hr", "2 hr", "∞", "Custom"], trackingMode: .selectOne, target: nil, action: nil)
    private let picker = NSDatePicker()
    private var customRow: NSStackView!
    private let status = NSTextField(wrappingLabelWithString: "")

    private var mainPage: NSStackView!, settingsPage: NSStackView!
    private let styleMenu = NSPopUpButton(), colorMenu = NSPopUpButton()

    /// Icon and time in a black tab that extends the notch to the right.
    private let icon = NSImageView(image: NSImage(systemSymbolName: "cup.and.saucer.fill", accessibilityDescription: nil)!)
    private let timeLabel = NSTextField(labelWithString: "")
    private lazy var tab = NSStackView(views: [icon, timeLabel])
    private var minuteTimer: Timer?
    private let loginError = NSTextField(wrappingLabelWithString: "")

    init(awake: Awake) {
        self.awake = awake
        super.init()
        // Above the glow, so clicking the notch always works.
        button.level = NSWindow.Level(rawValue: button.level.rawValue + 1)
        glow.ignoresMouseEvents = true
        glow.alphaValue = 0

        let notch = button.contentView as! NotchShape
        notch.onClick = { [weak self] in self?.togglePanel() }
        notch.onHover = { [weak self] in self?.showGlow(hovering: $0) }
        notch.setAccessibilityElement(true)
        notch.setAccessibilityRole(.button)
        notch.setAccessibilityLabel("NotchAwake controls")

        // The button above already describes these.
        icon.setAccessibilityElement(false)
        timeLabel.setAccessibilityElement(false)
        icon.symbolConfiguration = .init(pointSize: 13, weight: .medium)
        timeLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        timeLabel.textColor = .white
        tab.spacing = 5
        tab.translatesAutoresizingMaskIntoConstraints = false
        notch.addSubview(tab)
        NSLayoutConstraint.activate([
            tab.trailingAnchor.constraint(equalTo: notch.trailingAnchor, constant: -10),
            tab.centerYAnchor.constraint(equalTo: notch.centerYAnchor),
        ])

        buildPanel()
        awake.onChange = { [weak self] in self?.refresh() }
        NotificationCenter.default.addObserver(
            self, selector: #selector(layout), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(
            self, selector: #selector(hidePanel), name: NSWindow.didResignKeyNotification, object: panel)
        layout()
        refresh()
    }

    // MARK: Panel

    private func buildPanel() {
        panel.takesKeyboard = true
        panel.onCancel = { [weak self] in self?.hidePanel() }
        panel.setAccessibilityLabel("NotchAwake")
        let root = panel.contentView!
        let glass = NSGlassEffectView()
        glass.cornerRadius = 26
        glass.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(glass)
        let content = NSView()
        glass.contentView = content

        picker.datePickerElements = .hourMinute
        picker.datePickerStyle = .textFieldAndStepper
        picker.target = self
        picker.action = #selector(timePicked)
        for (control, action): (NSControl, Selector) in [
            (onSwitch, #selector(onToggled)), (screenSwitch, #selector(screenToggled)), (lidSwitch, #selector(lidToggled)),
            (loginSwitch, #selector(loginToggled)), (duration, #selector(durationPicked)),
            (styleMenu, #selector(stylePicked)), (colorMenu, #selector(colorPicked)),
        ] {
            control.target = self
            control.action = action
        }
        // One main switch, with mini switches for the options under it.
        screenSwitch.controlSize = .mini
        lidSwitch.controlSize = .mini
        loginSwitch.controlSize = .mini
        status.font = .systemFont(ofSize: 11)
        let title = NSTextField(labelWithString: "Keep Awake")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        onSwitch.setAccessibilityLabel(title.stringValue)
        let heading = NSStackView(views: [title, status])
        heading.orientation = .vertical
        heading.alignment = .leading
        heading.spacing = 2

        duration.selectedSegment = 0
        duration.segmentDistribution = .fillEqually
        duration.setAccessibilityLabel("Keep awake for")
        for (i, tip) in ["Keep awake for 1 hour", "Keep awake for 2 hours", "Keep awake until you turn it off",
                         "Keep awake until a time you choose"].enumerated() {
            duration.setToolTip(tip, forSegment: i)
        }
        // VoiceOver would otherwise read the symbol.
        (duration.cell?.accessibilityChildren()?[2] as? NSAccessibilityElement)?.setAccessibilityLabel("No limit")
        customRow = row("Until", picker)
        customRow.edgeInsets.right = 3  // the stepper draws past its own edge
        customRow.isHidden = true
        let length = NSStackView(views: [duration, customRow])
        length.orientation = .vertical
        length.spacing = 10
        for view in [duration, customRow!] { view.widthAnchor.constraint(equalTo: length.widthAnchor).isActive = true }
        screenSwitch.toolTip = "Stops the display turning off while the lid is open"
        lidSwitch.toolTip = "Keeps apps running with the lid closed, including on battery"
        let quit = NSButton(title: "Quit NotchAwake", target: NSApp, action: #selector(NSApplication.terminate))
        quit.controlSize = .small
        let settings = NSButton(title: "Settings", target: self, action: #selector(openSettings))
        settings.controlSize = .small
        let footer = NSStackView(views: [settings, NSView(), quit])

        let main = row(heading, onSwitch), lid = row("Run with Lid Closed", lidSwitch)
        mainPage = page([main, length, row("Keep Screen On", screenSwitch), lid, footer], gapsAfter: [main, length, lid])

        let back = NSButton(
            image: NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "Back")!,
            target: self, action: #selector(closeSettings))
        back.controlSize = .small
        back.toolTip = "Back"
        let settingsTitle = NSTextField(labelWithString: "Settings")
        settingsTitle.font = title.font
        let header = NSStackView(views: [back, settingsTitle, NSView()])
        styleMenu.addItems(withTitles: Style.allCases.map(\.rawValue))
        styleMenu.selectItem(withTitle: Style.saved.rawValue)
        for light in Light.allCases {
            colorMenu.addItem(withTitle: light.rawValue)
            colorMenu.lastItem?.image = light.swatch
        }
        colorMenu.selectItem(withTitle: Light.saved.rawValue)
        loginError.font = status.font
        loginError.isHidden = true
        let color = row("Color", colorMenu)
        settingsPage = page(
            [header, row("Style", styleMenu), color, row("Open at Login", loginSwitch), loginError], gapsAfter: [header, color])
        settingsPage.isHidden = true

        let stack = NSStackView(views: [mainPage, settingsPage])
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)
        NSLayoutConstraint.activate([
            glass.topAnchor.constraint(equalTo: root.topAnchor, constant: shadowRoom),
            glass.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -shadowRoom),
            glass.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: shadowRoom),
            glass.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -shadowRoom),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -18),
            stack.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
            content.widthAnchor.constraint(equalToConstant: 280),
        ] + stack.arrangedSubviews.map { $0.widthAnchor.constraint(equalTo: stack.widthAnchor) })
    }

    private func page(_ rows: [NSView], gapsAfter gaps: [NSView]) -> NSStackView {
        let page = NSStackView(views: rows)
        page.orientation = .vertical
        page.spacing = 10
        for view in gaps { page.setCustomSpacing(18, after: view) }
        for view in rows { view.widthAnchor.constraint(equalTo: page.widthAnchor).isActive = true }
        return page
    }

    private func row(_ title: String, _ control: NSControl) -> NSStackView {
        control.setAccessibilityLabel(title)
        return row(NSTextField(labelWithString: title), control)
    }

    private func row(_ label: NSView, _ control: NSControl) -> NSStackView {
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        control.setContentHuggingPriority(.required, for: .horizontal)
        let row = NSStackView(views: [label, control])
        row.distribution = .fill
        return row
    }

    func showPanel() {
        showPage(settings: false)
        panel.makeKeyAndOrderFront(nil)
    }

    @objc private func hidePanel() {
        panel.orderOut(nil)
        showPage(settings: false)
    }

    @objc private func openSettings() {
        loginSwitch.state = SMAppService.mainApp.status == .enabled ? .on : .off
        loginError.isHidden = true
        showPage(settings: true)
    }
    @objc private func closeSettings() { showPage(settings: false) }

    private func showPage(settings: Bool) {
        mainPage.isHidden = settings
        settingsPage.isHidden = !settings
        refresh()
    }

    private func togglePanel() { panel.isVisible ? hidePanel() : showPanel() }

    // MARK: Controls

    @objc private func onToggled() { onSwitch.state == .on ? start() : awake.stop() }
    @objc private func timePicked() { if awake.isOn { start() } }
    @objc private func durationPicked() {
        let custom = durations[duration.selectedSegment] == nil
        if custom && customRow.isHidden { picker.dateValue = awake.endsAt ?? Date().addingTimeInterval(3600) }
        customRow.isHidden = !custom
        start()
    }
    private func start() {
        switch durations[duration.selectedSegment] {
        case nil: awake.start(until: nextOccurrence(of: picker.dateValue, after: Date()))
        case 0?: awake.start(until: nil)
        case let hours?: awake.start(until: Date().addingTimeInterval(hours * 3600))
        }
    }
    @objc private func stylePicked() {
        Style.saved = Style.allCases[styleMenu.indexOfSelectedItem]
        refresh()
    }
    @objc private func colorPicked() {
        Light.saved = Light.allCases[colorMenu.indexOfSelectedItem]
        refresh()
    }
    @objc private func loginToggled() {
        let app = SMAppService.mainApp
        do {
            if loginSwitch.state == .on { try app.register() } else { try app.unregister() }
        } catch {
            loginError.stringValue = "Open at Login could not be changed: \(error.localizedDescription)"
            loginError.isHidden = false
            fitPanel()
        }
        if app.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        loginSwitch.state = app.status == .enabled ? .on : .off
    }
    @objc private func screenToggled() { awake.keepScreenOn = screenSwitch.state == .on }
    @objc private func lidToggled() {
        // The password prompt takes focus and closes the panel, so bring it back afterwards.
        awake.setLidMode(lidSwitch.state == .on) { [weak self] in self?.showPanel() }
    }

    // MARK: Display

    private func refresh() {
        onSwitch.state = awake.isOn ? .on : .off
        screenSwitch.state = awake.keepScreenOn ? .on : .off
        lidSwitch.state = awake.lidMode ? .on : .off
        status.stringValue = awake.message ?? stateText
        button.contentView?.setAccessibilityValue(stateText)
        updateTab()
        layout()
        showGlow()
    }

    /// Settings shows the chosen look even while off, as a preview.
    private var showsStatus: Bool { awake.isOn || !settingsPage.isHidden }

    private func updateTab() {
        let style = Style.saved
        tab.isHidden = !showsStatus || style == .light
        timeLabel.isHidden = style != .iconAndTime
        icon.contentTintColor = Light.saved.color
        timeLabel.stringValue = awake.endsAt.map { timeLeft(until: $0, from: Date()) } ?? (awake.isOn ? "∞" : "1h 20m")

        minuteTimer?.invalidate()
        minuteTimer = nil
        guard style == .iconAndTime, let end = awake.endsAt else { return }
        // Wakes once a minute, just as the number changes.
        let untilChange = end.timeIntervalSinceNow.truncatingRemainder(dividingBy: 60)
        let timer = Timer(timeInterval: max(untilChange, 0) + 0.1, repeats: false) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(timer, forMode: .common)
        minuteTimer = timer
    }

    /// Full light while on, in the Light style. A faint one on hover shows that the notch can be clicked.
    private func showGlow(hovering: Bool = false) {
        let alpha: CGFloat = showsStatus ? (Style.saved == .light ? 1 : 0) : hovering ? 0.4 : 0
        glowView.show(Light.saved)
        NSAnimationContext.runAnimationGroup {
            $0.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.4
            glow.animator().alphaValue = alpha
        }
    }

    private var stateText: String {
        guard awake.isOn else { return "Off" }
        guard let end = awake.endsAt else { return "On until you turn it off" }
        let time = end.formatted(date: .omitted, time: .shortened)
        return "On until \(Calendar.current.isDateInToday(end) ? "" : "tomorrow, ")\(time)"
    }

    private var notchScreen: NSScreen? { NSScreen.screens.first { $0.safeAreaInsets.top > 0 } }

    @objc private func layout() {
        if let screen = notchScreen, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
            let height = screen.safeAreaInsets.top
            let notch = NSRect(
                x: screen.frame.minX + left.width, y: screen.frame.maxY - height,
                width: screen.frame.width - left.width - right.width, height: height)
            let spread = GlowView.spread
            var shape = notch
            if !tab.isHidden { shape.size.width += tab.fittingSize.width + 20 }
            button.setFrame(shape, display: true)
            button.contentView?.needsDisplay = true
            glow.setFrame(
                NSRect(x: notch.minX - spread, y: notch.minY - spread, width: notch.width + 2 * spread, height: height + spread),
                display: true)
            glow.orderFrontRegardless()
            button.orderFrontRegardless()
        } else {
            glow.orderOut(nil)
            button.orderOut(nil)
        }
        fitPanel()
    }

    private func fitPanel() {
        guard let screen = notchScreen ?? NSScreen.main, let view = panel.contentView else { return }
        // Just below the notch, or below the menu bar on a screen without one.
        let top = screen.frame.maxY - max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY) - 8 + shadowRoom
        let size = view.fittingSize
        panel.setFrame(
            NSRect(x: screen.frame.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height),
            display: true)
    }
}
