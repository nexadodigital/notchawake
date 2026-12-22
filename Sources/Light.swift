import AppKit

/// What shows at the notch while keep-awake is on.
enum Style: String, CaseIterable {
    case light = "Light", icon = "Coffee Icon", iconAndTime = "Icon and Time Left"

    static var saved: Style {
        get { UserDefaults.standard.string(forKey: "style").flatMap(Style.init) ?? .light }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "style") }
    }
}

/// "1h 20m", rounded up to the minute so it never reads zero early.
func timeLeft(until end: Date, from now: Date) -> String {
    let minutes = max(1, Int((end.timeIntervalSince(now) / 60).rounded(.up)))
    let (h, m) = (minutes / 60, minutes % 60)
    return h == 0 ? "\(m)m" : m == 0 ? "\(h)h" : "\(h)h \(m)m"
}

enum Light: String, CaseIterable {
    case orange = "Orange", green = "Green", blue = "Blue", pink = "Pink", purple = "Purple"

    static var saved: Light {
        get { UserDefaults.standard.string(forKey: "light").flatMap(Light.init) ?? .orange }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "light") }
    }

    var color: NSColor {
        switch self {
        case .orange: NSColor(srgbRed: 1, green: 0.66, blue: 0.2, alpha: 1)
        case .green: NSColor(srgbRed: 0.25, green: 0.88, blue: 0.42, alpha: 1)
        case .blue: NSColor(srgbRed: 0.2, green: 0.62, blue: 1, alpha: 1)
        case .pink: NSColor(srgbRed: 1, green: 0.38, blue: 0.68, alpha: 1)
        case .purple: NSColor(srgbRed: 0.7, green: 0.42, blue: 1, alpha: 1)
        }
    }

    /// Dot for the menu.
    var swatch: NSImage {
        let image = NSImage(size: NSSize(width: 12, height: 12), flipped: false) { rect in
            color.setFill()
            NSBezierPath(ovalIn: rect.insetBy(dx: 0.5, dy: 0.5)).fill()
            return true
        }
        return image
    }
}

/// Light spilling out from behind the notch: a color seen through a fixed glow-shaped mask.
final class GlowView: NSView {
    static let spread: CGFloat = 30
    private let color = CALayer(), mask = CALayer()

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        color.mask = mask
        layer?.addSublayer(color)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ light: Light) { color.backgroundColor = light.color.cgColor }

    override func layout() {
        super.layout()
        guard !bounds.isEmpty, color.frame != bounds else { return }
        let spread = Self.spread, size = bounds.size
        let image = NSImage(size: size, flipped: false) { _ in
            let glow = NSShadow()
            glow.shadowColor = .black
            glow.shadowBlurRadius = spread * 0.8
            glow.set()
            NSColor.black.setFill()
            let shape = notchPath(in: NSRect(
                x: spread - 1.5, y: spread, width: size.width - 2 * spread + 3, height: size.height - spread))
            shape.fill()
            shape.fill()
            return true
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        color.frame = bounds
        mask.frame = bounds
        mask.contents = image.layerContents(forContentsScale: 2)
        CATransaction.commit()
    }
}
