import SwiftUI

/// Seçilen yapay zekaya yazarak ya da sesle soru sorma. Yanıt aktıkça görünür; altta
/// mikrofon, yazı alanı ve gönder/durdur düğmesi.
struct AssistantTabView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var assistant: AssistantService
    @FocusState private var focused: Bool

    var body: some View {
        Group {
            if assistant.hasKey {
                VStack(spacing: 8) {
                    conversation
                    inputRow
                }
                .padding(.horizontal, 18)
                .padding(.top, 2)
                .padding(.bottom, 10)
            } else {
                TabPlaceholder(
                    symbol: "sparkle",
                    title: L.t("\(assistant.provider.title) için anahtar gerekli", "\(assistant.provider.title) needs a key"),
                    detail: L.t("Kendi \(assistant.provider.company) API anahtarını ayarlardan ekle. Anahtar yalnızca Anahtar Zinciri'nde saklanır.",
                                "Add your own \(assistant.provider.company) API key in Settings. It's stored only in your Keychain.")
                ) {
                    Button { model.openSettings() } label: {
                        Label(L.t("Anahtarı ekle", "Add key"), systemImage: "key.fill")
                    }
                    .buttonStyle(PillButtonStyle())
                }
            }
        }
        .onAppear { focusIfRequested() }
        .onChange(of: model.assistantFocusRequested) { _, requested in
            if requested { focusIfRequested() }
        }
        .onChange(of: focused) { _, editing in model.setEditing(editing) }
        .onDisappear {
            assistant.stopListening()
            model.setEditing(false)
        }
    }

    private func focusIfRequested() {
        guard model.consumeAssistantFocus() else { return }
        DispatchQueue.main.async { focused = true }
    }

    // MARK: - Sohbet

    @ViewBuilder
    private var conversation: some View {
        if assistant.turns.isEmpty && !assistant.isListening {
            emptyState
        } else if PreviewRenderer.isRendering {
            // Önizleme çizicisi kaydırma alanlarını çizemez.
            messages.frame(maxHeight: .infinity, alignment: .bottom)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    messages
                }
                .onChange(of: assistant.turns.last?.text) { _, _ in scrollToEnd(proxy) }
                .onChange(of: assistant.status) { _, _ in scrollToEnd(proxy) }
                .onChange(of: assistant.transcript) { _, _ in scrollToEnd(proxy) }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private var messages: some View {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(assistant.turns) { turn in
                            TurnView(turn: turn, tint: assistant.provider.tint, thinking: assistant.status == .thinking && turn.id == assistant.turns.last?.id)
                                .id(turn.id)
                        }
                        if assistant.isListening {
                            ListeningView(transcript: assistant.transcript, tint: assistant.provider.tint).id("listening")
                        }
                        if case .failed(let message) = assistant.status {
                            Label(message, systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(Design.warning)
                                .id("error")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        let target: AnyHashable? = assistant.isListening ? "listening" : {
            if case .failed = assistant.status { return "error" }
            return assistant.turns.last?.id
        }()
        guard let target else { return }
        withAnimation(.easeOut(duration: 0.15)) { proxy.scrollTo(target, anchor: .bottom) }
    }

    private var emptyState: some View {
        VStack(spacing: 6) {
            Image(systemName: "sparkle")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(assistant.provider.tint)
            Text(L.t("Bir şey sor ya da mikrofona bas", "Ask anything, or tap the mic"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Design.secondaryText)
            if case .failed(let message) = assistant.status {
                Text(message)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Design.warning)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Giriş

    private var inputRow: some View {
        HStack(spacing: 8) {
            Button { assistant.toggleListening() } label: {
                Image(systemName: assistant.isListening ? "waveform" : "mic.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .symbolEffect(.variableColor.iterative, options: .repeating, isActive: assistant.isListening && !Design.reduceMotion)
                    .foregroundStyle(assistant.isListening ? Color.black : Design.primaryText)
            }
            .buttonStyle(IslandButtonStyle(diameter: 28, fill: assistant.isListening ? assistant.provider.tint : nil))
            .disabled(assistant.isBusy)
            .help(assistant.isListening ? L.t("Bitir ve gönder", "Stop and send") : L.t("Sesle sor", "Ask by voice"))

            field

            if assistant.isBusy {
                Button { assistant.stopAnswer() } label: {
                    Image(systemName: "stop.fill").font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(IslandButtonStyle(diameter: 28))
                .foregroundStyle(Design.primaryText)
                .help(L.t("Durdur", "Stop"))
            } else {
                Button { assistant.send() } label: {
                    Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold))
                        .foregroundStyle(assistant.draft.isEmpty ? Design.tertiaryText : Color.black)
                }
                .buttonStyle(IslandButtonStyle(diameter: 28, fill: assistant.draft.isEmpty ? nil : assistant.provider.tint))
                .disabled(assistant.draft.isEmpty)
                .help(L.t("Gönder", "Send"))
            }

            if !assistant.turns.isEmpty {
                Button { assistant.reset() } label: {
                    Image(systemName: "square.and.pencil").font(.system(size: 11.5, weight: .semibold))
                }
                .buttonStyle(IslandButtonStyle(diameter: 28))
                .foregroundStyle(Design.secondaryText)
                .help(L.t("Yeni sohbet", "New chat"))
            }
        }
    }

    private var field: some View {
        Group {
            if PreviewRenderer.isRendering {
                Text(assistant.draft.isEmpty ? assistant.provider.askPrompt : assistant.draft)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(assistant.draft.isEmpty ? Design.tertiaryText : Design.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField("", text: $assistant.draft, prompt: Text(assistant.provider.askPrompt).foregroundStyle(Design.tertiaryText))
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Design.primaryText)
                    .focused($focused)
                    .onSubmit {
                        assistant.send()
                        focused = true
                    }
                    .onChange(of: assistant.draft) { _, text in
                        // Yazmaya başlayınca dinleme durur.
                        if !text.isEmpty { assistant.stopListening() }
                    }
                    .onExitCommand {
                        if assistant.isListening { assistant.stopListening() }
                        else if assistant.isBusy { assistant.stopAnswer() }
                        else { focused = false }
                    }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(focused ? 0.1 : 0.06)))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(focused ? 0.16 : 0.05), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

private struct TurnView: View {
    let turn: AssistantService.Turn
    let tint: Color
    let thinking: Bool

    var body: some View {
        switch turn.role {
        case .user:
            Text(turn.text)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(Design.secondaryText)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .trailing)
        case .assistant:
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "sparkle")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(tint)
                    .symbolEffect(.pulse, options: .repeating, isActive: thinking && !Design.reduceMotion)
                if thinking {
                    Text(L.t("Düşünüyor…", "Thinking…"))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Design.tertiaryText)
                } else {
                    Text(Self.rendered(turn.text))
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Design.primaryText)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// **kalın**, *italik* ve `kod` gibi satır içi Markdown.
    private static func rendered(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

private struct ListeningView: View {
    let transcript: String
    let tint: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "waveform")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
            Text(transcript.isEmpty ? L.t("Dinliyorum…", "Listening…") : transcript)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(transcript.isEmpty ? Design.tertiaryText : Design.primaryText)
                .italic(transcript.isEmpty)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
