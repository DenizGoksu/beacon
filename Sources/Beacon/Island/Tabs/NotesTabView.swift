import SwiftUI

/// Hızlı not.
struct NotesTabView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var notes: NotesStore
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $notes.text)
                .font(.system(size: 13))
                .foregroundStyle(Design.primaryText)
                .scrollContentBackground(.hidden)
                .focused($focused)
            if notes.text.isEmpty {
                Text(L.t("Aklına geleni yaz… Beacon kapansa da not kalır.", "Jot something down… it stays even if Beacon quits."))
                    .font(.system(size: 13))
                    .foregroundStyle(Design.tertiaryText)
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Design.card))
        .overlay(alignment: .bottomTrailing) {
            if focused {
                Text(L.t("Bitirmek için esc ya da dışarı tıkla", "Press esc or click outside when done"))
                    .font(.system(size: 10))
                    .foregroundStyle(Design.tertiaryText)
                    .padding(8)
            }
        }
        .onChange(of: focused) { _, editing in model.setEditing(editing) }
        .onExitCommand { focused = false }
        .onDisappear {
            notes.save()
            model.setEditing(false)
        }
    }
}
