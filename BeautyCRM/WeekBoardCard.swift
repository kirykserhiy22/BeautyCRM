//
//  WeekBoardCard.swift
//  BeautyCRM
//
//  Тижневий блок на Головній: 7 свічок-капсул, сегменти записів з ініціалами клієнтки,
//  жовта крапка «не нагадали», заштрихований вихідний, лінія «зараз».
//  Тап по сегменту — картка запису під блоком; по числу дня — список записів дня;
//  по порожньому місцю — «+ 13:00», ще тап — форма нового запису на цей час.
//

import SwiftUI


struct WeekBoardCard: View {

    let appointments: [Appointment]
    let dayOffKeys: Set<String>
    let workingHours: DayTimeScale

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager

    private enum Selection: Equatable {
        case appointment(UUID)
        case day(Date)
        case slot(Date, minutes: Int)
    }

    @State private var weekOffset = 0
    @State private var selection: Selection?
    @State private var newAppointment: NewAppointment?
    // Поки тягнуть «+»: зсув пальця в хвилинах
    // Поки тягнуть ручку «+»: зсуви в хвилинах
    @State private var dragTop = 0
    @State private var dragBottom = 0
    @State private var dragMove = 0
    // Розгорнутий запис у списку дня
    @State private var expandedInDay: UUID?

    private let candleHeight: CGFloat = 380
    private let hoursWidth: CGFloat = 24

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private var calendar: Calendar {
        AnalyticsEngine.calendar()
    }

    private var reference: Date {
        calendar.date(byAdding: .weekOfYear, value: weekOffset, to: Date()) ?? Date()
    }


