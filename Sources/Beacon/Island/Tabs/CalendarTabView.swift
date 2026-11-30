import SwiftUI

/// Ay görünümü ve seçili günün etkinlikleri.
struct CalendarTabView: View {
    @ObservedObject var calendar: CalendarService

    var body: some View {
        switch calendar.access {
        case .granted:
            HStack(alignment: .top, spacing: 18) {
                MonthGrid(calendar: calendar).frame(width: 220)
                dayList
            }
            .onAppear { calendar.refresh() }
        case .notDetermined:
            TabPlaceholder(symbol: "calendar", title: L.t("Takvim", "Calendar"),
                           detail: L.t("Etkinliklerini görmek için takvime erişim ver. Takvim yalnızca okunur.",
                                       "Allow calendar access to see your events. It's read-only.")) {
                Button(L.t("İzin ver", "Allow")) { calendar.requestAccess() }
            }
        case .denied:
            TabPlaceholder(symbol: "calendar.badge.exclamationmark", title: L.t("Takvim izni kapalı.", "Calendar access is off."),
                           detail: L.t("Sistem Ayarları'ndan Beacon'a izin verebilirsin.", "You can allow Beacon in System Settings.")) {
                Button(L.t("Sistem Ayarları'nı aç", "Open System Settings")) { SystemSettings.open(.calendars) }
            }
        }
    }

    private var dayList: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(calendar.selectedDate, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Design.secondaryText)
            if calendar.dayEvents.isEmpty {
                Text(L.t("Bu gün için etkinlik yok.", "No events on this day."))
                    .font(.system(size: 12))
                    .foregroundStyle(Design.tertiaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        ForEach(calendar.dayEvents) { event in EventRow(event: event) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct EventRow: View {
    let event: CalendarEvent

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(event.color).frame(width: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Design.primaryText)
                    .lineLimit(1)
                Group {
                    if event.isAllDay {
                        Text(L.t("Tüm gün", "All day"))
                    } else {
                        Text(event.start, format: .dateTime.hour().minute()) + Text(" – ") + Text(event.end, format: .dateTime.hour().minute())
                    }
                }
                .font(.system(size: 11))
                .foregroundStyle(Design.secondaryText)
            }
            Spacer(minLength: 4)
            if let link = event.meetingLink, event.end > Date() { JoinButton(url: link) }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Design.card))
    }
}

private struct MonthGrid: View {
    @ObservedObject var calendar: CalendarService
    private let cal = Calendar.current

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(calendar.displayedMonth, format: .dateTime.month(.wide).year())
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Design.primaryText)
                Spacer()
                Button { calendar.showMonth(offset: -1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(IslandButtonStyle(diameter: 22))
                Button { calendar.showMonth(offset: 1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(IslandButtonStyle(diameter: 22))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(weekdaySymbols.indices, id: \.self) { index in
                    Text(weekdaySymbols[index])
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(Design.tertiaryText)
                }
                ForEach(cells.indices, id: \.self) { index in
                    if let day = cells[index] { dayCell(day) } else { Color.clear.frame(height: 20) }
                }
            }
        }
    }

    private var weekdaySymbols: [String] {
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let first = cal.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    private var cells: [Int?] {
        let month = calendar.displayedMonth
        guard let range = cal.range(of: .day, in: .month, for: month) else { return [] }
        let weekday = cal.component(.weekday, from: month)
        let leading = (weekday - cal.firstWeekday + 7) % 7
        return Array(repeating: nil, count: leading) + range.map { Optional($0) }
    }

    private func dayCell(_ day: Int) -> some View {
        let date = cal.date(byAdding: .day, value: day - 1, to: calendar.displayedMonth) ?? calendar.displayedMonth
        let selected = cal.isDate(date, inSameDayAs: calendar.selectedDate)
        let today = cal.isDateInToday(date)
        return Button { calendar.select(date) } label: {
            VStack(spacing: 1) {
                Text("\(day)")
                    .font(.system(size: 11, weight: today ? .bold : .medium).monospacedDigit())
                    .foregroundStyle(selected ? Color.black : (today ? Design.download : Design.primaryText))
                Circle()
                    .fill(selected ? Color.black.opacity(0.6) : Design.secondaryText)
                    .frame(width: 3, height: 3)
                    .opacity(calendar.eventDays.contains(day) ? 1 : 0)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 20)
            .background(Circle().fill(selected ? Color.white : .clear).frame(width: 22, height: 22))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
