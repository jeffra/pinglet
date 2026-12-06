import Foundation

struct PingHealth {
    struct Reading {
        let sentAt: ContinuousClock.Instant
        let latency: Double?
    }

    struct Score {
        let points: Int
        let loss: Double
        let averageLatency: Double?
        let recentLatency: Double?
        let usualLatency: Double?
        let timeoutStreak: Int
    }

    private static let recentWindow: Duration = .seconds(5 * 60)
    private static let baselineWindow: Duration = .seconds(60 * 60)
    private static let minimumBaselineReplies = 20
    private var history: [Reading] = []

    mutating func record(_ reading: Reading) {
        history.append(reading)

        // Drop expired samples in batches to avoid shifting the array on every ping.
        let cutoff = reading.sentAt - Self.recentWindow - Self.baselineWindow
        let expired = history.prefix { $0.sentAt < cutoff }.count
        if expired >= 256 {
            history.removeFirst(expired)
        }
    }

    func score(at now: ContinuousClock.Instant) -> Score? {
        let recentStart = now - Self.recentWindow
        let recent = history.suffix(20).drop { $0.sentAt < recentStart }
        guard let oldest = recent.first else { return nil }

        let baselineStart = oldest.sentAt - Self.baselineWindow
        let earlierReplies = history.dropLast(recent.count)
            .drop { $0.sentAt < baselineStart }
            .compactMap(\.latency)
        let recentReplies = recent.compactMap(\.latency)
        let averageLatency = recentReplies.isEmpty ? nil : recentReplies.reduce(0, +) / Double(recentReplies.count)
        let recentLatency = Self.p90(recentReplies)
        let usualLatency = earlierReplies.count >= Self.minimumBaselineReplies
            ? Self.p90(earlierReplies) : nil

        let loss = Double(recent.count - recentReplies.count) / Double(recent.count)
        var points = 100 - 250 * loss
        if let recentLatency, let usualLatency, recentLatency - usualLatency >= 10 {
            points -= 25 * log2(recentLatency / max(usualLatency, 1))
        }

        let timeoutStreak = recent.reversed().prefix { $0.latency == nil }.count
        let ceiling = timeoutStreak >= 3 ? 30.0 : 100.0
        return Score(points: Int(max(0, min(points, ceiling)).rounded()), loss: loss,
                     averageLatency: averageLatency,
                     recentLatency: recentLatency, usualLatency: usualLatency, timeoutStreak: timeoutStreak)
    }

    private static func p90(_ readings: [Double]) -> Double? {
        guard !readings.isEmpty else { return nil }
        let sorted = readings.sorted()
        let rank = Double(sorted.count - 1) * 0.9
        let lower = Int(rank.rounded(.down))
        let upper = Int(rank.rounded(.up))
        return sorted[lower] + (sorted[upper] - sorted[lower]) * (rank - Double(lower))
    }
}
