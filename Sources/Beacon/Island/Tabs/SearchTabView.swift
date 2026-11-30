import SwiftUI

/// Spotlight benzeri arama: yazdıkça uygulamalar, hesap sonucu, Beacon komutları ve
/// web araması listelenir. ↑↓ ile seçilir, ↩ ile açılır, esc ile kapanır.
struct SearchTabView: View {
    @ObservedObject var model: IslandViewModel
    @ObservedObject var search: SearchService
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            field
            if search.results.isEmpty {
                hints
            } else {
                VStack(spacing: 2) {
                    ForEach(Array(search.results.enumerated()), id: \.element.id) { index, result in
                        ResultRow(result: result, selected: index == search.selection, search: search) {
                            model.run(result)
                        }
                        .onHover { if $0 { search.selection = index } }
                    }
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 2)
        .padding(.bottom, 10)
        .animation(Design.content, value: search.results)
        .onAppear {
            search.prepare()
            focusIfRequested()
        }
        .onChange(of: model.searchFocusRequested) { _, requested in
            if requested { focusIfRequested() }
        }
        .onChange(of: focused) { _, editing in model.setEditing(editing) }
        .onDisappear { model.setEditing(false) }
    }

    private func focusIfRequested() {
        guard model.consumeSearchFocus() else { return }
        // Alan pencereye yerleştikten sonra odaklanır.
        DispatchQueue.main.async { focused = true }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(focused ? Design.primaryText : Design.tertiaryText)
            if PreviewRenderer.isRendering {
                // Önizleme çizicisi metin alanını çizemez.
                Text(search.query).font(.system(size: 14, weight: .medium)).foregroundStyle(Design.primaryText)
                Spacer()
            } else {
                TextField("", text: $search.query, prompt: Text(L.t("Uygulama, hesap ya da komut ara", "Search apps, math or commands"))
                    .foregroundStyle(Design.tertiaryText))
                    .textFieldStyle(.plain)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Design.primaryText)
                    .focused($focused)
                    .onSubmit { if let result = search.selectedResult { model.run(result) } }
                    .onKeyPress(.downArrow) { search.moveSelection(1); return .handled }
                    .onKeyPress(.upArrow) { search.moveSelection(-1); return .handled }
                    .onExitCommand {
                        search.reset()
                        focused = false
                    }
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(focused ? 0.1 : 0.06)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.white.opacity(focused ? 0.16 : 0.05), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }

    private var hints: some View {
        VStack(alignment: .leading, spacing: 7) {
            hint("app", L.t("Uygulama adı: “hes”, “safari”, “vsc”", "App name: “calc”, “safari”, “vsc”"))
            hint("equal.circle", L.t("Hesap: “128*3,5” ya da “%18 * 2400”", "Math: “128*3.5” or “2400*18%”"))
            hint("command", L.t("Beacon komutları: “takvim”, “zamanlayıcı”, “ayarlar”", "Beacon commands: “calendar”, “timer”, “settings”"))
        }
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(Design.tertiaryText)
        .padding(.top, 6)
        .padding(.leading, 4)
    }

    private func hint(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).frame(width: 16)
            Text(text).lineLimit(1)
        }
    }
}

private struct ResultRow: View {
    let result: SearchResult
    let selected: Bool
    let search: SearchService
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                icon.frame(width: 20, height: 20)
                Text(result.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Design.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 8)
                Text(result.subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(selected ? Design.secondaryText : Design.tertiaryText)
                    .lineLimit(1)
                    .fixedSize()
            }
            .padding(.horizontal, 10)
            .frame(height: 25)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(selected ? 0.12 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var isCalculation: Bool {
        if case .calculation = result.kind { return true }
        return false
    }

    @ViewBuilder
    private var icon: some View {
        if case .app(let url) = result.kind, let image = search.icon(for: url) {
            Image(nsImage: image).resizable().interpolation(.high)
        } else {
            Image(systemName: result.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isCalculation ? Design.sun : Design.secondaryText)
        }
    }
}
