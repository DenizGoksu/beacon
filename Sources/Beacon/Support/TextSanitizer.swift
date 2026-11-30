import Foundation

/// Dışarıdan gelen metni (URL parametresi, uygulama adı, sunucu hatası) ekranda
/// göstermeden önce temizler: kontrol karakterleri, yön değiştiren görünmez
/// karakterler (ör. U+202E ile ad sahteciliği) ve sıfır genişlikli karakterler
/// atılır, boşluklar tekleşir ve uzunluk sınırlanır.
nonisolated enum TextSanitizer {
    static func clean(_ text: String, limit: Int? = nil) -> String {
        let filtered = String(String.UnicodeScalarView(text.unicodeScalars.filter { scalar in
            switch scalar.value {
            case 0x00...0x1F, 0x7F...0x9F: return false       // kontrol karakterleri (satır sonları dahil)
            case 0x200B...0x200F, 0x202A...0x202E: return false // sıfır genişlik, yön işaretleri
            case 0x2060...0x2069, 0xFEFF: return false          // görünmez ayırıcılar, yön yalıtımları
            default: return true
            }
        }))
        let collapsed = filtered.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard let limit, collapsed.count > limit else { return collapsed }
        return String(collapsed.prefix(max(0, limit - 1))) + "…"
    }
}
