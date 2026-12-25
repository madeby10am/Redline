import AppKit

// MARK: - Health levels

enum Health {
    case cool, good, warm, hot

    var color: NSColor {
        switch self {
        case .cool: .systemBlue
        case .good: .systemGreen
        // Plain yellow is unreadable on a light menu bar, so light mode gets a deeper gold.
        case .warm: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                    ? .systemYellow : NSColor(srgbRed: 0.72, green: 0.52, blue: 0, alpha: 1)
            }
        case .hot: .systemRed
        }
    }

    private static func level(_ value: Double, warm: Double, hot: Double) -> Health {
        value >= hot ? .hot : value >= warm ? .warm : .good
    }

    static func cpu(_ fraction: Double) -> Health { level(fraction, warm: 0.60, hot: 0.90) }
    // macOS deliberately keeps RAM full, so only the top end is a problem.
    static func memory(_ fraction: Double) -> Health { level(fraction, warm: 0.85, hot: 0.95) }
    // A temperature that's fine reads as cool blue rather than green.
    static func temperature(_ celsius: Double) -> Health {
        let health = level(celsius, warm: 70, hot: 90)
        return health == .good ? .cool : health
    }
}

// MARK: - Menu bar image

enum BarStyle: String, CaseIterable, Identifiable {
    case gauges, graph, squares, compact

    var id: String { rawValue }

    var name: String {
        switch self {
        case .gauges: "Gauges"
        case .graph: "Full"
        case .squares: "Squares"
        case .compact: "Compact"
        }
    }
}

struct Reading {
    let text: String
    let health: Health
    /// SF Symbol shown inside this reading's gauge.
    let icon: String
    /// Recent values from 0 to 1, oldest first.
    var history: [Double] = []
}

enum MenuBarIcon {
    private static let height: CGFloat = 22
    private static let graphSize = NSSize(width: 30, height: 16)
    private static let squareSize = NSSize(width: 18, height: 18)
    private static let numberFont = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)

    static func image(style: BarStyle, readings: [Reading]) -> NSImage {
        let width: CGFloat
        let draw: () -> Void
        switch style {
        case .gauges:
            width = CGFloat(readings.count) * (gaugeWidth + 4) - 4
            draw = { drawGauges(readings) }
        case .graph, .compact:
            let numbers = style == .compact ? Array(readings.prefix(1)) : readings
            width = graphSize.width + numbers.reduce(0) { $0 + 7 + slotWidth($1) }
            draw = { drawGraph(numbers) }
        case .squares:
            width = CGFloat(readings.count) * (squareSize.width + 3) - 3
            draw = { drawSquares(readings) }
        }

        let image = NSImage(size: NSSize(width: max(width, 1), height: height), flipped: false) { _ in
            draw()
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: Gauges

    private static let gaugeWidth: CGFloat = 23

    /// Speedometers: a 240° dial with an icon inside, colored by that reading's health.
    private static func drawGauges(_ readings: [Reading]) {
        let radius: CGFloat = 9.5
        for (i, reading) in readings.enumerated() {
            let center = NSPoint(x: CGFloat(i) * (gaugeWidth + 4) + gaugeWidth / 2, y: 8.5)
            let value = min(max(reading.history.last ?? 0, 0), 1)

            arc(center, radius, to: 1, color: NSColor.labelColor.withAlphaComponent(0.2))
            if value > 0.01 { arc(center, radius, to: value, color: reading.health.color) }

            drawIcon(reading.icon, at: center)
        }
    }

    private static func drawIcon(_ name: String, at center: NSPoint) {
        let config = NSImage.SymbolConfiguration(pointSize: 9, weight: .bold)
            .applying(.init(paletteColors: [.labelColor]))
        guard let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return }
        icon.draw(in: NSRect(x: center.x - icon.size.width / 2, y: center.y - icon.size.height / 2,
                             width: icon.size.width, height: icon.size.height))
    }

    private static func arc(_ center: NSPoint, _ radius: CGFloat, to: Double, color: NSColor) {
        let path = NSBezierPath()
        path.appendArc(withCenter: center, radius: radius, startAngle: 210,
                       endAngle: 210 - 240 * CGFloat(to), clockwise: true)
        path.lineWidth = 3.5
        path.lineCapStyle = .round
        color.setStroke()
        path.stroke()
    }

    /// CPU history, followed by each reading's number.
    private static func drawGraph(_ readings: [Reading]) {
        guard let cpu = readings.first else { return }
        drawSpark(cpu, in: NSRect(origin: NSPoint(x: 0, y: (height - graphSize.height) / 2), size: graphSize), radius: 4)

        var x = graphSize.width + 7
        for reading in readings {
            let attrs: [NSAttributedString.Key: Any] = [.font: numberFont, .foregroundColor: reading.health.color]
            let size = (reading.text as NSString).size(withAttributes: attrs)
            (reading.text as NSString).draw(at: NSPoint(x: x, y: (height - size.height) / 2), withAttributes: attrs)
            x += slotWidth(reading) + 7
        }
    }

    private static func drawSquares(_ readings: [Reading]) {
        for (i, reading) in readings.enumerated() {
            let origin = NSPoint(x: CGFloat(i) * (squareSize.width + 3), y: (height - squareSize.height) / 2)
            drawSpark(reading, in: NSRect(origin: origin, size: squareSize), radius: 5)
        }
    }

    private static func drawSpark(_ reading: Reading, in box: NSRect, radius: CGFloat) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let clip = NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
        NSColor.labelColor.withAlphaComponent(0.16).setFill()
        clip.fill()
        clip.addClip()

        let history = reading.history
        guard history.count > 1 else { return }
        let step = box.width / CGFloat(history.count - 1)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: box.minX, y: box.minY))
        for (i, value) in history.enumerated() {
            path.line(to: NSPoint(x: box.minX + CGFloat(i) * step,
                                  y: box.minY + box.height * CGFloat(min(max(value, 0), 1))))
        }
        path.line(to: NSPoint(x: box.maxX, y: box.minY))
        path.close()
        reading.health.color.setFill()
        path.fill()
    }

    /// Room for two digits, so the menu bar doesn't jiggle as numbers change. Only 100 makes it wider.
    private static func slotWidth(_ reading: Reading) -> CGFloat {
        let attrs: [NSAttributedString.Key: Any] = [.font: numberFont]
        let usual = reading.text.hasSuffix("%") ? "00%" : "00°"
        return max((reading.text as NSString).size(withAttributes: attrs).width,
                   (usual as NSString).size(withAttributes: attrs).width).rounded(.up)
    }
}
