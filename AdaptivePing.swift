import Foundation

struct AdaptivePing {
    private enum Phase {
        case ramping
        case verifying(previousStep: Int)
        case backingOff
    }

    private static let intervals: [TimeInterval] = [1, 2, 5, 10, 15]
    private var phase = Phase.ramping
    private var step = 0
    private var cleanSince: ContinuousClock.Instant
    private var goodReplies = 0
    private var consecutiveTimeouts = 0

    var interval: TimeInterval { Self.intervals[step] }

    init(at now: ContinuousClock.Instant) {
        cleanSince = now
    }

    mutating func record(latency: Double?, usual: Double?, at now: ContinuousClock.Instant) {
        consecutiveTimeouts = latency == nil ? consecutiveTimeouts + 1 : 0

        if case .backingOff = phase {
            if latency == nil {
                step = min(step + 1, Self.intervals.count - 1)
            } else {
                self = Self(at: now)
                goodReplies = 1
            }
            return
        }

        if consecutiveTimeouts >= 3 {
            phase = .backingOff
            step = 1
            return
        }

        let spike = latency.flatMap { reply in
            usual.map { reply >= 2 * $0 && reply - $0 >= 10 }
        } ?? false
        if latency == nil || spike {
            if case .ramping = phase {
                phase = .verifying(previousStep: step)
            } else {
                phase = .ramping
            }
            startStep(0, at: now)
            return
        }

        goodReplies += 1
        guard goodReplies >= 3 else { return }
        switch phase {
        case .verifying(let previousStep):
            phase = .ramping
            startStep(previousStep, at: now)
        case .ramping:
            if step < Self.intervals.count - 1, now - cleanSince >= .seconds(20) {
                startStep(step + 1, at: now)
            }
        case .backingOff:
            break
        }
    }

    private mutating func startStep(_ step: Int, at now: ContinuousClock.Instant) {
        self.step = step
        cleanSince = now
        goodReplies = 0
    }
}
