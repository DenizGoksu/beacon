import AVFoundation
import Combine
import Foundation
import Speech

/// Adadan yapay zekaya soru sorma (isteğe bağlı, varsayılan kapalı).
/// Sağlayıcı ayarlardan seçilir: Claude, ChatGPT, Gemini ya da Grok.
///
/// - Kullanıcının o sağlayıcıdan aldığı kendi API anahtarı yalnızca Anahtar
///   Zinciri'nde saklanır; diske, ayarlara ya da kayıtlara yazılmaz.
/// - İstekler yalnızca seçilen sağlayıcının sabit API adresine gider. Sohbet
///   yalnızca bellekte tutulur; "Yeni sohbet", sağlayıcı değişimi ya da Beacon
///   kapanınca silinir.
/// - Ses, macOS'un konuşma tanımasıyla yazıya çevrilir; destekleniyorsa
///   cihaz üzerinde. Ses kaydı saklanmaz, sağlayıcıya yalnızca yazı gider.
final class AssistantService: ObservableObject {
    struct Turn: Identifiable, Equatable {
        enum Role { case user, assistant }
        let id = UUID()
        let role: Role
        var text: String
    }

    enum Status: Equatable {
        case idle
        case listening
        case thinking
        case answering
        case failed(String)
    }

    @Published fileprivate(set) var turns: [Turn] = []
    @Published fileprivate(set) var status: Status = .idle
    @Published var draft = ""
    @Published fileprivate(set) var hasKey = false
    /// Sohbetin yürüdüğü sağlayıcı; ayarlardan değişince sohbet sıfırlanır.
    @Published private(set) var provider: AIProvider
    /// Konuşurken anlık yazıya dökülen metin.
    @Published fileprivate(set) var transcript = ""

    var isBusy: Bool { status == .thinking || status == .answering }

    private let prefs: Preferences
    /// API'ye gönderilen geçmiş: asistan yanıtları sağlayıcının ham biçimiyle
    /// birlikte, hiç değiştirilmeden saklanır (düşünme blokları dahil).
    private var history: [AssistantMessage] = []
    private var cancellables: Set<AnyCancellable> = []
    private var task: Task<Void, Never>?
    private let speech = SpeechInput()
    private let synthesizer = AVSpeechSynthesizer()
    /// Son soru sesle mi soruldu; yanıt yalnızca o zaman sesli okunur.
    private var askedByVoice = false

    /// Bu kadar mesajdan sonra sohbet kendiliğinden yenilenir (maliyet ve hız).
    private static let maxMessages = 24

