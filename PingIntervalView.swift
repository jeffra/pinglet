import AppKit

final class PingIntervalView: NSView {
    private static let intervals: [TimeInterval] = [0, 0.25, 0.5] + (1...60).map { Double($0) }

    private let slider = NSSlider(frame: NSRect(x: 16, y: 4, width: 288, height: 22))
    private let valueLabel = NSTextField(labelWithString: "")
    private let autoButton = NSButton(checkboxWithTitle: "Auto", target: nil, action: nil)
    private(set) var interval: TimeInterval
    private(set) var isAutomatic: Bool
    private var automaticInterval: TimeInterval?
    var onChange: ((TimeInterval) -> Void)?
    var onAutomaticChange: ((Bool) -> Void)?

    init(interval: TimeInterval, isAutomatic: Bool) {
        let index = Self.intervals.firstIndex(of: interval) ?? Self.intervals.firstIndex(of: 5)!
        self.interval = Self.intervals[index]
        self.isAutomatic = isAutomatic
        super.init(frame: NSRect(x: 0, y: 0, width: 320, height: 50))

        let label = NSTextField(labelWithString: "Ping interval")
        label.frame = NSRect(x: 16, y: 28, width: 94, height: 16)
        addSubview(label)

        autoButton.frame = NSRect(x: 115, y: 27, width: 70, height: 18)
        autoButton.state = isAutomatic ? .on : .off
        autoButton.target = self
        autoButton.action = #selector(changeAutomatic)
        addSubview(autoButton)

        valueLabel.frame = NSRect(x: 188, y: 28, width: 116, height: 16)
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
        slider.isEnabled = !isAutomatic
        slider.target = self
        slider.action = #selector(changeInterval)
        slider.setAccessibilityLabel("Ping interval")
        addSubview(slider)
        updateLabel()
    }

    required init?(coder: NSCoder) {
        nil
    }

    func showAutomaticInterval(_ interval: TimeInterval?) {
        automaticInterval = interval
        updateLabel()
    }

    @objc private func changeAutomatic() {
        isAutomatic = autoButton.state == .on
        slider.isEnabled = !isAutomatic
        updateLabel()
        onAutomaticChange?(isAutomatic)
    }

    @objc private func changeInterval() {
        let selected = Self.intervals[Int(slider.doubleValue.rounded())]
        guard selected != interval else { return }
        interval = selected
        updateLabel()
        onChange?(interval)
    }

    private func updateLabel() {
        let displayedInterval = isAutomatic ? automaticInterval : interval
        let label = displayedInterval.map(intervalLabel) ?? "Offline"
        valueLabel.stringValue = label
        slider.setAccessibilityValueDescription(label)
    }

    private func intervalLabel(_ interval: TimeInterval) -> String {
        interval == 0 ? "Off" : interval.formatted(.number.precision(.fractionLength(0...2))) + " s"
    }
}

private final class IntervalSliderCell: NSSliderCell {
    // Keep AppKit's discrete stops without drawing 63 tick marks.
    override func drawTickMarks() {}
}
