import SwiftUI

/// Odak/mola zamanlayıcısı.
struct TimerTabView: View {
    @ObservedObject var timer: PomodoroTimer

    private var tint: Color { timer.mode == .work ? Design.focus : Design.rest }

    var body: some View {
        HStack(spacing: 28) {
            ZStack {
                ProgressRing(fraction: timer.progress, tint: tint, diameter: 120, lineWidth: 8)
                VStack(spacing: 2) {
                    Text(PomodoroTimer.format(timer.remaining))
                        .font(.system(size: 30, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Design.primaryText)
                        .contentTransition(.numericText(countsDown: true))
                    Text(timer.mode == .work ? L.t("Odaklanma zamanı", "Focus time") : L.t("Mola", "Break"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(tint)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                Label(timer.mode == .work ? L.t("Odak", "Focus") : L.t("Mola", "Break"),
                      systemImage: timer.mode == .work ? "brain.head.profile" : "cup.and.saucer.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                HStack(spacing: 10) {
                    Button {
                        timer.phase == .running ? timer.pause() : timer.start()
                    } label: {
                        Image(systemName: timer.phase == .running ? "pause.fill" : "play.fill")
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(IslandButtonStyle(diameter: 44, fill: tint))
                    .help(timer.phase == .running ? L.t("Zamanlayıcıyı duraklat", "Pause timer")
                          : (timer.phase == .paused ? L.t("Zamanlayıcıyı sürdür", "Resume timer") : L.t("Zamanlayıcıyı başlat", "Start timer")))
                    Button { timer.reset() } label: { Image(systemName: "arrow.counterclockwise") }
                        .buttonStyle(IslandButtonStyle(diameter: 34, filled: true))
                        .help(L.t("Zamanlayıcıyı sıfırla", "Reset timer"))
                    Button { timer.skip() } label: { Image(systemName: "forward.end.fill") }
                        .buttonStyle(IslandButtonStyle(diameter: 34, filled: true))
                        .help(L.t("Sonraki tura geç", "Skip to next"))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Design.content, value: timer.phase)
    }
}