    var body: some View {

        let days = WeekBoard.days(appointments: appointments, dayOffKeys: dayOffKeys, reference: reference)
        let hours = WeekBoard.hourRange(days: days, workingHours: workingHours)

        VStack(alignment: .leading, spacing: 12) {

            VStack(alignment: .leading, spacing: 10) {
                header(days)
                dayNumbers(days)
                HStack(alignment: .top, spacing: 3) {
                    hourLabels(hours)
                    ForEach(days) { day in
                        candle(day, hours: hours)
                    }
                }
                legend
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 18).fill(colors.card))
            .gesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
                    withAnimation(.easeOut(duration: 0.2)) {
                        weekOffset += value.translation.width < 0 ? 1 : -1
                        selection = nil
                    }
                }
            )
            .accessibilityIdentifier("home.week")

            details(days)
        }
        .sheet(item: $newAppointment) { item in
            AppointmentFormView(initialDate: item.date, initialDuration: item.minutes)
        }
    }


    // MARK: - HEADER

    private func header(_ days: [WeekDay]) -> some View {
        HStack {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { weekOffset -= 1; selection = nil }
            } label: {
                Image(systemName: "chevron.left").frame(width: 36, height: 32)
            }
            .accessibilityLabel(localization.localizedString(for: "home.week.previous"))
            Spacer()
            Text(weekTitle(days))
                .font(.headline)
                .foregroundColor(colors.textPrimary)
            Spacer()
            Button {
                withAnimation(.easeOut(duration: 0.2)) { weekOffset += 1; selection = nil }
            } label: {
                Image(systemName: "chevron.right").frame(width: 36, height: 32)
            }
            .accessibilityLabel(localization.localizedString(for: "home.week.next"))
        }
        .tint(colors.accent)
    }

    private func weekTitle(_ days: [WeekDay]) -> String {
        guard let first = days.first?.day, let last = days.last?.day else { return "" }
        let month = AppFormatting.template("LLLL", first, locale: localization.locale)
        let title = month.prefix(1).uppercased() + month.dropFirst()
        return "\(title) · \(calendar.component(.day, from: first))–\(calendar.component(.day, from: last))"
    }

    private func dayNumbers(_ days: [WeekDay]) -> some View {
        HStack(spacing: 5) {
            Color.clear.frame(width: hoursWidth, height: 1)
            ForEach(days) { day in
                let isToday = calendar.isDateInToday(day.day)
                let isSelected = selection == .day(day.day)
                Button {
                    withAnimation(.easeOut(duration: 0.15)) {
                        selection = isSelected ? nil : .day(day.day)
                        expandedInDay = nil
                    }
                } label: {
                    VStack(spacing: 1) {
                        Text("\(calendar.component(.day, from: day.day))")
                            .font(.headline)
                            .foregroundColor(isToday ? colors.accent : colors.textPrimary)
                        Text(AppFormatting.template("EEE", day.day, locale: localization.locale))
                            .font(.caption2)
                            .foregroundColor(colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: 10).fill(isSelected ? colors.accent.opacity(0.18) : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func hourLabels(_ hours: ClosedRange<Int>) -> some View {
        ZStack(alignment: .topTrailing) {
            ForEach(Array(stride(from: hours.lowerBound, through: hours.upperBound, by: 2)), id: \.self) { hour in
                Text("\(hour)")
                    .font(.caption2)
                    .foregroundColor(colors.textMuted)
                    .offset(y: y(minute: hour * 60, hours: hours) - 6)
            }
        }
        .frame(width: hoursWidth, height: candleHeight, alignment: .topTrailing)
    }


    // MARK: - DAY COLUMN

    private func y(minute: Int, hours: ClosedRange<Int>) -> CGFloat {
        let total = CGFloat((hours.upperBound - hours.lowerBound) * 60)
        return CGFloat(minute - hours.lowerBound * 60) / total * candleHeight
    }

    private var minutesPerPoint: Double {
        Double(12 * 60) / Double(candleHeight)
    }

    // Колонка дня: прямокутні блоки з іменем і часом, вільні проміжки пунктиром
    private func candle(_ day: WeekDay, hours: ClosedRange<Int>) -> some View {

        let isToday = calendar.isDateInToday(day.day)
        let isSelectedDay = selection == .day(day.day)

        return GeometryReader { geometry in
            ZStack(alignment: .top) {

                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(colors.cardSecondary.opacity(0.6))
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        let total = (hours.upperBound - hours.lowerBound) * 60
                        let minute = hours.lowerBound * 60 + Int(location.y / candleHeight * CGFloat(total))
                        withAnimation(.easeOut(duration: 0.15)) {
                            resetDrag()
                            if let slot = WeekBoard.freeSlot(atMinute: minute, day: day, hours: hours) {
                                selection = .slot(slot.start, minutes: slot.minutes)
                            } else {
                                selection = .day(day.day)
                            }
                        }
                    }

                if day.isDayOff {
                    DayOffHatch(color: colors.textMuted.opacity(0.35))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .allowsHitTesting(false)
                }

                ForEach(day.segments) { segment in
                    segmentView(segment, hours: hours, width: geometry.size.width)
                }

                if case let .slot(date, minutes) = selection, calendar.isDate(date, inSameDayAs: day.day) {
                    slotView(date: date, minutes: minutes, day: day, hours: hours, width: geometry.size.width)
                }

                if isToday {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let parts = calendar.dateComponents([.hour, .minute], from: context.date)
                        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                        if minute >= hours.lowerBound * 60 && minute <= hours.upperBound * 60 {
                            Rectangle()
                                .fill(colors.accent)
                                .frame(height: 2)
                                .offset(y: y(minute: minute, hours: hours) - 1)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(height: candleHeight)
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isToday || isSelectedDay ? colors.accent : Color.clear, lineWidth: 1.5)
        )
        .frame(maxWidth: .infinity)
    }

    private func segmentView(_ segment: WeekSegment, hours: ClosedRange<Int>, width: CGFloat) -> some View {
        let top = y(minute: segment.startMinute, hours: hours)
        let height = max(y(minute: segment.endMinute, hours: hours) - top - 2, 14)
        let isSelected = selection == .appointment(segment.id)
        let time = String(format: "%d:%02d", segment.startMinute / 60, segment.startMinute % 60)

        return VStack(alignment: .leading, spacing: 0) {
            Text(segment.firstName)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if height >= 28 {
                Text(time)
                    .font(.system(size: 9))
                    .opacity(0.85)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 3)
        .padding(.top, 2)
        .frame(width: max(width - 2, 0), height: height, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(segmentGradient(completed: segment.isCompleted))
        )
        .overlay(alignment: .topTrailing) {
            if segment.notReminded {
                Circle().fill(colors.warning).frame(width: 6, height: 6).padding(2)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(isSelected ? colors.textPrimary : Color.clear, lineWidth: 2)
        )
        .offset(y: top + 1)
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.15)) {
                selection = isSelected ? nil : .appointment(segment.id)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(segment.firstName), \(time)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("week.segment")
    }

    private func resetDrag() {
        dragTop = 0; dragBottom = 0; dragMove = 0
    }

    // Проміжок «+» з урахуванням ручок, які зараз тягнуть
    private func liveSlot(date: Date, minutes: Int, day: WeekDay, hours: ClosedRange<Int>) -> (start: Int, minutes: Int, bounds: ClosedRange<Int>) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let base = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let bounds = WeekBoard.slotBounds(startMinute: base, day: day, hours: hours)
        let live = WeekBoard.resized(start: base, minutes: minutes, topDelta: dragTop, bottomDelta: dragBottom, moveDelta: dragMove, bounds: bounds)
        return (live.start, live.minutes, bounds)
    }

    // «+»: тап — записати; верхня ручка — початок, нижня — кінець, середина — пересунути
    private func slotView(date: Date, minutes: Int, day: WeekDay, hours: ClosedRange<Int>, width: CGFloat) -> some View {
        let live = liveSlot(date: date, minutes: minutes, day: day, hours: hours)
        let top = y(minute: live.start, hours: hours)
        let height = max(y(minute: live.start + live.minutes, hours: hours) - top - 2, 26)

        func commit() {
            if let start = calendar.date(byAdding: .minute, value: live.start, to: calendar.startOfDay(for: day.day)) {
                selection = .slot(start, minutes: live.minutes)
            }
            resetDrag()
        }

        func handle(_ edge: VerticalEdge) -> some View {
            Capsule()
                .fill(colors.accent)
                .frame(width: 22, height: 6)
                .frame(maxWidth: .infinity)
                .frame(height: 22)
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { value in
                            let delta = Int(Double(value.translation.height) * Double((hours.upperBound - hours.lowerBound) * 60) / Double(candleHeight))
                            if edge == .top { dragTop = delta } else { dragBottom = delta }
                        }
                        .onEnded { _ in commit() }
                )
        }

        return ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(colors.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .background(RoundedRectangle(cornerRadius: 6).fill(colors.accent.opacity(0.16)))
                .overlay(
                    Image(systemName: "plus")
                        .font(.caption.bold())
                        .foregroundColor(colors.accent)
                )
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            dragMove = Int(Double(value.translation.height) * Double((hours.upperBound - hours.lowerBound) * 60) / Double(candleHeight))
                        }
                        .onEnded { _ in commit() }
                )
                .onTapGesture { newAppointment = NewAppointment(date: date, minutes: minutes) }

            VStack {
                handle(.top).offset(y: -11)
                Spacer()
                handle(.bottom).offset(y: 11)
            }
        }
        .frame(width: max(width - 2, 0), height: height)
        .offset(y: top + 1)
        .onChange(of: live.minutes + live.start) { UISelectionFeedbackGenerator().selectionChanged() }
        .accessibilityIdentifier("week.slot")
    }

    private func segmentGradient(completed: Bool) -> LinearGradient {
        completed
            ? LinearGradient(colors: [WeekPalette.mutedTop, WeekPalette.mutedBottom], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [WeekPalette.top, WeekPalette.middle, WeekPalette.bottom], startPoint: .top, endPoint: .bottom)
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(WeekPalette.middle, "home.week.planned")
            legendItem(WeekPalette.mutedTop, "home.week.completed")
            HStack(spacing: 4) {
                Circle().fill(colors.warning).frame(width: 7, height: 7)
                Text(localization.localizedString(for: "home.week.notReminded"))
                    .font(.caption2)
                    .foregroundColor(colors.textSecondary)
            }
            HStack(spacing: 4) {
                DayOffHatch(color: colors.textMuted)
                    .frame(width: 9, height: 9)
                    .clipShape(RoundedRectangle(cornerRadius: 2))
                    .overlay(RoundedRectangle(cornerRadius: 2).stroke(colors.textMuted.opacity(0.6), lineWidth: 0.6))
                Text(localization.localizedString(for: "home.rhythm.dayOffLegend"))
                    .font(.caption2)
                    .foregroundColor(colors.textSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func legendItem(_ color: Color, _ key: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(localization.localizedString(for: key))
                .font(.caption2)
                .foregroundColor(colors.textSecondary)
        }
    }


    // MARK: - DETAILS UNDER THE BLOCK

    @ViewBuilder
    private func details(_ days: [WeekDay]) -> some View {

        switch selection {

        case .appointment(let id):
            if let appointment = appointments.first(where: { $0.id == id }) {
                AppointmentRow(appt: appointment, expandedAppointmentID: .constant(appointment.id))
                    .id(appointment.id)
                    .transition(.opacity)
            }

        case .day(let date):
            let ofDay = appointments
                .filter { calendar.isDate($0.startDate, inSameDayAs: date) && ($0.status == .active || $0.status == .completed) }
                .sorted { $0.startDate < $1.startDate }
            VStack(alignment: .leading, spacing: 10) {
                Text(AppFormatting.template("EEEEdMMMM", date, locale: localization.locale))
                    .font(.headline)
                    .foregroundColor(colors.textPrimary)
                if ofDay.isEmpty {
                    Text(localization.localizedString(for: "home.week.dayEmpty"))
                        .font(.subheadline)
                        .foregroundColor(colors.textSecondary)
                }
                ForEach(ofDay) { appointment in
                    AppointmentRow(appt: appointment, expandedAppointmentID: $expandedInDay)
                }
            }
            .transition(.opacity)

        case .slot(let date, let minutes):
            let hours = WeekBoard.hourRange(days: days, workingHours: workingHours)
            let day = days.first { calendar.isDate($0.day, inSameDayAs: date) }
            let slot = day.map { liveSlot(date: date, minutes: minutes, day: $0, hours: hours) }
            let liveDate = slot.flatMap { calendar.date(byAdding: .minute, value: $0.start, to: calendar.startOfDay(for: date)) } ?? date
            let live = (date: liveDate, minutes: slot?.minutes ?? minutes)
            Button {
                newAppointment = NewAppointment(date: live.date, minutes: live.minutes)
            } label: {
                Label(
                    String(format: localization.localizedString(for: "home.week.bookAt"),
                           AppFormatting.template("EEEdMMM", live.date, locale: localization.locale) + ", "
                           + AppFormatting.clock(live.date) + "–"
                           + AppFormatting.clock(live.date.addingTimeInterval(Double(live.minutes) * 60))
                           + " · " + DurationText.text(live.minutes, locale: localization.locale, localized: localization.localizedString(for:))),
                    systemImage: "plus.circle.fill"
                )
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .font(.headline)
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding()
                .background(RoundedRectangle(cornerRadius: 16).fill(colors.buttonPrimary))
            }
            .accessibilityIdentifier("week.book")
            .transition(.opacity)

        case nil:
            EmptyView()
        }
    }
}


private struct NewAppointment: Identifiable {
    let date: Date
    let minutes: Int
    var id: Date { date }
}


// Кольори свічок: вишневий градієнт для запланованих, приглушений — для завершених
private enum WeekPalette {
    static let top = Color(red: 1.0, green: 0.55, blue: 0.68)
    static let middle = Color(red: 0.96, green: 0.20, blue: 0.42)
    static let bottom = Color(red: 0.62, green: 0.05, blue: 0.24)
    static let deep = Color(red: 0.45, green: 0.02, blue: 0.16)
    static let mutedTop = Color(red: 0.70, green: 0.42, blue: 0.52)
    static let mutedBottom = Color(red: 0.42, green: 0.18, blue: 0.28)
}


// Штрихування вихідного дня
private struct DayOffHatch: View {
    let color: Color
    var body: some View {
        Canvas { context, size in
            var path = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += 9
            }
            context.stroke(path, with: .color(color), lineWidth: 1.5)
        }
    }
}
