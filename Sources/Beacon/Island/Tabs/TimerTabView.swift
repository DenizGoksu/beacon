import SwiftUI

/// Odak/mola zamanlayıcısı.
struct TimerTabView: View {
    @ObservedObject var timer: PomodoroTimer

    private var tint: Color { timer.mode == .work ? Design.focus : Design.rest }

    var body: some View {
        HStack(spacing: 24) {
            ZStack {
                ProgressRing(fraction: timer.progress, tint: tint, diameter: 108, lineWidth: 7)
                VStack(spacing: 1) {
                    Text(PomodoroTimer.format(timer.remaining))
                        .font(.system(size: 23, weight: .semibold).monospacedDigit())
                        .foregroundStyle(Design.primaryText)
                        .contentTransition(.numericText(countsDown: true))
                    Text(timer.mode == .work ? L.t("Odak", "Focus") : L.t("Mola", "Break"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(tint)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(timer.mode == .work ? L.t("Odaklanma zamanı", "Focus time") : L.t("Mola zamanı", "Break time"))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Design.primaryText)
                Text(L.t("\(Int(timer.duration(for: .work) / 60)) dk odak · \(Int(timer.duration(for: .rest) / 60)) dk mola",
                         "\(Int(timer.duration(for: .work) / 60)) min focus · \(Int(timer.duration(for: .rest) / 60)) min break"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Design.secondaryText)
                    .padding(.top, 3)
                HStack(spacing: 18) {
                    Button {
                        timer.phase == .running ? timer.pause() : timer.start()
                    } label: {
                        Image(systemName: timer.phase == .running ? "pause.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(IslandButtonStyle(diameter: 40, filled: true))
                    .help(timer.phase == .running ? L.t("Zamanlayıcıyı duraklat", "Pause timer")
                          : (timer.phase == .paused ? L.t("Zamanlayıcıyı sürdür", "Resume timer") : L.t("Zamanlayıcıyı başlat", "Start timer")))
                    Button { timer.reset() } label: { Image(systemName: "arrow.counterclockwise") }
                        .buttonStyle(IslandButtonStyle(diameter: 28))
                        .help(L.t("Zamanlayıcıyı sıfırla", "Reset timer"))
                    Button { timer.skip() } label: { Image(systemName: "forward.end.fill") }
                        .buttonStyle(IslandButtonStyle(diameter: 28))
                        .help(L.t("Sonraki tura geç", "Skip to next"))
                }
                .padding(.top, 14)
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Design.content, value: timer.phase)
    }
}
