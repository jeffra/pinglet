import AppKit

final class LatencyChartView: NSView {
    private static let oldestPingsAgo = 50
    private static let capacity = oldestPingsAgo + 1
    private var history: [Double?] = []

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 320, height: 168))
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Ping history. Waiting for the first reading.")
    }

    required init?(coder: NSCoder) {
        nil
    }

    func record(_ latency: Double?) {
        if history.count == Self.capacity {
            history.removeFirst()
        }
        history.append(latency)

        let timeouts = history.filter { $0 == nil }.count
        setAccessibilityLabel("Ping history. \(history.count) recorded, \(timeouts) timed out.")
        needsDisplay = true
        if window != nil {
            displayIfNeeded()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let margins = NSEdgeInsets(top: 22, left: 47, bottom: 32, right: 16)
        let plot = CGRect(x: bounds.minX + margins.left, y: bounds.minY + margins.bottom,
                          width: bounds.width - margins.left - margins.right,
                          height: bounds.height - margins.top - margins.bottom)
        let scale = Scale(values: history.compactMap { $0 })
        let labels: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]

        func xPosition(pingsAgo: Int) -> CGFloat {
            plot.maxX - CGFloat(pingsAgo) * plot.width / CGFloat(Self.oldestPingsAgo)
        }

        func yPosition(latency: Double) -> CGFloat {
            plot.minY + CGFloat((latency - scale.minimum) / (scale.maximum - scale.minimum)) * plot.height
        }

        func drawLabel(_ text: String, x: CGFloat, y: CGFloat, alignment: CGFloat) {
            let size = text.size(withAttributes: labels)
            text.draw(at: CGPoint(x: x - size.width * alignment, y: y), withAttributes: labels)
        }

        NSColor.separatorColor.setStroke()
        let axes = NSBezierPath()
        axes.move(to: CGPoint(x: plot.minX, y: plot.maxY))
        axes.line(to: CGPoint(x: plot.minX, y: plot.minY))
        axes.line(to: CGPoint(x: plot.maxX, y: plot.minY))
        for tick in scale.ticks {
            let y = yPosition(latency: tick)
            if y > plot.minY {
                axes.move(to: CGPoint(x: plot.minX, y: y))
                axes.line(to: CGPoint(x: plot.maxX, y: y))
            }
            drawLabel(String(Int(tick)), x: plot.minX - 6, y: y - 6, alignment: 1)
        }
        for pingsAgo in stride(from: Self.oldestPingsAgo, through: 0, by: -10) {
            let x = xPosition(pingsAgo: pingsAgo)
            axes.move(to: CGPoint(x: x, y: plot.minY))
            axes.line(to: CGPoint(x: x, y: plot.minY - 4))
            drawLabel(pingsAgo == 0 ? "Now" : String(pingsAgo),
                      x: x, y: plot.minY - 17, alignment: 0.5)
        }
        axes.lineWidth = 0.5
        axes.stroke()
        drawLabel("ms", x: plot.minX - 6, y: plot.maxY + 7, alignment: 1)
        drawLabel("Pings ago", x: plot.midX, y: 2, alignment: 0.5)

        let points: [CGPoint?] = history.enumerated().map { index, latency in
            let x = xPosition(pingsAgo: history.count - 1 - index)
            return latency.map { CGPoint(x: x, y: yPosition(latency: $0)) }
        }
        drawSamples(points)

        let timeoutMarks = NSBezierPath()
        for (index, point) in points.enumerated() where point == nil {
            let x = xPosition(pingsAgo: history.count - 1 - index)
            let y = plot.minY
            let radius: CGFloat = 2.5
            timeoutMarks.move(to: CGPoint(x: x - radius, y: y - radius))
            timeoutMarks.line(to: CGPoint(x: x + radius, y: y + radius))
            timeoutMarks.move(to: CGPoint(x: x - radius, y: y + radius))
            timeoutMarks.line(to: CGPoint(x: x + radius, y: y - radius))
        }
        NSColor.systemRed.setStroke()
        timeoutMarks.lineWidth = 1.5
        timeoutMarks.lineCapStyle = .round
        timeoutMarks.stroke()
    }

    private func drawSamples(_ points: [CGPoint?]) {
        let line = NSBezierPath()
        var previousPoint: CGPoint?
        for point in points {
            if let point {
                if previousPoint == nil {
                    line.move(to: point)
                } else {
                    line.line(to: point)
                }
            }
            previousPoint = point
        }
        NSColor.systemBlue.setStroke()
        line.lineWidth = 1.5
        line.lineJoinStyle = .round
        line.stroke()

        NSColor.systemBlue.setFill()
        for (index, point) in points.enumerated() {
            guard let point else { continue }
            let radius: CGFloat = index == points.count - 1 ? 2.6 : 1.6
            NSBezierPath(ovalIn: CGRect(x: point.x - radius, y: point.y - radius,
                                        width: 2 * radius, height: 2 * radius)).fill()
        }
    }

    private struct Scale {
        let minimum: Double
        let maximum: Double
        let ticks: [Double]

        init(values: [Double]) {
            guard let low = values.min(), let high = values.max() else {
                minimum = 0
                maximum = 1
                ticks = []
                return
            }

            let padding = max(1, (high - low) * 0.1, high * 0.05)
            let lowerBound = max(0, low - padding)
            let upperBound = high + padding
            let targetStep = max(1, (upperBound - lowerBound) / 4)
            let magnitude = pow(10, floor(log10(targetStep)))
            let step = ([1.0, 2, 5].first { $0 * magnitude >= targetStep } ?? 10) * magnitude
            let firstTick = Int(floor(lowerBound / step))
            let lastTick = Int(ceil(upperBound / step))
            minimum = Double(firstTick) * step
            maximum = Double(lastTick) * step
            ticks = (firstTick...lastTick).map { Double($0) * step }
        }
    }
}
