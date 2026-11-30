import Foundation

/// Sohbetteki bir mesaj. Asistan yanıtları, sağlayıcının geri istediği ham
/// biçimde de saklanır (Claude'un içerik blokları, Gemini'nin parçaları); böylece
/// geçmiş hiç değiştirilmeden geri gönderilir.
struct AssistantMessage {
    enum Role { case user, assistant }
    let role: Role
    let text: String
    var raw: [[String: Any]]? = nil
}

struct AssistantError: Error {
    let message: String
}

/// Seçilen sağlayıcıya akışlı istek. Swift için resmî SDK'lar olmadığından
/// her biri doğrudan HTTPS ile çağrılır; adresler sabittir.
struct AssistantRequest {
    let provider: AIProvider
    let key: String
    let model: String
    let history: [AssistantMessage]

    static let systemPrompt: String = """
    Sen Beacon'sın: kullanıcının MacBook'unda, ekranın üstündeki çentikte (Dynamic Island) \
    çalışan bir yardımcı. Yanıtların küçük bir alanda gösterilir ve bazen sesli okunur. \
    Kısa ve doğrudan yaz: çoğu zaman 1-4 cümle. Başlık, tablo ya da uzun liste kullanma; \
    gerekirse **kalın** ve `kod` kullanabilirsin. Kullanıcı hangi dilde yazdıysa o dilde yanıt ver.
    """

    private var system: String {
        Self.systemPrompt + " " + "Şu anki tarih ve saat: \(Date().formatted(date: .complete, time: .shortened))."
    }