    init(prefs: Preferences) {
        self.prefs = prefs
        provider = prefs.aiProvider
        hasKey = AssistantKeychain.exists(prefs.aiProvider)
        prefs.$aiProvider.dropFirst().removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] provider in
                guard let self else { return }
                self.reset()
                self.provider = provider
                self.hasKey = AssistantKeychain.exists(provider)
            }
            .store(in: &cancellables)
        speech.onTranscript = { [weak self] text in self?.transcript = text }
        speech.onFinish = { [weak self] text in self?.finishedListening(text) }
        speech.onError = { [weak self] message in self?.status = .failed(message) }
    }

    // MARK: - Anahtar

    func saveKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 512 else { return }
        AssistantKeychain.save(trimmed, for: provider)
        hasKey = AssistantKeychain.exists(provider)
        if case .failed = status { status = .idle }
    }

    func deleteKey() {
        AssistantKeychain.delete(provider)
        hasKey = false
        reset()
    }

    /// Ayarlarda başka bir sağlayıcının anahtarı var mı (liste için).
    func hasKey(for provider: AIProvider) -> Bool { AssistantKeychain.exists(provider) }

    // MARK: - Soru

    func send() {
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isBusy else { return }
        draft = ""
        ask(question, byVoice: false)
    }

    func reset() {
        task?.cancel()
        task = nil
        _ = speech.stop(send: false)
        synthesizer.stopSpeaking(at: .immediate)
        turns = []
        history = []
        transcript = ""
        draft = ""
        status = .idle
    }

    func stopAnswer() {
        task?.cancel()
        synthesizer.stopSpeaking(at: .immediate)
    }

    private func ask(_ question: String, byVoice: Bool) {
        guard let key = AssistantKeychain.read(provider) else {
            hasKey = false
            status = .failed(L.t("Önce ayarlardan API anahtarını ekle.", "Add your API key in Settings first."))
            return
        }
        synthesizer.stopSpeaking(at: .immediate)
        if history.count >= Self.maxMessages {
            turns = []
            history = []
        }
        askedByVoice = byVoice
        turns.append(Turn(role: .user, text: question))
        turns.append(Turn(role: .assistant, text: ""))
        history.append(AssistantMessage(role: .user, text: question))
        status = .thinking

        let request = AssistantRequest(provider: provider, key: key, model: prefs.aiModel(for: provider), history: history)
        task?.cancel()
        task = Task { @MainActor [weak self] in
            do {
                let raw = try await request.stream { text in
                    await MainActor.run { self?.appendAnswer(text) }
                }
                self?.finishAnswer(raw: raw)
            } catch is CancellationError {
                self?.cancelledAnswer()
            } catch let error as URLError where error.code == .cancelled {
                self?.cancelledAnswer()
            } catch {
                self?.failAnswer((error as? AssistantError)?.message ?? Self.describe(error))
            }
        }
    }

    private func appendAnswer(_ text: String) {
        guard var last = turns.last, last.role == .assistant else { return }
        last.text += text
        turns[turns.count - 1] = last
        status = .answering
    }

    private static func describe(_ error: any Error) -> String {
        if let error = error as? URLError {
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost: return L.t("İnternet bağlantısı yok.", "No internet connection.")
            case .timedOut: return L.t("Yanıt zaman aşımına uğradı.", "The request timed out.")
            default: break
            }
        }
        return L.t("Bağlantı hatası.", "Connection error.")
    }

    private func finishAnswer(raw: [[String: Any]]?) {
        let answer = turns.last?.text ?? ""
        guard !answer.isEmpty else {
            failAnswer(L.t("Yanıt boş geldi; tekrar dene.", "Got an empty answer; try again."))
            return
        }
        history.append(AssistantMessage(role: .assistant, text: answer, raw: raw))
        status = .idle
        if askedByVoice, prefs.assistantSpeaksAnswers, !answer.isEmpty {
            speak(answer)
        }
    }

    /// Yarım kalan soru geçmişten çıkarılır; sohbet tutarlı kalır.
    private func cancelledAnswer() {
        dropUnansweredQuestion()
        status = .idle
    }

    private func failAnswer(_ message: String) {
        dropUnansweredQuestion()
        status = .failed(message)
    }

    private func dropUnansweredQuestion() {
        if history.last?.role == .user { history.removeLast() }
        if let last = turns.last, last.role == .assistant, last.text.isEmpty {
            turns.removeLast()
            if turns.last?.role == .user { turns.removeLast() }
        }
    }

    // MARK: - Ses

    var isListening: Bool { status == .listening }

    func toggleListening() {
        if isListening {
            // İzin beklenirken basıldıysa henüz dinleme yoktur; durum sıfırlanır.
            if !speech.stop(send: true) { transcript = ""; status = .idle }
            return
        }
        guard !isBusy else { return }
        synthesizer.stopSpeaking(at: .immediate)
        transcript = ""
        status = .listening
        speech.start(locale: prefs.locale)
    }

    func stopListening() {
        guard isListening else { return }
        _ = speech.stop(send: false)
        transcript = ""
        status = .idle
    }

    private func finishedListening(_ text: String) {
        transcript = ""
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard status == .listening else { return }
        guard !question.isEmpty else { status = .idle; return }
        ask(question, byVoice: true)
    }

    private func speak(_ text: String) {
        let plain = text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        let utterance = AVSpeechUtterance(string: plain)
        utterance.voice = AVSpeechSynthesisVoice(language: prefs.isTurkish ? "tr-TR" : "en-US")
        synthesizer.speak(utterance)
    }
}

// MARK: - Önizleme

