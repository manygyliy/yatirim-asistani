import Combine
import Foundation

/// Geri sayım.
final class Countdown: ObservableObject {
    @Published private(set) var minutes = 25
    @Published private(set) var end: Date?
    @Published private(set) var finished = false
    private(set) var total: TimeInterval = 1500
    var onFinish: (() -> Void)?
    private var activity: NSObjectProtocol?

    var isRunning: Bool { end != nil }

    func setMinutes(_ value: Int) {
        guard !isRunning else { return }
        minutes = min(180, max(1, value))
        finished = false
    }

    func toggle(now: Date = Date()) {
        finished = false
        if isRunning { stop(); return }
        total = Double(minutes) * 60
        end = now.addingTimeInterval(total)
        // Arka planda geri sayım yavaşlatılmasın; Mac'in uyumasını engellemez.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep], reason: "Damla: Zamanlayıcı")
    }

    func tick(now: Date) {
        guard let end, now >= end else { return }
        stop()
        finished = true
        onFinish?()
    }

    func remaining(now: Date) -> TimeInterval {
        guard let end else { return finished ? 0 : Double(minutes) * 60 }
        return min(total, max(0, end.timeIntervalSince(now)))
    }

    func percent(now: Date) -> Int { isRunning ? percentage(remaining(now: now), of: total) : finished ? 0 : 100 }

    private func stop() {
        end = nil
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = nil
    }
}