    /// Yanıt metni geldikçe `onText` çağrılır; bitince geçmişe eklenecek ham içerik döner.
    func stream(onText: @escaping (String) async -> Void) async throws -> [[String: Any]]? {
        var optional = optionalParameters
        // Bir sağlayıcı isteğe bağlı bir alanı (ör. "reasoning") bu modelde
        // tanımazsa o alan çıkarılıp bir kez daha denenir.
        while true {
            let request = try makeRequest(optional: optional)
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AssistantError(message: L.t("Bağlantı kurulamadı.", "Couldn't connect."))
            }
            if http.statusCode == 200 {
                switch provider {
                case .claude: return try await AnthropicStream.consume(bytes.lines, onText: onText)
                case .openai, .grok: try await ResponsesStream.consume(bytes.lines, provider: provider, onText: onText); return nil
                case .gemini: return try await GeminiStream.consume(bytes.lines, onText: onText)
                }
            }
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                if data.count > 64_000 { break }
            }
            let detail = Self.errorDetail(data)
            if http.statusCode == 400, let rejected = optional.keys.first(where: { detail.message.contains($0) }) {
                optional[rejected] = nil
                continue
            }
            throw Self.error(status: http.statusCode, detail: detail, provider: provider, model: model)
        }
    }

    // MARK: - İstek

    private var optionalParameters: [String: Any] {
        switch provider {
        case .claude:
            // Sohbet için düşük çaba: hızlı ve ucuz yanıt.
            return ["output_config": ["effort": "low"]]
        case .openai:
            // Yanıtı OpenAI'de saklama; düşük akıl yürütme çabası.
            return ["store": false, "reasoning": ["effort": "low"]]
        case .grok:
            return ["store": false]
        case .gemini:
            return [:]
        }
    }

    private func makeRequest(optional: [String: Any]) throws -> URLRequest {
        var body: [String: Any] = optional
        var request: URLRequest
        switch provider {
        case .claude:
            request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
            request.setValue(key, forHTTPHeaderField: "x-api-key")
            request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
            body["model"] = model
            body["max_tokens"] = 16000
            body["stream"] = true
            body["system"] = system
            body["messages"] = history.map { message -> [String: Any] in
                switch message.role {
                case .user: return ["role": "user", "content": message.text]
                case .assistant: return ["role": "assistant", "content": message.raw ?? [["type": "text", "text": message.text]]]
                }
            }
            if model == "claude-opus-5-5" || model == "claude-sonnet-5-5" {
                // Güvenlik sınıflandırıcısı bir isteği yanlışlıkla reddederse
                // sunucu aynı isteği uygun bir modelle yeniden dener.
                body["fallbacks"] = "default"
                request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
            }

        case .openai, .grok:
            let host = provider == .openai ? "https://api.openai.com/v1/responses" : "https://api.x.ai/v1/responses"
            request = URLRequest(url: URL(string: host)!)
            request.setValue("Bearer \(key)", forHTTPHeaderField: "authorization")
            body["model"] = model
            body["stream"] = true
            body["instructions"] = system
            body["max_output_tokens"] = 8000
            body["input"] = history.map { message -> [String: Any] in
                ["role": message.role == .user ? "user" : "assistant", "content": message.text]
            }

        case .gemini:
            guard AIProvider.isValidModelID(model) else {
                throw AssistantError(message: L.t("Model adı geçersiz.", "Invalid model name."))
            }
            let url = "https://generativelanguage.googleapis.com/v1beta/models/\(model):streamGenerateContent?alt=sse"
            request = URLRequest(url: URL(string: url)!)
            request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            body["systemInstruction"] = ["parts": [["text": system]]]
            body["generationConfig"] = ["maxOutputTokens": 8000]
            body["contents"] = history.map { message -> [String: Any] in
                switch message.role {
                case .user: return ["role": "user", "parts": [["text": message.text]]]
                case .assistant: return ["role": "model", "parts": message.raw ?? [["text": message.text]]]
                }
            }
        }
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    // MARK: - Hatalar

    struct ErrorDetail {
        var type = ""
        var message = ""
    }

    /// Sağlayıcıların hata gövdeleri farklıdır: {"error": {"type"/"status", "message"}}
    /// ya da {"error": "…"}.
    static func errorDetail(_ data: Data) -> ErrorDetail {
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        var detail = ErrorDetail()
        if let error = json?["error"] as? [String: Any] {
            detail.type = (error["type"] as? String) ?? (error["status"] as? String) ?? (error["code"] as? String) ?? ""
            detail.message = error["message"] as? String ?? ""
        } else if let error = json?["error"] as? String {
            detail.message = error
        } else if let message = json?["message"] as? String {
            detail.message = message
        }
        return detail
    }

    static func error(status: Int, detail: ErrorDetail, provider: AIProvider, model: String) -> AssistantError {
        let lowered = (detail.type + " " + detail.message).lowercased()
        if status == 401 || lowered.contains("api key") || lowered.contains("api_key") || lowered.contains("incorrect api") {
            return AssistantError(message: L.t("\(provider.company) API anahtarı geçersiz. Ayarlardan kontrol et.",
                                               "Invalid \(provider.company) API key. Check Settings."))
        }
        switch status {
        case 402:
            return AssistantError(message: L.t("\(provider.company) hesabında kredi kalmamış görünüyor.", "Your \(provider.company) account seems to be out of credit."))
        case 403:
            return AssistantError(message: L.t("Bu anahtarın bu modele izni yok.", "This key can't use this model."))
        case 404:
            return AssistantError(message: L.t("Model bulunamadı: \(TextSanitizer.clean(model, limit: 80))", "Model not found: \(TextSanitizer.clean(model, limit: 80))"))
        case 429:
            if lowered.contains("quota") || lowered.contains("billing") || lowered.contains("credit") {
                return AssistantError(message: L.t("\(provider.company) kotan ya da kredin dolmuş.", "Your \(provider.company) quota or credit is used up."))
            }
            return AssistantError(message: L.t("Çok sık soruldu; biraz bekleyip tekrar dene.", "Too many requests; try again shortly."))
        case 500..<600:
            return AssistantError(message: L.t("\(provider.title) şu an çok yoğun; birazdan tekrar dene.", "\(provider.title) is busy; try again shortly."))
        default:
            return describe(detail.message)
        }
    }

    static func describe(_ message: String?) -> AssistantError {
        let detail = TextSanitizer.clean(message ?? "", limit: 140)
        return AssistantError(message: detail.isEmpty ? L.t("Bir hata oluştu.", "Something went wrong.") : detail)
    }

    static func declined(_ provider: AIProvider) -> AssistantError {
        AssistantError(message: L.t("\(provider.title) bu soruyu yanıtlamadı.", "\(provider.title) declined to answer this."))
    }
}

