import Combine
import Foundation

/// Odak/mola zamanlayıcısı.
final class PomodoroTimer: ObservableObject {
    enum Mode: Equatable { case work, rest }
    enum Phase: Equatable { case idle, running, paused }

    @Published private(set) var mode: Mode = .work
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var remaining: Double = 0
    /// Bir tur bitince (odak ya da mola).
    var onFinish: ((Mode) -> Void)?

    private let prefs: Preferences
    private var endDate: Date?
    private var timer: Timer?
    private var cancellables: Set<AnyCancellable> = []

    init(prefs: Preferences) {
        self.prefs = prefs
        remaining = duration(for: .work)
        // Süre ayarı değişince, çalışmıyorsa yeni süreyi göster.
        prefs.$workMinutes.combineLatest(prefs.$breakMinutes)
            .dropFirst()
            .sink { [weak self] _, _ in
                DispatchQueue.main.async {
                    guard let self, self.phase == .idle else { return }
                    self.remaining = self.duration(for: self.mode)
                }
            }
            .store(in: &cancellables)
    }

    func duration(for mode: Mode) -> Double {
        Double(mode == .work ? prefs.workMinutes : prefs.breakMinutes) * 60
    }

    /// 0…1, geçen süre oranı.
    var progress: Double {
        let total = duration(for: mode)
        return total > 0 ? (1 - remaining / total).clamped(to: 0...1) : 0
    }

    func start() {
        if phase == .idle { remaining = duration(for: mode) }
        endDate = Date().addingTimeInterval(remaining)
        phase = .running
        startTicking()
    }

    func pause() {
        guard phase == .running else { return }
        tick()
        phase = .paused
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        timer?.invalidate()
        timer = nil
        phase = .idle
        mode = .work
        remaining = duration(for: .work)
    }

    /// Turu bitirip diğerine geç.
    func skip() {
        timer?.invalidate()
        timer = nil
        mode = mode == .work ? .rest : .work
        phase = .idle
        remaining = duration(for: mode)
    }

    private func startTicking() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let endDate else { return }
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining <= 0 { finish() }
    }

    private func finish() {
        timer?.invalidate()
        timer = nil
        let finished = mode
        mode = mode == .work ? .rest : .work
        phase = .idle
        remaining = duration(for: mode)
        onFinish?(finished)
    }

    /// "24:05" biçimi.
    nonisolated static func format(_ seconds: Double) -> String {
        let total = Int(max(0, seconds).rounded(.up))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    func applyPreview(mode: Mode, phase: Phase, remaining: Double) {
        self.mode = mode
        self.phase = phase
        self.remaining = remaining
    }
}
