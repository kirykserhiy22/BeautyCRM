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
    var scrollProxy: ScrollViewProxy? = nil
    // Відкрити тиждень цього дня і показати його записи (з Головної)
    var focusDay: Binding<Date?>? = nil
    // У Календарі під сіткою — шкала вибраного дня замість карток записів
    var dayTimeline: ((Date) -> AnyView)? = nil
    let dayOffKeys: Set<String>
    var myTime: [MyTimeBlock] = []
    // Тап по «Моєму часу» у свічці — відкрити його
    var onSelectMyTime: (MyTimeBlock) -> Void = { _ in }
    let workingHours: DayTimeScale

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var currency: CurrencyManager

    private enum Selection: Equatable {
        case appointment(UUID)
        case day(Date)
        case gap(FreeGap)
        case myTime(UUID)
    }

    @State private var weekOffset = 0
    @State private var selection: Selection?
    @State private var newAppointment: NewAppointment?
    @State private var newMyTime: NewMyTime?
    // Поки тягнуть «+»: зсув пальця в хвилинах
    // Розгорнутий запис у списку дня
    @State private var expandedInDay: UUID?

    private static let detailsAnchor = "week.details"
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

        let days = WeekBoard.days(appointments: appointments, dayOffKeys: dayOffKeys, myTime: myTime, reference: reference)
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
                .id(Self.detailsAnchor)
        }
        // Відкрили запис чи день — прокрутити сторінку, щоб картку було видно
        .onChange(of: selection) { _, newValue in
            // Картка запису — повністю на екрані; довгий список дня — від початку
            let anchor: UnitPoint?
            switch newValue {
            case .appointment, .gap: anchor = .bottom
            case .myTime: anchor = .top
            case .day: anchor = .center
            default: anchor = nil
            }
            guard let anchor else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                withAnimation(.easeInOut(duration: 0.35)) {
                    scrollProxy?.scrollTo(Self.detailsAnchor, anchor: anchor)
                }
            }
        }
        .onAppear(perform: applyFocus)
        // Записали у вільний проміжок — пунктир стискається до того, що лишилось вільним
        .onChange(of: appointments.map(\.startDate)) { refreshGap() }
        .onChange(of: focusDay?.wrappedValue) { applyFocus() }
        .sheet(item: $newAppointment) { item in
            AppointmentFormView(initialDate: item.date, initialDuration: item.minutes)
        }
        .sheet(item: $newMyTime) { item in
            NavigationStack {
                MyTimeFormView(start: item.start, end: item.end)
            }
        }
        // Закрили проміжок «Моїм часом» — пунктир стискається так само, як після запису
        .onChange(of: myTime.map(\.start)) { refreshGap() }
    }


    private func refreshGap() {
        guard case let .gap(old) = selection else { return }
        let days = WeekBoard.days(appointments: appointments, dayOffKeys: dayOffKeys, myTime: myTime, reference: reference)
        let hours = WeekBoard.hourRange(days: days, workingHours: workingHours)
        guard let day = days.first(where: { calendar.isDate($0.day, inSameDayAs: old.day) }) else {
            selection = nil
            return
        }
        // Перше вільне місце в межах старого проміжку
        let candidates = [old.lower] + day.busy.map(\.end).filter { $0 >= old.lower && $0 < old.upper }
        let gap = candidates.lazy
            .compactMap { WeekBoard.freeGap(atMinute: $0, day: day, hours: hours, calendar: calendar) }
            .first { $0.lower < old.upper }
        withAnimation(.easeOut(duration: 0.2)) {
            selection = gap.map { .gap($0) }
        }
    }

    private func weekSummary(_ days: [WeekDay]) -> some View {
        let summary = WeekBoard.summary(days: days, workingHours: workingHours, calendar: calendar)
        let duration: (Int) -> String = {
            DurationText.text($0, locale: localization.locale, localized: localization.localizedString(for:))
        }
        let start = days.first?.day ?? Date()
        let end = calendar.date(byAdding: .day, value: 7, to: start) ?? start
        let ofWeek = appointments.filter { $0.startDate >= start && $0.startDate < end }
        let earned = ofWeek.filter { $0.status == .completed }.reduce(Decimal(0)) { $0 + ($1.netPrice ?? 0) }
        let expected = ofWeek.filter { $0.status == .active }.reduce(Decimal(0)) { $0 + $1.totalPlannedPrice }
        let hasFuture = summary.workingDaysAhead > 0
        let isFree = hasFuture && summary.plannedCount == 0

        return VStack(alignment: .leading, spacing: 8) {
            Text(localization.localizedString(for: isFree && !summary.hasPast ? "week.summary.free" : "week.summary.title"))
                .font(.headline)
                .foregroundColor(colors.textPrimary)

            // Що вже зроблено (навіть 0 — щоб було видно, що тиждень порахований)
            if summary.hasPast || summary.completedCount > 0 {
                Text(String(format: localization.localizedString(for: "week.summary.done"),
                            summary.completedCount, currency.format(earned)))
                    .font(.subheadline)
                    .foregroundColor(colors.textPrimary)
            }

            if summary.plannedCount > 0 {
                Text(String(format: localization.localizedString(for: "week.summary.planned"),
                            summary.plannedCount, currency.format(expected)))
                    .font(.subheadline)
                    .foregroundColor(colors.textPrimary)
            }

            if hasFuture {
                Text(String(format: localization.localizedString(for: "week.summary.ahead"),
                            summary.workingDaysAhead, duration(summary.freeMinutes)))
                    .font(.subheadline)
                    .foregroundColor(colors.textSecondary)
            }

            if isFree {
                Button {
                    newAppointment = NewAppointment(date: nextFreeStart(days), minutes: 60)
                } label: {
                    Label(localization.localizedString(for: "appointment.createButton"), systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(colors.buttonPrimary))
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(RoundedRectangle(cornerRadius: 18).fill(colors.card))
        .transition(.opacity)
    }

    // Перше вільне місце цього тижня (або початок робочого дня завтра)
    private func nextFreeStart(_ days: [WeekDay]) -> Date {
        let hours = WeekBoard.hourRange(days: [], workingHours: workingHours)
        if let first = WeekBoard.freeWindows(days: days, hours: hours, minimumMinutes: 30, calendar: calendar).first {
            return first.date(minute: first.lower, calendar: calendar)
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) ?? Date()
        return calendar.date(byAdding: .minute, value: workingHours.startMinute, to: tomorrow) ?? tomorrow
    }

    private func dayTimelineSection(_ day: Date, _ timeline: (Date) -> AnyView) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(AppFormatting.template("EEEEdMMMM", day, locale: localization.locale))
                .font(.headline)
                .foregroundColor(colors.textPrimary)
            timeline(day)
        }
        .transition(.opacity)
    }

    private func applyFocus() {
        guard let day = focusDay?.wrappedValue else { return }
        let thisWeek = calendar.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        let target = calendar.dateInterval(of: .weekOfYear, for: day)?.start ?? day
        weekOffset = calendar.dateComponents([.weekOfYear], from: thisWeek, to: target).weekOfYear ?? 0
        selection = .day(calendar.startOfDay(for: day))
        focusDay?.wrappedValue = nil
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

                // Свічка дня — суцільний градієнт у фірмових тонах; вихідний — блідий
                Capsule(style: .continuous)
                    .fill(WeekPalette.candle(load: day.load(hours: hours)))
                    .opacity(day.isDayOff ? 0.3 : 1)
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        let total = (hours.upperBound - hours.lowerBound) * 60
                        let minute = hours.lowerBound * 60 + Int(location.y / candleHeight * CGFloat(total))
                        withAnimation(.easeOut(duration: 0.15)) {
                            // Перший тап — вибрати день (вся свічка, «+» на вільних місцях),
                            // наступний — вільний проміжок, куди торкнулись
                            let dayChosen: Bool = {
                                switch selection {
                                case .day(let date): return calendar.isDate(date, inSameDayAs: day.day)
                                case .gap(let gap): return calendar.isDate(gap.day, inSameDayAs: day.day)
                                default: return false
                                }
                            }()
                            if !dayChosen {
                                selection = .day(day.day)
                                expandedInDay = nil
                            } else if let gap = WeekBoard.freeGap(atMinute: minute, day: day, hours: hours, calendar: calendar) {
                                selection = .gap(gap)
                            } else {
                                selection = .day(day.day)
                            }
                        }
                    }

                if day.isDayOff {
                    HatchPattern(color: colors.textMuted.opacity(0.35), spacing: 9, lineWidth: 1.5)
                        .clipShape(Capsule(style: .continuous))
                        .allowsHitTesting(false)
                }

                ForEach(day.myTime) { block in
                    myTimeView(block, hours: hours, width: geometry.size.width)
                }

                ForEach(day.segments) { segment in
                    segmentView(segment, hours: hours, width: geometry.size.width)
                }

                if isSelectedDay {
                    freeSpotMarkers(day, hours: hours)
                }

                if case let .gap(gap) = selection, calendar.isDate(gap.day, inSameDayAs: day.day) {
                    gapView(gap, hours: hours, width: geometry.size.width)
                }

                if isToday {
                    TimelineView(.periodic(from: .now, by: 60)) { context in
                        let parts = calendar.dateComponents([.hour, .minute], from: context.date)
                        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                        if minute >= hours.lowerBound * 60 && minute <= hours.upperBound * 60 {
                            // Лінія «зараз» — сіра пунктирна, щоб не зливатися з записами
                            let lineY = y(minute: minute, hours: hours)
                            Path { path in
                                path.move(to: CGPoint(x: 0, y: lineY))
                                path.addLine(to: CGPoint(x: geometry.size.width, y: lineY))
                            }
                            .stroke(colors.textSecondary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(height: candleHeight)
        .overlay(
            Capsule(style: .continuous)
                .inset(by: -3)
                .stroke(
                    isSelectedDay ? colors.accent : (isToday ? colors.textMuted : Color.clear),
                    style: StrokeStyle(lineWidth: isSelectedDay ? 1.5 : 1, dash: isSelectedDay ? [] : [4, 3])
                )
        )
        .frame(maxWidth: .infinity)
    }

    // «Мій час» у свічці: заштрихований прямокутник із пунктиром, без імені клієнтки
    @ViewBuilder
    private func myTimeView(_ block: WeekMyTime, hours: ClosedRange<Int>, width: CGFloat) -> some View {
        let start = max(block.startMinute, hours.lowerBound * 60)
        let end = min(block.endMinute, hours.upperBound * 60)
        if end > start {
            let top = y(minute: start, hours: hours)
            let height = max(y(minute: end, hours: hours) - top - 2, 12)
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(WeekPalette.glassText.opacity(0.25))
                .overlay(
                    HatchPattern(color: Color.white.opacity(0.55), spacing: 6, lineWidth: 1)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(selection == .myTime(block.id) ? WeekPalette.deep : Color.clear, lineWidth: 2)
                )
                .overlay {
                    if height >= 22 {
                        Image(systemName: "cup.and.saucer")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
                .frame(width: max(width - 6, 0), height: height)
                .offset(y: top + 1)
                // Як із записом: перший тап — картка під сіткою, повторний — зняти вибір
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.15)) {
                        selection = selection == .myTime(block.id) ? nil : .myTime(block.id)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(block.note.isEmpty ? localization.localizedString(for: "myTime.title") : block.note)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("week.myTime")
        }
    }

    private func segmentView(_ segment: WeekSegment, hours: ClosedRange<Int>, width: CGFloat) -> some View {
        let top = y(minute: segment.startMinute, hours: hours)
        let height = max(y(minute: segment.endMinute, hours: hours) - top - 2, 14)
        let isSelected = selection == .appointment(segment.id)
        let time = String(format: "%d:%02d", segment.startMinute / 60, segment.startMinute % 60)
        let endTime = String(format: "%d:%02d", segment.endMinute / 60, segment.endMinute % 60)

        // Запис — скляна капсула поверх свічки (Liquid Glass на iOS 26, імітація — на старших)
        return VStack(spacing: 0) {
            Text(segment.firstName)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if height >= 30 {
                Text(time)
                    .font(.system(size: 9, weight: .medium))
                    .opacity(0.8)
            }
            // До котрої — щоб не відкривати запис заради кінця
            if height >= 44 {
                Text("–" + endTime)
                    .font(.system(size: 9, weight: .medium))
                    .opacity(0.8)
            }
        }
        .foregroundColor(WeekPalette.glassText)
        .padding(.horizontal, 2)
        .frame(width: max(width - 6, 0), height: height)
        .modifier(GlassCapsule())
        .opacity(segment.isCompleted ? 0.55 : 1)
        .overlay(alignment: .topTrailing) {
            if segment.notReminded {
                Circle().fill(colors.warning).frame(width: 6, height: 6).padding(.top, 3).padding(.trailing, 4)
            }
        }
        .overlay(
            Capsule(style: .continuous)
                .stroke(isSelected ? WeekPalette.deep : Color.clear, lineWidth: 2)
        )
        .offset(y: top + 1)
        .onTapGesture {
            withAnimation(.easeOut(duration: 0.15)) {
                selection = isSelected ? nil : .appointment(segment.id)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(segment.firstName), \(time)–\(endTime)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("week.segment")
    }


    // Вибраний день: «+» посередині кожного вільного місця від 30 хв
    private func freeSpotMarkers(_ day: WeekDay, hours: ClosedRange<Int>) -> some View {
        let spots = WeekBoard.freeWindows(days: [day], hours: hours, minimumMinutes: 30, calendar: calendar)
        return ZStack(alignment: .top) {
            ForEach(spots, id: \.self) { spot in
                let middle = y(minute: (spot.lower + spot.upper) / 2, hours: hours)
                Image(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(WeekPalette.glassText)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.white.opacity(0.85)))
                    .offset(y: middle - 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .allowsHitTesting(false)
    }

    // Вільний проміжок пунктиром з «+»; тап — форма запису (час майстер виставляє там)
    private func gapView(_ gap: FreeGap, hours: ClosedRange<Int>, width: CGFloat) -> some View {
        let top = y(minute: gap.lower, hours: hours)
        let height = max(y(minute: gap.upper, hours: hours) - top - 2, 22)

        return Capsule(style: .continuous)
            .strokeBorder(Color.white, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            .background(Capsule(style: .continuous).fill(Color.white.opacity(0.35)))
            .overlay(
                Image(systemName: "plus")
                    .font(.caption.bold())
                    .foregroundColor(WeekPalette.glassText)
            )
            .frame(width: max(width - 2, 0), height: height)
            .offset(y: top + 1)
            .onTapGesture { book(gap) }
            .accessibilityIdentifier("week.slot")
    }

    // Форма відкривається з початком проміжку; тривалість — до години, далі за послугами
    private func book(_ gap: FreeGap) {
        newAppointment = NewAppointment(date: gap.date(minute: gap.lower, calendar: calendar), minutes: min(60, gap.length))
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(opacity: 1, "home.week.planned")
            legendItem(opacity: 0.55, "home.week.completed")
            HStack(spacing: 4) {
                Circle().fill(colors.warning).frame(width: 7, height: 7)
                Text(localization.localizedString(for: "home.week.notReminded"))
                    .font(.caption2)
                    .foregroundColor(colors.textSecondary)
            }
            HStack(spacing: 4) {
                HatchPattern(color: colors.textMuted, spacing: 9, lineWidth: 1.5)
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

    private func legendItem(opacity: Double, _ key: String) -> some View {
        HStack(spacing: 4) {
            Capsule().fill(WeekPalette.candle).frame(width: 9, height: 12)
                .overlay(Capsule().fill(Color.white.opacity(0.6)).padding(2))
                .opacity(opacity)
            Text(localization.localizedString(for: key))
                .font(.caption2)
                .foregroundColor(colors.textSecondary)
        }
    }


    // MARK: - DETAILS UNDER THE BLOCK

    @ViewBuilder
    private func details(_ days: [WeekDay]) -> some View {

        switch selection {

        case .appointment(let id) where dayTimeline != nil:
            if let appointment = appointments.first(where: { $0.id == id }), let dayTimeline {
                dayTimelineSection(calendar.startOfDay(for: appointment.startDate), dayTimeline)
            }

        case .day(let date) where dayTimeline != nil:
            if let dayTimeline {
                dayTimelineSection(date, dayTimeline)
            }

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
                    Text(localization.localizedString(
                        for: calendar.startOfDay(for: date) < calendar.startOfDay(for: Date()) ? "week.dayEmptyPast" : "home.week.dayEmpty"
                    ))
                        .font(.subheadline)
                        .foregroundColor(colors.textSecondary)
                }
                ForEach(ofDay) { appointment in
                    AppointmentRow(appt: appointment, expandedAppointmentID: $expandedInDay)
                }
            }
            .transition(.opacity)

        case .gap(let gap):
            gapPanel(gap)
                .transition(.opacity)

        case .myTime(let id):
            if let block = myTime.first(where: { $0.id == id && $0.deletedAt == nil }) {
                VStack(spacing: 12) {
                    myTimePanel(block)
                    if let dayTimeline {
                        dayTimelineSection(calendar.startOfDay(for: block.start), dayTimeline)
                    }
                }
                .transition(.opacity)
            }

        case nil:
            // У Календарі, поки день не вибраний, — підсумок тижня замість пустоти
            if dayTimeline != nil {
                weekSummary(days)
            }
        }
    }

    // Картка «Мого часу»: нотатка, день, з — до; «Змінити» відкриває форму
    private func myTimePanel(_ block: MyTimeBlock) -> some View {
        let range = AppFormatting.clock(block.start) + " – " + AppFormatting.clock(block.end)
        let duration = DurationText.text(
            Int(block.duration / 60), locale: localization.locale, localized: localization.localizedString(for:)
        )

        return VStack(alignment: .leading, spacing: 12) {

            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "cup.and.saucer")
                    .font(.title3)
                    .foregroundColor(colors.accent)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(colors.cardSecondary))

                VStack(alignment: .leading, spacing: 2) {
                    Text(localization.localizedString(for: "myTime.title"))
                        .font(.caption.weight(.semibold))
                        .foregroundColor(colors.textSecondary)
                    Text(block.note.isEmpty ? localization.localizedString(for: "myTime.title") : block.note)
                        .font(.headline)
                        .foregroundColor(colors.textPrimary)
                    Text("\(range) · \(duration)")
                        .font(.subheadline)
                        .foregroundColor(colors.textPrimary)
                    Text(AppFormatting.template("EEEEdMMMM", block.start, locale: localization.locale))
                        .font(.subheadline)
                        .foregroundColor(colors.textSecondary)
                }
                Spacer(minLength: 0)
            }

            Button {
                onSelectMyTime(block)
            } label: {
                Label(localization.localizedString(for: "myTime.edit"), systemImage: "pencil")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(colors.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(colors.buttonSecondary))
            }
            .accessibilityIdentifier("week.myTime.edit")
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 18).fill(colors.card))
        .accessibilityIdentifier("week.myTime.card")
    }

    // Під блоком: скільки вільно і «Створити запис»
    private func gapPanel(_ gap: FreeGap) -> some View {
        let range = AppFormatting.clock(gap.date(minute: gap.lower, calendar: calendar)) + "–"
            + AppFormatting.clock(gap.date(minute: gap.upper, calendar: calendar))
        let duration = DurationText.text(gap.length, locale: localization.locale, localized: localization.localizedString(for:))

        return VStack(alignment: .leading, spacing: 12) {

            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: localization.localizedString(for: "home.week.freeGap"), range, duration))
                    .font(.headline)
                    .foregroundColor(colors.textPrimary)
                Text(AppFormatting.template("EEEEdMMMM", gap.day, locale: localization.locale))
                    .font(.subheadline)
                    .foregroundColor(colors.textSecondary)
            }

            Button {
                book(gap)
            } label: {
                Label(localization.localizedString(for: "appointment.createButton"), systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(colors.buttonPrimary))
            }
            .accessibilityIdentifier("week.book")

            // Закрити цей проміжок для своїх справ
            Button {
                newMyTime = NewMyTime(
                    start: gap.date(minute: gap.lower, calendar: calendar),
                    end: gap.date(minute: gap.upper, calendar: calendar)
                )
            } label: {
                Label(localization.localizedString(for: "myTime.title"), systemImage: "cup.and.saucer")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(colors.textPrimary)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(colors.buttonSecondary))
            }
            .accessibilityIdentifier("week.myTime.new")
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 18).fill(colors.card))
    }
}


