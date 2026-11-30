import SwiftUI

/// Ay görünümü ve seçili günün etkinlikleri.
struct CalendarTabView: View {
    @ObservedObject var calendar: CalendarService

    var body: some View {
        switch calendar.access {
        case .granted:
            HStack(alignment: .top, spacing: 16) {
                MonthGrid(calendar: calendar).frame(width: 190)
                Rectangle().fill(Design.cardStroke).frame(width: 1).padding(.vertical, 2)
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
            Group {
                if Calendar.current.isDateInToday(calendar.selectedDate) {
                    Text(L.t("Bugün", "Today"))
                } else {
                    Text(calendar.selectedDate, format: .dateTime.weekday(.wide).day().month(.wide))
                }
            }
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Design.primaryText)
            .frame(height: 22)
            if calendar.dayEvents.isEmpty {
                Text(L.t("Bu gün için etkinlik yok.", "No events on this day."))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Design.tertiaryText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 6) {
                        TimelineView(.everyMinute) { context in
                            VStack(spacing: 6) {
                                ForEach(calendar.dayEvents) { event in EventRow(event: event, now: context.date) }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct EventRow: View {
    let event: CalendarEvent
    let now: Date

    private var isNow: Bool { !event.isAllDay && event.start <= now && now < event.end }

    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(event.color).frame(width: 3, height: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Design.primaryText)
                    .lineLimit(1)
                Text(detail)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isNow ? Design.join : Design.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let link = event.meetingLink, event.end > now { JoinButton(url: link) }
        }
        .padding(.leading, 8)
        .padding(.trailing, 8)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(isNow ? Design.join.opacity(0.1) : Design.card))
    }

    /// "Şu an · 12:58 – 13:38", "40 dk sonra · 13:48 – 14:18" ya da yalnızca saat.
    private var detail: String {
        if event.isAllDay { return L.t("Tüm gün", "All day") }
        let range = "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))"
        if isNow { return L.t("Şu an · ", "Now · ") + range }
        let minutes = Int(event.start.timeIntervalSince(now) / 60)
        if minutes > 0 && minutes < 60 { return L.t("\(minutes) dk sonra · ", "In \(minutes) min · ") + range }
        return range
    }
}

private struct MonthGrid: View {
    @ObservedObject var calendar: CalendarService
    private let cal = Calendar.current

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(calendar.displayedMonth, format: .dateTime.month(.wide).year())
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Design.primaryText)
                Spacer()
                Button { calendar.showMonth(offset: -1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(IslandButtonStyle(diameter: 22))
                Button { calendar.showMonth(offset: 1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(IslandButtonStyle(diameter: 22))
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(weekdaySymbols.indices, id: \.self) { index in
                    Text(weekdaySymbols[index])
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Design.tertiaryText)
                        .frame(height: 14)
                }
                ForEach(cells.indices, id: \.self) { index in
                    if let day = cells[index] { dayCell(day) } else { Color.clear.frame(height: 17) }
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
        let weekend = cal.isDateInWeekend(date)
        return Button { calendar.select(date) } label: {
            ZStack {
                if today {
                    Circle().fill(Design.warning).frame(width: 17, height: 17)
                } else if selected {
                    Circle().stroke(Color.white.opacity(0.6), lineWidth: 1).frame(width: 17, height: 17)
                }
                Text("\(day)")
                    .font(.system(size: 10.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(today ? Color.white : (weekend ? Design.tertiaryText : Design.primaryText))
            }
            .frame(maxWidth: .infinity)
            .frame(height: 17)
            .overlay(alignment: .bottom) {
                if calendar.eventDays.contains(day) && !today {
                    Circle().fill(Design.secondaryText).frame(width: 2.5, height: 2.5).offset(y: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
