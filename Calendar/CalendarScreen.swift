//
//  Untitled.swift
//  BeautyCRM
//
//  Created by Serhii Kiryk on 03.05.26.
//

import SwiftUI
import SwiftData

enum CalendarMode: String {
    case week
    case month
}

struct CalendarScreen: View {
    @EnvironmentObject var localization: LocalizationManager
    @Environment(\.modelContext) private var context
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var theme: ThemeManager
    
    @Query private var appointments: [Appointment]
    @Query private var profiles: [UserProfile]
    @Query(filter: #Predicate<DayOff> { $0.deletedAt == nil })
    private var dayOffs: [DayOff]
    @Query(filter: #Predicate<MyTimeBlock> { $0.deletedAt == nil }, sort: \MyTimeBlock.start)
    private var myTimeBlocks: [MyTimeBlock]
    @State private var editingMyTime: MyTimeBlock?
    
    @State private var selectedDate = Date()
    // Тиждень (сітка-свічки) або Місяць (місяць + шкала дня); запам'ятовується
    @AppStorage("calendar.mode") private var mode: CalendarMode = .week
    @State private var focusDay: Date?
    @State private var selectedDates: Set<Date> = []   // 👈 ВАЖЛИВО
    @State private var showCreate = false
    @State private var expandedAppointmentID: UUID?
    @State private var selectedAppointment: Appointment?
    @StateObject private var moves = TimelineMoveModel()
    // Поки запис тягнуть, календар не згортається: інакше шкала стрибне під пальцем
    @State private var isDraggingAppointment = false
    @State private var showsCancelled = false

    // Календар згорнутий в один тиждень (коли список записів прокручено вгору)
    @State private var isCalendarCollapsed = false

    // Палець зараз гортає список (iOS 18+). На iOS 17 системи не знає — вважаємо, що так
    @State private var isUserScrolling = true

    // Коли календар востаннє перемикався: поки триває анімація, список «пружинить»,
    // і цей рух не має перемикати календар назад
    @State private var lastCollapseToggle = Date.distantPast

    private let listSpace = "appointmentsList"
    
    private var userDayOffs: [DayOff] {
        guard let userID = appState.session.userID else { return [] }
        return dayOffs.filter { $0.userID == userID }
    }
    private var userMyTime: [MyTimeBlock] {
        guard let userID = appState.session.userID else { return [] }
        return myTimeBlocks.filter { $0.userID == userID }
    }

    private func myTime(on day: Date) -> [MyTimeBlock] {
        let key = DayOff.key(for: day)
        return userMyTime.filter { $0.dayKey == key }
    }

    private var userAppointments: [Appointment] {

        guard let userID = appState.session.userID else {
            return []
        }

        return appointments.filter {
            $0.userID == userID
        }
    }
    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private var workingHours: DayTimeScale {
        let profile = profiles.first {
            $0.authUserID == appState.session.userID
        }
        return .workingHours(profile)
    }
    
    var body: some View {
        
        ZStack(alignment: .bottomTrailing) {
            
            
            
            VStack(spacing: 0) {

                header

                if mode == .week {
                    weekContent
                } else {

                if isCalendarCollapsed {

                    CalendarWeekStrip(
                        appointments: userAppointments,
                        dayOffs: userDayOffs,
                        selectedDay: $selectedDate,
                        workingHours: workingHours,
                        onExpand: { setCalendarCollapsed(false) }
                    )
                    .transition(.opacity)

                } else {

                    CalendarPagerView(
                        appointments: userAppointments,
                        dayOffs: userDayOffs,          // 👈 НЕ пустий масив
                        selectedDay: $selectedDate,
                        selectedDates: $selectedDates,
                        isEditingDayOff: false,
                        workingHours: workingHours
                    )
                    .transition(.opacity)
                }

                collapseHandle

                ScrollView {
                    LazyVStack(spacing: 12) {

                        if filteredAppointments.isEmpty && myTime(on: selectedDate).isEmpty {
                            emptyDayView
                        }

                        if !timelineAppointments.isEmpty || !myTime(on: selectedDate).isEmpty {
                            DayTimelineView(
                                day: selectedDate,
                                appointments: timelineAppointments,
                                workingHours: workingHours,
                                myTime: myTime(on: selectedDate),
                                onSelectMyTime: { editingMyTime = $0 },
                                onSelect: { selectedAppointment = $0 },
                                onMove: { appointment, newStart in
                                    moves.move(
                                        appointment,
                                        to: newStart,
                                        existing: userAppointments,
                                        context: context,
                                        localization: localization
                                    )
                                },
                                onOutsideHours: { moves.showOutsideHours(localization: localization) },
                                onDragActive: { isDraggingAppointment = $0 }
                            )
                        }

                        if !cancelledAppointments.isEmpty {
                            cancelledSection
                        }

                        // Місце під плаваючою кнопкою
                        Color.clear
                            .frame(height: 64)
                    }
                    .padding()
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(
                                key: AppointmentListOffsetKey.self,
                                value: geo.frame(in: .named(listSpace)).minY
                            )
                        }
                    )
                }
                .coordinateSpace(name: listSpace)
                .onListScroll { offset in
                    handleListOffset(offset)
                }
                .onUserScrollingChange { isUserScrolling = $0 }
                .onAppear {
                    if #available(iOS 18.0, *) {
                        isUserScrolling = false
                    }
                }
                }
            }
            Button {
                showCreate = true
            } label: {
                Image(systemName: "plus")
                    .font(.title2.bold())
                    .foregroundColor(colors.background)
                    .padding()
                    .background(colors.floatingButton)
                    .clipShape(Circle())
                    .shadow(
                        color: colors.shadow,
                        radius: 8,
                        y: 4
                    )
            }
            .accessibilityIdentifier("floating.add")
            .padding(.trailing, 20)
            .padding(.bottom, 20)
        }
        .background(colors.background)
        .navigationTitle(localization.localizedString(for: "tab.calendar"))
        .timelineNotice(moves, existing: userAppointments, bottomPadding: 88)
        .sheet(isPresented: $showCreate) {
            AppointmentFormView(initialDate: newAppointmentDate)
        }
        .sheet(item: $selectedAppointment) { appointment in
            AppointmentDetailScreen(appointment: appointment)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $editingMyTime) { block in
            NavigationStack {
                MyTimeFormView(block: block)
            }
        }
        .onAppear {
            // Як і раніше: при кожному відкритті — сьогодні, якщо не просили інший день
            if appState.openCalendarDay == nil { selectedDate = Date() }
            openRequestedDay()
        }
        .onChange(of: appState.openCalendarDay) { openRequestedDay() }
        .featureIntro(.calendar)
    }

    // День з Головної: «Ритм місяця» — у Місяці, «Вільні віконця» — на тижневій сітці
    private func openRequestedDay() {
        guard let day = appState.openCalendarDay else { return }
        selectedDate = day
        if appState.openCalendarAsWeek {
            mode = .week
            focusDay = day
        }
        appState.openCalendarDay = nil
        appState.openCalendarAsWeek = false
    }

    // MARK: - HEADER

    // Як на Головній: заголовок і фірмовий знак, під ними — невеликий перемикач
    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            TabHeader(title: localization.localizedString(for: "tab.calendar"))
            HStack(spacing: 2) {
                modeButton(.week, "calendar.mode.week")
                modeButton(.month, "calendar.mode.month")
            }
            .padding(3)
            .background(Capsule().fill(colors.cardSecondary))
            .accessibilityIdentifier("calendar.mode")
        }
        .padding(.horizontal)
        .padding(.top, 16)
        .padding(.bottom, 10)
    }

    private func modeButton(_ value: CalendarMode, _ key: String) -> some View {
        let selected = mode == value
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { mode = value }
        } label: {
            Text(localization.localizedString(for: key))
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundColor(selected ? .white : colors.textPrimary)
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .background(Capsule().fill(selected ? colors.accent : Color.clear))
        }
        .buttonStyle(.plain)
    }

    // MARK: - WEEK

    private var weekContent: some View {
        // Вибрали запис чи «Мій час» — сторінка прокручується до картки під сіткою
        ScrollViewReader { proxy in
        ScrollView {
                VStack(spacing: 12) {
                    WeekBoardCard(
                        appointments: userAppointments,
                        scrollProxy: proxy,
                        focusDay: $focusDay,
                        dayTimeline: { AnyView(weekDayTimeline($0)) },
                        dayOffKeys: Set(userDayOffs.map(\.dayKey)),
                        myTime: userMyTime,
                        onSelectMyTime: { editingMyTime = $0 },
                        workingHours: workingHours
                    )
                    // Місце під плаваючою кнопкою
                    Color.clear.frame(height: 64)
                }
                .padding(.horizontal)
        }
        }
    }

    // Шкала дня під тижневою сіткою — та сама, що в «Місяці»
    @ViewBuilder
    private func weekDayTimeline(_ day: Date) -> some View {
        let ofDay = userAppointments.filter {
            $0.status != .cancelled && $0.status != .archived
                && Calendar.current.isDate($0.startDate, inSameDayAs: day)
        }
        if ofDay.isEmpty && myTime(on: day).isEmpty {
            // Минулий день — просто «записів немає», без підказки записати
            let isPast = Calendar.current.startOfDay(for: day) < Calendar.current.startOfDay(for: Date())
            Text(localization.localizedString(for: isPast ? "week.dayEmptyPast" : "home.week.dayEmpty"))
                .font(.subheadline)
                .foregroundColor(colors.textSecondary)
        } else {
            DayTimelineView(
                day: day,
                appointments: ofDay,
                workingHours: workingHours,
                myTime: myTime(on: day),
                onSelectMyTime: { editingMyTime = $0 },
                onSelect: { selectedAppointment = $0 },
                onMove: { appointment, newStart in
                    moves.move(
                        appointment,
                        to: newStart,
                        existing: userAppointments,
                        context: context,
                        localization: localization
                    )
                },
                onOutsideHours: { moves.showOutsideHours(localization: localization) }
            )
        }
    }
    
    // MARK: - CANCELLED

    // На шкалі їх немає, але тут їх можна відновити або приховати
    private var cancelledSection: some View {

        VStack(spacing: 12) {

            Button {
                withAnimation(.snappy(duration: 0.25)) {
                    showsCancelled.toggle()
                }
            } label: {
                HStack {
                    Text(
                        String(
                            format: localization.localizedString(for: "calendar.cancelledCount"),
                            locale: localization.locale,
                            cancelledAppointments.count
                        )
                    )
                    .font(.subheadline.weight(.medium))

                    Spacer()

                    Image(systemName: showsCancelled ? "chevron.up" : "chevron.down")
                        .font(.caption.bold())
                }
                .foregroundColor(colors.textSecondary)
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showsCancelled {
                ForEach(cancelledAppointments) { appt in
                    AppointmentRow(
                        appt: appt,
                        expandedAppointmentID: $expandedAppointmentID
                    )
                }
            }
        }
    }


    // MARK: - EMPTY DAY

    // Підказка, коли на вибраний день немає записів
    private var emptyDayView: some View {

        VStack(spacing: 12) {

            Image(systemName: "calendar.badge.plus")
                .font(.system(size: 32))
                .foregroundColor(colors.textSecondary.opacity(0.6))

            Text(localization.localizedString(for: "calendar.emptyDay"))
                .font(.subheadline)
                .foregroundColor(colors.textSecondary)

            Button {
                showCreate = true
            } label: {
                Text(localization.localizedString(for: "calendar.addAppointment"))
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(colors.accent.opacity(0.12))
                    .foregroundColor(colors.accent)
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }


    // MARK: - COLLAPSE

    // Смужка-ручка між календарем і списком: дотик згортає / розгортає календар
    private var collapseHandle: some View {

        Button {
            setCalendarCollapsed(!isCalendarCollapsed)
        } label: {
            Capsule()
                .fill(colors.textSecondary.opacity(0.35))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // Прокрутка списку вгору згортає календар у тиждень;
    // потягнути список вниз на самому верху — розгортає назад
    private func handleListOffset(_ offset: CGFloat) {

        // Тільки жест пальцем і не одразу після попереднього перемикання —
        // інакше пружинення списку під час анімації перемикає календар туди й назад
        guard !isDraggingAppointment,
              isUserScrolling,
              Date().timeIntervalSince(lastCollapseToggle) > 0.6 else {
            return
        }

        if !isCalendarCollapsed && offset < -32 {
            setCalendarCollapsed(true)
        } else if isCalendarCollapsed && offset > 64 {
            setCalendarCollapsed(false)
        }
    }

    private func setCalendarCollapsed(_ collapsed: Bool) {

        guard collapsed != isCalendarCollapsed else {
            return
        }

        lastCollapseToggle = Date()

        withAnimation(.easeInOut(duration: 0.25)) {
            isCalendarCollapsed = collapsed
        }
    }

    // Час нового запису: сьогодні — найближча кругла година,
    // інший день — початок робочого дня (а не 00:00)
    private var newAppointmentDate: Date {

        let calendar = Calendar.current

        if calendar.isDateInToday(selectedDate) {
            return calendar.nextDate(
                after: Date(),
                matching: DateComponents(minute: 0),
                matchingPolicy: .nextTime
            ) ?? Date()
        }

        return calendar.date(
            byAdding: .minute,
            value: workingHours.startMinute,
            to: calendar.startOfDay(for: selectedDate)
        ) ?? selectedDate
    }

    private var timelineAppointments: [Appointment] {
        filteredAppointments.filter { $0.status != .cancelled }
    }

    private var cancelledAppointments: [Appointment] {
        filteredAppointments.filter { $0.status == .cancelled }
    }

    private var filteredAppointments: [Appointment] {
        guard let userID = appState.session.userID else { return [] }
        
        return appointments.filter {
            $0.userID == userID &&
            $0.status != .archived &&
            Calendar.current.isDate($0.startDate, inSameDayAs: selectedDate)
        }
        .sorted { $0.startDate < $1.startDate }
    }
}



// Положення верху списку записів (від'ємне, коли список прокручено вгору)
private struct AppointmentListOffsetKey: PreferenceKey {

    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}



private extension View {

    // Повідомляє, наскільки список прокручено (від'ємне — прокручено вгору).
    // На iOS 18+ — через системне API прокрутки; на iOS 17 — через GeometryReader.
    @ViewBuilder
    func onListScroll(_ action: @escaping (CGFloat) -> Void) -> some View {

        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: CGFloat.self) { geometry in
                -(geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, offset in
                action(offset)
            }
        } else {
            self.onPreferenceChange(AppointmentListOffsetKey.self) { offset in
                action(offset)
            }
        }
    }

    // Чи гортає список саме палець (а не анімація чи пружинення). Є лише з iOS 18
    @ViewBuilder
    func onUserScrollingChange(_ action: @escaping (Bool) -> Void) -> some View {

        if #available(iOS 18.0, *) {
            self.onScrollPhaseChange { _, phase in
                action(phase == .interacting)
            }
        } else {
            self
        }
    }
}
