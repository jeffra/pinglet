import AppKit
import Network

final class InternetPing: NSObject, NSApplicationDelegate {
    private static let host = "1.1.1.1"
    private static let intervalKey = "pingInterval"
    private static let automaticKey = "automaticPings"
    private static let healthyGreen = NSColor(name: nil) { appearance in
        if appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua {
            return NSColor(srgbRed: 0.56, green: 0.78, blue: 0.57, alpha: 1)
        }
        return NSColor(srgbRed: 0.21, green: 0.45, blue: 0.26, alpha: 1)
    }
    private var statusItem: NSStatusItem!
    private let detailItem = NSMenuItem()
    private let latencyItem = NSMenuItem()
    private let streakItem = NSMenuItem()
    private let chart = LatencyChartView()
    private var intervalView: PingIntervalView!
    private let pathMonitor = NWPathMonitor()
    private var path: NWPath?
    private var adaptive = AdaptivePing(at: .now)
    private var usualLatency: Double?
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
        intervalView = PingIntervalView(interval: defaults.double(forKey: Self.intervalKey),
                                        isAutomatic: defaults.bool(forKey: Self.automaticKey))
        intervalView.onChange = { [weak self] interval in
            defaults.set(interval, forKey: Self.intervalKey)
            self?.scheduleManualPings(every: interval)
        }
        intervalView.onAutomaticChange = { [weak self] isAutomatic in
            defaults.set(isAutomatic, forKey: Self.automaticKey)
            self?.updateMode()
        }
        let intervalItem = NSMenuItem()
        intervalItem.view = intervalView
        menu.addItem(intervalItem)
        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Pinglet", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        quitItem.target = NSApplication.shared
        menu.addItem(quitItem)
        statusItem.menu = menu

        pathMonitor.pathUpdateHandler = { [weak self] path in
            Self.onMainRunLoop { self?.networkPathChanged(to: path) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "local.internet-ping.network-path"))
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(didWake),
                                                          name: NSWorkspace.didWakeNotification, object: nil)
        updateMode()
    }

    private func updateMode() {
        if intervalView.isAutomatic {
            restartAutomaticPings()
        } else {
            discardPendingProbes()
            scheduleManualPings(every: intervalView.interval, immediately: true)
        }
    }

    private func networkPathChanged(to path: NWPath) {
        guard self.path != path else { return }
        let hadPath = self.path != nil
        self.path = path
        guard intervalView.isAutomatic else { return }
        if hadPath {
            health = PingHealth()
            usualLatency = nil
        }
        restartAutomaticPings()
    }

    @objc private func didWake() {
        Self.onMainRunLoop { [weak self] in
            guard let self, self.intervalView.isAutomatic else { return }
            self.restartAutomaticPings()
        }
    }

    private func restartAutomaticPings() {
        discardPendingProbes()
        adaptive = AdaptivePing(at: .now)
        guard path?.status == .satisfied else {
            schedulePings(every: 0)
            intervalView.showAutomaticInterval(nil)
            setStatus("Offline", detail: "Waiting for a network connection")
            return
        }
        showHealth()
        intervalView.showAutomaticInterval(adaptive.interval)
        schedulePings(every: adaptive.interval, immediately: true)
    }

    private func scheduleManualPings(every interval: TimeInterval, immediately: Bool = false) {
        guard interval > 0 else {
            discardPendingProbes()
            schedulePings(every: 0)
            setStatus("Off", detail: "Pings paused · \(Self.host)")
            return
        }
        let startNow = immediately || timer == nil
        if startNow { showHealth() }
        schedulePings(every: interval, immediately: startNow)
    }

    private func schedulePings(every interval: TimeInterval, immediately: Bool = false) {
        guard immediately || timer?.timeInterval != interval else { return }
        timer?.invalidate()
        timer = nil
        guard interval > 0 else { return }

        let timer = Timer(timeInterval: interval, target: self, selector: #selector(refresh), userInfo: nil, repeats: true)
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        if immediately { refresh() }
    }

    private func discardPendingProbes() {
        nextResult = nextProbe
        completedProbes.removeAll()
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        pathMonitor.cancel()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func refresh() {
        let probe = nextProbe
        nextProbe += 1
        let sentAt = ContinuousClock.now

        DispatchQueue.global(qos: .utility).async {
            let reading = PingHealth.Reading(sentAt: sentAt, latency: Self.measureLatency())
            Self.onMainRunLoop {
                self.finishProbe(probe, reading: reading)
            }
        }
    }

    private static func onMainRunLoop(_ work: @escaping () -> Void) {
        // Keep updates running while AppKit tracks the open menu.
        let runLoop = CFRunLoopGetMain()
        CFRunLoopPerformBlock(runLoop, RunLoop.Mode.common.rawValue as CFString, work)
        CFRunLoopWakeUp(runLoop)
    }

    private func finishProbe(_ probe: Int, reading: PingHealth.Reading) {
        // Fast intervals can overlap. Record each result in send order.
        guard probe >= nextResult else { return }
        completedProbes[probe] = reading
        let previousResult = nextResult
        while let completed = completedProbes.removeValue(forKey: nextResult) {
            nextResult += 1
            chart.record(completed.latency)
            health.record(completed)
            if intervalView.isAutomatic {
                adaptive.record(latency: completed.latency, usual: usualLatency, at: .now)
            }
        }
        guard nextResult != previousResult else { return }
        showHealth()
        if intervalView.isAutomatic, timer?.timeInterval != adaptive.interval {
            intervalView.showAutomaticInterval(adaptive.interval)
            schedulePings(every: adaptive.interval)
        }
    }

    private func showHealth() {
        let score = health.score(at: .now)
        usualLatency = score?.usualLatency
        guard let score else {
            setStatus("…", detail: "Waiting for pings to \(Self.host)…")
            return
        }

        let emoji: String
        let color: NSColor
        switch score.points {
        case 85...100:
            emoji = "😎"
            color = Self.healthyGreen
        case 60..<85:
            emoji = "😬"
            color = .systemOrange
        default:
            emoji = "😵"
            color = .systemRed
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
        let average = score.averageLatency.map(latencyLabel)
        setStatus(emoji, detail: detail, latency: latency, streak: streak,
                  average: average, latencyColor: color)
    }

    private func latencyLabel(_ latency: Double) -> String {
        latency < 1 ? "<1 ms" : "\(Int(latency.rounded())) ms"
    }

    private func setStatus(_ label: String, detail: String, latency: String? = nil,
                           streak: String? = nil, average: String? = nil, latencyColor: NSColor? = nil) {
        if let button = statusItem.button {
            if let latencyColor {
                let font = button.font ?? NSFont.menuBarFont(ofSize: 0)
                let title = NSMutableAttributedString(string: label + " ", attributes: [.font: font])
                title.append(NSAttributedString(string: average ?? "—",
                                                attributes: [.font: font, .foregroundColor: latencyColor]))
                button.attributedTitle = title
            } else {
                button.title = label
            }
        }
        detailItem.title = detail
        latencyItem.title = latency ?? ""
        latencyItem.isHidden = latency == nil
        streakItem.title = streak ?? ""
        streakItem.isHidden = streak == nil
        let averageDescription = average.map { "Average latency \($0)" }
        let description = [detail, averageDescription, latency, streak].compactMap { $0 }.joined(separator: "\n")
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
