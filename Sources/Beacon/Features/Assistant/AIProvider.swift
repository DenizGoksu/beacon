import Foundation
import Security
import SwiftUI

/// Adadaki asistanın kullandığı yapay zeka sağlayıcısı. Kullanıcı birini seçer
/// ve o şirketten aldığı kendi API anahtarını ekler.
enum AIProvider: String, CaseIterable, Identifiable {
    case claude, openai, gemini, grok
    var id: String { rawValue }

    var title: String {
        switch self {
        case .claude: return "Claude"
        case .openai: return "ChatGPT"
        case .gemini: return "Gemini"
        case .grok: return "Grok"
        }
    }

    /// Faturayı kesen ve soruların gittiği şirket.
    var company: String {
        switch self {
        case .claude: return "Anthropic"
        case .openai: return "OpenAI"
        case .gemini: return "Google"
        case .grok: return "xAI"
        }
    }

    /// Türkçe ek uyumuyla: "Claude'a sor…", "ChatGPT'ye sor…".
    var askPrompt: String {
        switch self {
        case .claude: return L.t("Claude'a sor…", "Ask Claude…")
        case .openai: return L.t("ChatGPT'ye sor…", "Ask ChatGPT…")
        case .gemini: return L.t("Gemini'ye sor…", "Ask Gemini…")
        case .grok: return L.t("Grok'a sor…", "Ask Grok…")
        }
    }

    /// Anahtarın alınacağı sayfa.
    var keyPage: URL {
        switch self {
        case .claude: return URL(string: "https://console.anthropic.com/settings/keys")!
        case .openai: return URL(string: "https://platform.openai.com/api-keys")!
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")!
        case .grok: return URL(string: "https://console.x.ai")!
        }
    }

    var keyPlaceholder: String {
        switch self {
        case .claude: return "sk-ant-…"
        case .openai: return "sk-…"
        case .gemini: return "AIza…"
        case .grok: return "xai-…"
        }
    }

    var tint: Color {
        switch self {
        case .claude: return Color(red: 0.85, green: 0.47, blue: 0.34)
        case .openai: return Color(red: 0.30, green: 0.78, blue: 0.62)
        case .gemini: return Color(red: 0.42, green: 0.58, blue: 1.0)
        case .grok: return Color(red: 0.86, green: 0.86, blue: 0.90)
        }
    }

    /// Ayarlarda sunulan modeller (Ekim 2026). Listede olmayan bir model adı
    /// "Diğer" seçilerek elle yazılabilir.
    var presets: [AIModelPreset] {
        switch self {
        case .claude:
            return [AIModelPreset(id: "claude-opus-5-5", name: "Opus 5.5", note: nil),
                    AIModelPreset(id: "claude-sonnet-5-5", name: "Sonnet 5.5", note: L.t("daha hızlı", "faster")),
                    AIModelPreset(id: "claude-haiku-5-5", name: "Haiku 5.5", note: L.t("en hızlı, en ucuz", "fastest, cheapest"))]
        case .openai:
            return [AIModelPreset(id: "gpt-6-astra", name: "GPT-6 Astra", note: L.t("en güçlü", "most capable")),
                    AIModelPreset(id: "gpt-6.1-sol", name: "GPT-6.1 Sol", note: nil),
                    AIModelPreset(id: "gpt-6-luna", name: "GPT-6 Luna", note: L.t("hızlı, ucuz", "fast, cheap"))]
        case .gemini:
            return [AIModelPreset(id: "gemini-4-argon", name: "Gemini 4 Argon", note: L.t("en güçlü", "most capable")),
                    AIModelPreset(id: "gemini-3.8-flash", name: "Gemini 3.8 Flash", note: nil),
                    AIModelPreset(id: "gemini-3.5-flash-lite", name: "Gemini 3.5 Flash-Lite", note: L.t("en hızlı", "fastest"))]
        case .grok:
            return [AIModelPreset(id: "grok-4.7", name: "Grok 4.7", note: nil),
                    AIModelPreset(id: "grok-4.20-0309-non-reasoning", name: "Grok 4.20", note: L.t("hızlı", "fast"))]
        }
    }

    var defaultModel: String {
        switch self {
        case .claude: return "claude-opus-5-5"
        case .openai: return "gpt-6.1-sol"
        case .gemini: return "gemini-3.8-flash"
        case .grok: return "grok-4.7"
        }
    }

    /// Başlıkta gösterilecek kısa model adı.
    func shortName(for model: String) -> String {
        presets.first { $0.id == model }?.name ?? model
    }

    /// Elle yazılan model adları adrese de girdiği için (Gemini) dar tutulur.
    static func isValidModelID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 80 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "-._".contains($0)) }
    }
}

struct AIModelPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let note: String?

    var title: String { note.map { "\(name) (\($0))" } ?? name }
}

// MARK: - Anahtar Zinciri

/// Her sağlayıcının anahtarı ayrı bir Anahtar Zinciri kaydında, yalnızca bu
/// Mac'te ve oturum açıkken okunabilir şekilde tutulur; iCloud'a eşitlenmez.
///
/// macOS, anahtarın *içeriğini* her okuyuşta uygulamanın iznini denetler (ve
/// gerekirse parola sorar). Bu yüzden içerik yalnızca soru gönderilirken ve
/// Beacon açık kaldığı sürece bir kez okunur; "anahtar var mı" kontrolü içeriği
/// okumadan, yalnızca kaydın varlığına bakar.
enum AssistantKeychain {
    private static var cache: [AIProvider: String] = [:]

    private static func query(_ provider: AIProvider) -> [String: Any] {
        // Claude'un kayıt adı ilk sürümden kalmadır; eklenmiş anahtar korunur.
        let service: String
        switch provider {
        case .claude: service = "dev.denizgoksu.Beacon.anthropic-api-key"
        case .openai: service = "dev.denizgoksu.Beacon.openai-api-key"
        case .gemini: service = "dev.denizgoksu.Beacon.google-api-key"
        case .grok: service = "dev.denizgoksu.Beacon.xai-api-key"
        }
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: "default"]
    }

    /// İçeriği okumadan kaydın varlığına bakar; izin sorulmaz.
    static func exists(_ provider: AIProvider) -> Bool {
        if cache[provider] != nil { return true }
        var search = query(provider)
        search[kSecReturnAttributes as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        return SecItemCopyMatching(search as CFDictionary, nil) == errSecSuccess
    }

    static func read(_ provider: AIProvider) -> String? {
        if let cached = cache[provider] { return cached }
        var item: CFTypeRef?
        var search = query(provider)
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        guard SecItemCopyMatching(search as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, let key = String(data: data, encoding: .utf8), !key.isEmpty else { return nil }
        cache[provider] = key
        return key
    }

    static func save(_ key: String, for provider: AIProvider) {
        delete(provider)
        var item = query(provider)
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        if SecItemAdd(item as CFDictionary, nil) == errSecSuccess { cache[provider] = key }
    }

    static func delete(_ provider: AIProvider) {
        cache[provider] = nil
        SecItemDelete(query(provider) as CFDictionary)
    }
}