/// SSE'de her olay "data: {...}" satırıyla gelir.
private func events<Lines: AsyncSequence>(_ lines: Lines) -> AsyncThrowingStream<[String: Any], any Error> where Lines.Element == String {
    AsyncThrowingStream { continuation in
        let task = Task {
            do {
                for try await line in lines {
                    try Task.checkCancellation()
                    guard line.hasPrefix("data:") else { continue }
                    let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    guard payload != "[DONE]", let data = payload.data(using: .utf8),
                          let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                    nonisolated(unsafe) let fresh = event
                    continuation.yield(fresh)
                }
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in task.cancel() }
    }
}

// MARK: - Claude (Messages API)

enum AnthropicStream {
    /// Metin parçaları `onText`'e gider; içerik blokları (düşünme blokları ve
    /// imzaları dahil) geçmişe geri gönderilmek üzere toplanır.
    static func consume<Lines: AsyncSequence>(_ lines: Lines, onText: (String) async -> Void) async throws -> [[String: Any]]
        where Lines.Element == String {
        var blocks: [Int: [String: Any]] = [:]
        var stopReason: String?
        for try await event in events(lines) {
            switch event["type"] as? String {
            case "content_block_start":
                if let index = event["index"] as? Int, let block = event["content_block"] as? [String: Any] {
                    blocks[index] = block
                }
            case "content_block_delta":
                guard let index = event["index"] as? Int, let delta = event["delta"] as? [String: Any],
                      var block = blocks[index] else { continue }
                switch delta["type"] as? String {
                case "text_delta":
                    let text = delta["text"] as? String ?? ""
                    block["text"] = (block["text"] as? String ?? "") + text
                    await onText(text)
                case "thinking_delta":
                    block["thinking"] = (block["thinking"] as? String ?? "") + (delta["thinking"] as? String ?? "")
                case "signature_delta":
                    block["signature"] = delta["signature"]
                default:
                    break
                }
                blocks[index] = block
            case "message_delta":
                if let delta = event["delta"] as? [String: Any], let reason = delta["stop_reason"] as? String {
                    stopReason = reason
                }
            case "error":
                let error = event["error"] as? [String: Any]
                switch error?["type"] as? String {
                case "overloaded_error": throw AssistantError(message: L.t("Claude şu an çok yoğun; birazdan tekrar dene.", "Claude is busy; try again shortly."))
                case "rate_limit_error": throw AssistantError(message: L.t("Çok sık soruldu; biraz bekleyip tekrar dene.", "Too many requests; try again shortly."))
                default: throw AssistantRequest.describe(error?["message"] as? String)
                }
            default:
                break
            }
        }
        if stopReason == "refusal" { throw AssistantRequest.declined(.claude) }
        return echoable(blocks.sorted { $0.key < $1.key }.map(\.value))
    }

    /// Sunucu başka modele geçtiyse (fallback), geçişten önceki düşünme blokları
    /// geri gönderilmez; metin blokları ve sonrası olduğu gibi kalır.
    private static func echoable(_ blocks: [[String: Any]]) -> [[String: Any]] {
        guard let boundary = blocks.lastIndex(where: { $0["type"] as? String == "fallback" }) else { return blocks }
        return blocks.enumerated().compactMap { index, block in
            let type = block["type"] as? String
            if index < boundary, type == "thinking" || type == "redacted_thinking" { return nil }
            return block
        }
    }
}

// MARK: - ChatGPT ve Grok (Responses API)

enum ResponsesStream {
    static func consume<Lines: AsyncSequence>(_ lines: Lines, provider: AIProvider, onText: (String) async -> Void) async throws
        where Lines.Element == String {
        var produced = false
        for try await event in events(lines) {
            switch event["type"] as? String {
            case "response.output_text.delta", "response.refusal.delta":
                if let delta = event["delta"] as? String, !delta.isEmpty {
                    produced = true
                    await onText(delta)
                }
            case "response.failed":
                let response = event["response"] as? [String: Any]
                let error = response?["error"] as? [String: Any]
                throw AssistantRequest.describe(error?["message"] as? String)
            case "response.incomplete":
                let response = event["response"] as? [String: Any]
                let reason = (response?["incomplete_details"] as? [String: Any])?["reason"] as? String
                if reason == "content_filter" && !produced { throw AssistantRequest.declined(provider) }
                return // ör. uzunluk sınırı: gelen kısım kalır
            case "error":
                let message = (event["message"] as? String) ?? ((event["error"] as? [String: Any])?["message"] as? String)
                throw AssistantRequest.describe(message)
            default:
                break
            }
        }
    }
}

// MARK: - Gemini (generateContent)

enum GeminiStream {
    /// Her olay bir `GenerateContentResponse`'tur. Düşünce parçaları (thought)
    /// gösterilmez ama imzalarıyla birlikte geçmişe geri gönderilir.
    static func consume<Lines: AsyncSequence>(_ lines: Lines, onText: (String) async -> Void) async throws -> [[String: Any]]
        where Lines.Element == String {
        var parts: [[String: Any]] = []
        var produced = false
        for try await event in events(lines) {
            if let error = event["error"] as? [String: Any] {
                throw AssistantRequest.describe(error["message"] as? String)
            }
            if let feedback = event["promptFeedback"] as? [String: Any], feedback["blockReason"] != nil {
                throw AssistantRequest.declined(.gemini)
            }
            guard let candidate = (event["candidates"] as? [[String: Any]])?.first else { continue }
            for part in (candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]] ?? [] {
                parts.append(part)
                if part["thought"] as? Bool == true { continue }
                if let text = part["text"] as? String, !text.isEmpty {
                    produced = true
                    await onText(text)
                }
            }
            let blocked: Set<String> = ["SAFETY", "PROHIBITED_CONTENT", "BLOCKLIST", "SPII", "RECITATION"]
            if let reason = candidate["finishReason"] as? String, blocked.contains(reason), !produced {
                throw AssistantRequest.declined(.gemini)
            }
        }
        return parts
    }
}
