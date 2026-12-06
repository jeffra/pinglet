import AppKit

final class InternetPing: NSObject, NSApplicationDelegate {
    private static let host = "1.1.1.1"
    private static let intervalKey = "pingInterval"
    private var statusItem: NSStatusItem!
    private let detailItem = NSMenuItem()
    private let latencyItem = NSMenuItem()
    private let streakItem = NSMenuItem()
    private let chart = LatencyChartView()
    private var health = PingHealth()
    private var timer: Timer?
    private var nextProbe = 0
    private var nextResult = 0
    private var completedProbes: [Int: PingHealth.Reading] = [:]

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        let menu = NSMenu()
        menu.autoenablesItems = false
        for item in [detailItem, latencyItem, streakItem] {
            item.isEnabled = false
            menu.addItem(item)
        }

        let chartItem = NSMenuItem()
        chartItem.view = chart
        menu.addItem(chartItem)
        menu.addItem(.separator())

        let defaults = UserDefaults.standard
        defaults.register(defaults: [Self.intervalKey: 5.0])
        let intervalView = PingIntervalView(interval: defaults.double(forKey: Self.intervalKey))
        intervalView.onChange = { [weak self] interval in
            defaults.set(interval, forKey: Self.intervalKey)
            self?.schedulePings(every: interval)
        }
        let intervalItem = NSMenuItem()
        intervalItem.view = intervalView
        menu.addItem(intervalItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Internet Ping", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.target = NSApplication.shared
        menu.addItem(quitItem)
        statusItem.menu = menu

        schedulePings(every: intervalView.interval)
    }

    private func schedulePings(every interval: TimeInterval) {
        let wasPaused = timer == nil
        timer?.invalidate()
        timer = nil
        guard interval > 0 else {
            setStatus("Off", detail: "Pings paused · \(Self.host)")
            return
        }

        let timer = Timer(timeInterval: interval, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        if wasPaused {
            showHealth()
            refresh()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
    }

    @objc private func refresh() {
        let probe = nextProbe
        nextProbe += 1
        let sentAt = ContinuousClock.now

        DispatchQueue.global(qos: .utility).async {
            let reading = PingHealth.Reading(sentAt: sentAt, latency: Self.measureLatency())
            // Keep the chart updating while AppKit tracks the open menu.
            let runLoop = CFRunLoopGetMain()
            CFRunLoopPerformBlock(runLoop, RunLoop.Mode.common.rawValue as CFString) {
                self.finishProbe(probe, reading: reading)
            }
            CFRunLoopWakeUp(runLoop)
        }
    }

    private func finishProbe(_ probe: Int, reading: PingHealth.Reading) {
        // Fast intervals can overlap. Record each result in send order.
        completedProbes[probe] = reading
        let previousResult = nextResult
        while let completed = completedProbes.removeValue(forKey: nextResult) {
            nextResult += 1
            chart.record(completed.latency)
            health.record(completed)
        }
        if timer != nil, nextResult != previousResult {
            showHealth()
        }
    }

    private func showHealth() {
        guard let score = health.score(at: .now) else {
            setStatus("…", detail: "Waiting for pings to \(Self.host)…")
            return
        }

        let emoji: String
        switch score.points {
        case 85...100: emoji = "😎"
        case 60..<85: emoji = "😬"
        default: emoji = "😵"
        }

        let loss = score.loss.formatted(.percent.precision(.fractionLength(0...1)))
        let detail = "Health \(score.points)/100 · \(loss) loss"
        let current = score.recentLatency.map(latencyLabel) ?? "No replies"
        let latency: String
        if let usual = score.usualLatency, score.recentLatency != nil {
            latency = "\(current) vs \(latencyLabel(usual)) usual"
        } else {
            latency = score.usualLatency == nil ? "\(current) · Learning baseline" : current
        }
        let streak = score.timeoutStreak >= 3 ? "\(score.timeoutStreak) consecutive timeouts" : nil
        setStatus("\(emoji) \(score.points)", detail: detail, latency: latency, streak: streak)
    }

    private func latencyLabel(_ latency: Double) -> String {
        latency < 1 ? "<1 ms" : "\(Int(latency.rounded())) ms"
    }

    private func setStatus(_ label: String, detail: String, latency: String? = nil, streak: String? = nil) {
        statusItem.button?.title = label
        detailItem.title = detail
        latencyItem.title = latency ?? ""
        latencyItem.isHidden = latency == nil
        streakItem.title = streak ?? ""
        streakItem.isHidden = streak == nil
        let description = [detail, latency, streak].compactMap { $0 }.joined(separator: "\n")
        statusItem.button?.toolTip = description
        statusItem.button?.setAccessibilityLabel(description)
    }

    private static func measureLatency() -> Double? {
        let ping = Process()
        ping.executableURL = URL(fileURLWithPath: "/sbin/ping")
        ping.arguments = ["-n", "-c", "1", "-W", "1000", "-t", "2", host]
        var environment = ProcessInfo.processInfo.environment
        environment["LC_ALL"] = "C"
        ping.environment = environment

        let output = Pipe()
        ping.standardOutput = output
        ping.standardError = FileHandle.nullDevice
        do {
            try ping.run()
        } catch {
            return nil
        }

        let data = output.fileHandleForReading.readDataToEndOfFile()
        ping.waitUntilExit()
        guard ping.terminationStatus == 0,
              let reply = String(data: data, encoding: .utf8),
              let match = reply.firstMatch(of: #/time[=<]([0-9.]+) ms/#)
        else { return nil }
        return Double(match.1)
    }
}

let application = NSApplication.shared
let delegate = InternetPing()
application.delegate = delegate
application.setActivationPolicy(.accessory)
withExtendedLifetime(delegate) {
    application.run()
}