private struct NewMyTime: Identifiable {
    let start: Date
    let end: Date
    var id: Date { start }
}


private struct NewAppointment: Identifiable {
    let date: Date
    let minutes: Int
    var id: Date { date }
}


// Кольори тижневого блоку: градієнт свічки, текст на склі
enum WeekPalette {
    // Свічка за завантаженням: вільний день світлий, щільний — глибокий вишневий
    private static let light: [(Double, Double, Double)] = [(0.98, 0.92, 0.94), (0.96, 0.75, 0.82), (0.93, 0.58, 0.69)]
    private static let dense: [(Double, Double, Double)] = [(0.93, 0.58, 0.69), (0.60, 0.21, 0.34), (0.29, 0.08, 0.16)]

    static func candle(load: Double) -> LinearGradient {
        // Пів дня записів — уже найтемніша свічка
        let t = min(max(load / 0.6, 0), 1)
        let colors = zip(light, dense).map { a, b in
            Color(red: a.0 + (b.0 - a.0) * t, green: a.1 + (b.1 - a.1) * t, blue: a.2 + (b.2 - a.2) * t)
        }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    // Для легенди — середньо завантажений день
    static let candle = candle(load: 0.3)

    static let glassText = Color(red: 0.29, green: 0.08, blue: 0.16)
    static let deep = Color(red: 0.45, green: 0.02, blue: 0.16)
}


// Штрихування вихідного дня
// Скляна капсула запису: справжній Liquid Glass на iOS 26, на iOS 17–18 — матове скло з відблиском
private struct GlassCapsule: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.tint(Color.white.opacity(0.35)), in: Capsule(style: .continuous))
        } else {
            content
                .background(
                    Capsule(style: .continuous)
                        .fill(.ultraThinMaterial)
                        .overlay(
                            Capsule(style: .continuous).fill(
                                LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.15)],
                                               startPoint: .top, endPoint: .bottom)
                            )
                        )
                        .overlay(Capsule(style: .continuous).stroke(Color.white.opacity(0.8), lineWidth: 1))
                        .shadow(color: WeekPalette.deep.opacity(0.25), radius: 3, y: 1)
                )
        }
    }
}
