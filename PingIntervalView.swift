import AppKit

final class PingIntervalView: NSView {
    private static let intervals: [TimeInterval] = [0, 0.25, 0.5] + (1...60).map { Double($0) }

    private let slider = NSSlider(frame: NSRect(x: 16, y: 4, width: 288, height: 22))
    private let valueLabel = NSTextField(labelWithString: "")
    private(set) var interval: TimeInterval
    var onChange: ((TimeInterval) -> Void)?

    init(interval: TimeInterval) {
        let index = Self.intervals.firstIndex(of: interval) ?? Self.intervals.firstIndex(of: 5)!
        self.interval = Self.intervals[index]
        super.init(frame: NSRect(x: 0, y: 0, width: 320, height: 50))

        let label = NSTextField(labelWithString: "Ping interval")
        label.frame = NSRect(x: 16, y: 28, width: 140, height: 16)
        addSubview(label)

        valueLabel.frame = NSRect(x: 160, y: 28, width: 144, height: 16)
        valueLabel.alignment = .right
        valueLabel.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        valueLabel.textColor = .secondaryLabelColor
        addSubview(valueLabel)

        slider.cell = IntervalSliderCell()
        slider.minValue = 0
        slider.maxValue = Double(Self.intervals.count - 1)
        slider.numberOfTickMarks = Self.intervals.count
        slider.allowsTickMarkValuesOnly = true
        slider.doubleValue = Double(index)
        slider.isContinuous = true
        slider.target = self
        slider.action = #selector(changeInterval)
        slider.setAccessibilityLabel("Ping interval")
        addSubview(slider)
        updateLabel()
    }

    required init?(coder: NSCoder) {
        nil
    }

    @objc private func changeInterval() {
        let selected = Self.intervals[Int(slider.doubleValue.rounded())]
        guard selected != interval else { return }
        interval = selected
        updateLabel()
        onChange?(interval)
    }

    private func updateLabel() {
        let label = interval == 0 ? "Off" : interval.formatted(.number.precision(.fractionLength(0...2))) + " s"
        valueLabel.stringValue = label
        slider.setAccessibilityValueDescription(label)
    }
}

private final class IntervalSliderCell: NSSliderCell {
    // Keep AppKit's discrete stops without drawing 63 tick marks.
    override func drawTickMarks() {}
}
