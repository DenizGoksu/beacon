import AppKit

/// Sistem Ayarları'nın Gizlilik ve Güvenlik bölümlerini açar.
enum SystemSettings {
    /// Yalnızca bilinen bölümler açılır; dışarıdan gelen metinle adres kurulmaz.
    enum Pane: String {
        case accessibility = "Privacy_Accessibility"
        case automation = "Privacy_Automation"
        case calendars = "Privacy_Calendars"
        case camera = "Privacy_Camera"
        case microphone = "Privacy_Microphone"
        case speechRecognition = "Privacy_SpeechRecognition"
        case pasteboard = "Privacy_Pasteboard"
        case bluetooth = "Privacy_Bluetooth"
    }

    static func open(_ pane: Pane) {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane.rawValue)") else { return }
        NSWorkspace.shared.open(url)
    }
}
