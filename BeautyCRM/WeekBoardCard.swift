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
    @State private var slotDrag: Int = 0
    // Розгорнутий запис у списку дня
    @State private var expandedInDay: UUID?

    private let candleHeight: CGFloat = 330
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
                HStack(alignment: .top, spacing: 5) {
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


    // MARK: - CANDLE

    private func y(minute: Int, hours: ClosedRange<Int>) -> CGFloat {
        let total = CGFloat((hours.upperBound - hours.lowerBound) * 60)
        return CGFloat(minute - hours.lowerBound * 60) / total * candleHeight
    }

    private func candle(_ day: WeekDay, hours: ClosedRange<Int>) -> some View {

        let isToday = calendar.isDateInToday(day.day)
        let isSelectedDay = selection == .day(day.day)

        return GeometryReader { geometry in
            ZStack(alignment: .top) {

                // Порожнє місце: тап → «+»
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        let total = (hours.upperBound - hours.lowerBound) * 60
                        let minute = hours.lowerBound * 60 + Int(location.y / candleHeight * CGFloat(total))
                        if let slot = WeekBoard.freeSlot(atMinute: minute, day: day, hours: hours) {
                            withAnimation(.easeOut(duration: 0.15)) {
                                selection = .slot(slot.start, minutes: slot.minutes)
                            }
                        } else {
                            withAnimation(.easeOut(duration: 0.15)) { selection = .day(day.day) }
                        }
                    }

                if day.isDayOff {
                    DayOffHatch(color: colors.textMuted.opacity(0.35))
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
        .clipShape(Capsule(style: .continuous))
        .overlay(
            Capsule(style: .continuous)
                .stroke(isToday || isSelectedDay ? colors.accent : colors.divider, lineWidth: isToday || isSelectedDay ? 2 : 1.2)
        )
        .frame(maxWidth: .infinity)
    }

    private func segmentView(_ segment: WeekSegment, hours: ClosedRange<Int>, width: CGFloat) -> some View {
        let top = y(minute: segment.startMinute, hours: hours)
        let height = max(y(minute: segment.endMinute, hours: hours) - top - 2, 16)
        let isSelected = selection == .appointment(segment.id)

        return ZStack(alignment: .topTrailing) {
            Capsule(style: .continuous)
                .fill(segmentGradient(completed: segment.isCompleted))
                // Легкий відблиск зверху — «скляна» капсула, як на рендері
                .overlay(
                    Capsule(style: .continuous)
                        .fill(LinearGradient(colors: [Color.white.opacity(0.35), Color.white.opacity(0)],
                                             startPoint: .top, endPoint: .center))
                        .padding(2)
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(isSelected ? colors.textPrimary : Color.white.opacity(0.12), lineWidth: isSelected ? 2 : 0.8)
                )

            if height >= 22 {
                Text(segment.initials)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(WeekPalette.bottom)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.92)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            if segment.notReminded {
                Circle()
                    .fill(colors.warning)
                    .frame(width: 6, height: 6)
                    .padding(4)
            }
        }
        .frame(width: max(width - 6, 0), height: height)
        .shadow(color: WeekPalette.deep.opacity(segment.isCompleted ? 0 : 0.35), radius: 4, y: 2)
        .offset(y: top + 1)
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.15)) {
                selection = isSelected ? nil : .appointment(segment.id)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(segment.initials)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("week.segment")
    }

    // «+»: тап — записати; потягнути вниз/угору — розтягнути проміжок (крок 15 хв)
    private func slotView(date: Date, minutes: Int, day: WeekDay, hours: ClosedRange<Int>, width: CGFloat) -> some View {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let baseStart = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let bounds = WeekBoard.slotBounds(startMinute: baseStart, day: day, hours: hours)
        let live = WeekBoard.stretched(start: baseStart, minutes: minutes, dragMinutes: slotDrag, bounds: bounds)
        let top = y(minute: live.start, hours: hours)
        let height = max(y(minute: live.start + live.minutes, hours: hours) - top - 2, 22)
        let minutesPerPoint = Double((hours.upperBound - hours.lowerBound) * 60) / Double(candleHeight)

        return Capsule(style: .continuous)
            .strokeBorder(colors.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .background(Capsule(style: .continuous).fill(colors.accent.opacity(0.14)))
            .overlay(
                VStack(spacing: 2) {
                    Image(systemName: "plus")
                        .font(.caption.bold())
                    if height >= 44 {
                        Image(systemName: "arrow.up.and.down")
                            .font(.system(size: 8, weight: .bold))
                            .opacity(0.7)
                    }
                }
                .foregroundColor(colors.accent)
            )
            .frame(width: max(width - 6, 0), height: height)
            .offset(y: top + 1)
            .highPriorityGesture(
                DragGesture(minimumDistance: 3)
                    .onChanged { value in
                        let next = Int(Double(value.translation.height) * minutesPerPoint)
                        if WeekBoard.stretched(start: baseStart, minutes: minutes, dragMinutes: next, bounds: bounds)
                            != WeekBoard.stretched(start: baseStart, minutes: minutes, dragMinutes: slotDrag, bounds: bounds) {
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                        slotDrag = next
                    }
                    .onEnded { _ in
                        let result = WeekBoard.stretched(start: baseStart, minutes: minutes, dragMinutes: slotDrag, bounds: bounds)
                        if let start = calendar.date(byAdding: .minute, value: result.start, to: calendar.startOfDay(for: day.day)) {
                            selection = .slot(start, minutes: result.minutes)
                        }
                        slotDrag = 0
                    }
            )
            .onTapGesture { newAppointment = NewAppointment(date: date, minutes: minutes) }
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


    // Проміжок «+» з урахуванням того, що його зараз тягнуть (для підпису кнопки)
    private func liveSlot(date: Date, minutes: Int, days: [WeekDay]) -> (date: Date, minutes: Int) {
        guard slotDrag != 0, let day = days.first(where: { calendar.isDate($0.day, inSameDayAs: date) }) else {
            return (date, minutes)
        }
        let hours = WeekBoard.hourRange(days: days, workingHours: workingHours)
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        let base = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        let bounds = WeekBoard.slotBounds(startMinute: base, day: day, hours: hours)
        let result = WeekBoard.stretched(start: base, minutes: minutes, dragMinutes: slotDrag, bounds: bounds)
        let start = calendar.date(byAdding: .minute, value: result.start, to: calendar.startOfDay(for: day.day)) ?? date
        return (start, result.minutes)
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
            let live = liveSlot(date: date, minutes: minutes, days: days)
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