extension AssistantService {
    func applyPreview(turns pairs: [(question: String, answer: String)], status: Status = .idle, transcript: String = "", hasKey: Bool = true) {
        turns = pairs.flatMap { [Turn(role: .user, text: $0.question), Turn(role: .assistant, text: $0.answer)] }
        self.status = status
        self.transcript = transcript
        self.hasKey = hasKey
    }
}

// MARK: - Konuşma tanıma

/// Mikrofonu dinleyip yazıya döker; kısa bir sessizlikten sonra kendiliğinden biter.
private final class SpeechInput {
    var onTranscript: ((String) -> Void)?
    var onFinish: ((String) -> Void)?
    var onError: ((String) -> Void)?

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var recognition: SFSpeechRecognitionTask?
    private var text = ""
    private var silenceWork: DispatchWorkItem?
    private var running = false
    /// İzin istenirken vazgeçildiyse dinleme hiç başlamaz.
    private var wanted = false

    /// Bu kadar sessizlikten sonra soru gönderilir.
    private static let silence: TimeInterval = 1.6

    func start(locale: Locale) {
        wanted = true
        authorize { [weak self] granted in
            guard let self, self.wanted else { return }
            guard granted else {
                self.onError?(L.t("Mikrofon ya da konuşma tanıma izni yok. Sistem Ayarları › Gizlilik'ten açabilirsin.",
                                  "No microphone or speech permission. Allow it in System Settings › Privacy."))
                return
            }
            self.begin(locale: locale)
        }
    }

    /// `send`: o ana kadar söyleneni gönder. Dinleme sürüyor idiyse true.
    @discardableResult
    func stop(send: Bool) -> Bool {
        wanted = false
        guard running else { return false }
        running = false
        silenceWork?.cancel()
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        recognition?.cancel()
        request = nil
        recognition = nil
        let said = text
        text = ""
        if send { onFinish?(said) }
        return true
    }

    private func begin(locale: Locale) {
        guard let recognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer(), recognizer.isAvailable else {
            onError?(L.t("Konuşma tanıma şu an kullanılamıyor.", "Speech recognition isn't available right now."))
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Mümkünse ses Mac'ten hiç çıkmaz.
        if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
        request.addsPunctuation = true
        self.request = request

        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else {
            onError?(L.t("Mikrofon bulunamadı.", "No microphone found."))
            return
        }
        // Ses iş parçacığında çağrılır; istek nesnesi bu kullanım için iş parçacığı güvenlidir.
        nonisolated(unsafe) let audioRequest = request
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: offMain { buffer, _ in
            audioRequest.append(buffer)
        })
        engine.prepare()
        do { try engine.start() } catch {
            input.removeTap(onBus: 0)
            onError?(L.t("Mikrofon açılamadı. Başka bir uygulama kullanıyor olabilir; tekrar dene.",
                         "Couldn't start the microphone. Another app may be using it; try again."))
            return
        }
        running = true
        text = ""
        scheduleSilence(after: 6) // hiç konuşulmazsa

        recognition = recognizer.recognitionTask(with: request, resultHandler: offMain { [weak self] result, error in
            let transcript = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal ?? false
            let failed = error != nil
            DispatchQueue.main.async {
                guard let self, self.running else { return }
                if let transcript {
                    self.text = transcript
                    self.onTranscript?(self.text)
                    if isFinal { self.stop(send: true); return }
                    self.scheduleSilence(after: Self.silence)
                } else if failed {
                    self.stop(send: true)
                }
            }
        })
    }

    private func scheduleSilence(after delay: TimeInterval) {
        silenceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.stop(send: true) }
        silenceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func authorize(_ completion: @escaping @MainActor (Bool) -> Void) {
        SFSpeechRecognizer.requestAuthorization(offMain { status in
            guard status == .authorized else { return DispatchQueue.main.async { completion(false) } }
            AVCaptureDevice.requestAccess(for: .audio, completionHandler: offMain { granted in
                DispatchQueue.main.async { completion(granted) }
            })
        })
    }
}

// Tüm durum ana iş parçacığında değişir; ağ görevinden gelen sonuçlar
// ana aktöre aktarılır.
extension AssistantService: @unchecked Sendable {}
