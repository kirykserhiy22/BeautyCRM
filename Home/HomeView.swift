//
//  Untitled.swift
//  BeautyCRM
//
//  Created by Serhii Kiryk on 03.05.26.
//

import SwiftUI
import SwiftData


struct HomeView: View {


    @Query private var appointments: [Appointment]

    @EnvironmentObject var appState: AppState
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }
    @State private var selectedAppointment: Appointment?
    @StateObject private var moves = TimelineMoveModel()
    @Environment(\.modelContext) private var context

    @Query private var profiles: [UserProfile]
    @Query(filter: #Predicate<MyTimeBlock> { $0.deletedAt == nil })
    private var myTimeBlocks: [MyTimeBlock]
    private var userMyTime: [MyTimeBlock] {
        myTimeBlocks.filter { $0.userID == appState.session.userID }
    }
    @Query(filter: #Predicate<DayOff> { $0.deletedAt == nil })
    private var dayOffs: [DayOff]
    @Query(filter: #Predicate<Client> { $0.deletedAt == nil })
    private var clients: [Client]

    private var userAppointments: [Appointment] {

        guard let userID = appState.session.userID else {
            return []
        }

        return appointments.filter {
            $0.userID == userID
        }
    }



    private var rescheduleWaiting: [Appointment] {
        RescheduleQueue.waiting(userAppointments, activeClientIDs: Set(clients.map(\.id)))
    }

    var body: some View {

        NavigationStack {

            ScrollView {

                VStack(
                    alignment: .leading,
                    spacing: 20
                ) {

                    HomeHeaderView(
                        totalToday: todayAppointments.count,
                        completedToday: completedToday
                    )

                    // Раз на 30 секунд оновлює «через 40 хв» і стан запису
                    TimelineView(.periodic(from: .now, by: 30)) { _ in

                        VStack(alignment: .leading, spacing: 12) {

                            // Усі сьогоднішні записи завершені — підсумок дня (якщо зараз не йде запис).
                            // Незавершений старий запис — нагадуванням під ним
                            if DayComplete.isComplete(appointments: userAppointments),
                               dashboardAppointment.map({ !($0.startDate <= Date() && $0.endDate >= Date()) }) ?? true {

                                DayCompleteCard(summary: DayComplete.summary(appointments: userAppointments))

                                if let dashboardAppointment, dashboardAppointment.endDate < Date() {
                                    dashboardCard(dashboardAppointment)
                                }

                            } else if let dashboardAppointment {

                                dashboardCard(dashboardAppointment)

                            } else if !todayAppointments.isEmpty && remainingToday == 0 {

                                // Сьогодні записи були, і всі вже завершені
                                DashboardMessageCard(
                                    title: "home.dayComplete",
                                    message: "home.allDoneToday"
                                )

                            } else {

                                DashboardMessageCard(message: "home.noPlanned")
                            }

                            // Скасовані «Перенести пізніше» — записати першими
                            if !rescheduleWaiting.isEmpty {
                                RescheduleBanner(count: rescheduleWaiting.count)
                            }

                            // Де вільно цього й наступного тижня; повна сітка — у Календарі
                            FreeWindowsCard(
                                appointments: userAppointments,
                                dayOffKeys: Set(dayOffs.filter { $0.userID == appState.session.userID }.map(\.dayKey)),
                                myTime: userMyTime,
                                workingHours: .workingHours(
                                    profiles.first { $0.authUserID == appState.session.userID }
                                )
                            )

                            QuickActionsSection()

                            // Усі записи: знайти старий запис, виправити суму чи оформити повернення
                            NavigationLink {
                                AppointmentHistoryView()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "list.bullet.rectangle")
                                        .foregroundColor(colors.accent)
                                    Text(localization.localizedString(for: "history.title"))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundColor(colors.textPrimary)
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.bold())
                                        .foregroundColor(colors.textSecondary)
                                }
                                .padding()
                                .background(RoundedRectangle(cornerRadius: 16).fill(colors.card))
                            }
                            .accessibilityIdentifier("home.history")

                            // Ритм місяця: наскільки заповнений кожен день
                            MonthRhythmCard(
                                appointments: userAppointments,
                                dayOffKeys: Set(dayOffs.filter { $0.userID == appState.session.userID }.map(\.dayKey)),
                                myTime: userMyTime,
                                workingHours: .workingHours(
                                    profiles.first { $0.authUserID == appState.session.userID }
                                )
                            )
                        }
                    }

                }
                .padding()
            }
            .background(colors.background.ignoresSafeArea())
            .timelineNotice(moves, existing: userAppointments)
            .sheet(item: $selectedAppointment) { appointment in
                AppointmentDetailScreen(appointment: appointment)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .onAppear(perform: openRequestedAppointment)
            .onChange(of: appState.openAppointmentID) {
                openRequestedAppointment()
            }
        }
    }

    // Тап по нагадуванню: відкрити запис, про який воно
    private func openRequestedAppointment() {
        guard let id = appState.openAppointmentID else {
            return
        }
        appState.openAppointmentID = nil
        if let appointment = userAppointments.first(where: { $0.id == id }) {
            selectedAppointment = appointment
        }
    }
}






// MARK: - APPOINTMENT LOGIC

private extension HomeView {


    var todayAppointments: [Appointment] {

        userAppointments.filter {

            Calendar.current.isDateInToday(
                $0.startDate
            )
            &&
            $0.status != .cancelled
            &&
            $0.status != .archived
        }
        .sorted {
            $0.startDate < $1.startDate
        }
    }



    var completedToday: Int {

        todayAppointments.filter {

            $0.status == .completed

        }
        .count
    }



    var remainingToday: Int {

        todayAppointments.filter {

            $0.status == .active

        }
        .count
    }




    func dashboardCard(_ appointment: Appointment) -> some View {
        DashboardAppointmentCard(
            appointment: appointment,
            title: dashboardTitle,
            services: servicesText(appointment),
            timeText: cardTimeText(appointment),
            statusText: statusText(appointment),
            statusColor: dashboardColor,
            phoneURL: phoneURL(appointment)
        )
    }

    var dashboardAppointment: Appointment? {

        let now = Date()


        let active = userAppointments.filter {

            $0.status == .active

        }



        // 1. запис зараз триває

        if let current = active.first(where: {

            $0.startDate <= now &&
            $0.endDate >= now

        }) {

            return current
        }



        // 2. запис закінчився, але не завершений

        if let unfinished = active
            .filter({

                $0.endDate < now

            })
            .sorted(by: {

                $0.endDate > $1.endDate

            })
            .first {

            return unfinished
        }



        // 3. наступний запис

        return active
            .filter({

                $0.startDate > now

            })
            .sorted {

                $0.startDate < $1.startDate

            }
            .first
    }



    var dashboardTitle: String {

        guard let appointment = dashboardAppointment
        else {
            return ""
        }


        let now = Date()


        if appointment.startDate <= now &&
            appointment.endDate >= now {

            return "home.currentAppointment"
        }


        if appointment.endDate < now {

            return "home.needsCompletion"
        }


        return "home.nextAppointment"
    }




    func statusText(_ appointment: Appointment) -> String {

        let now = Date()

        if appointment.endDate < now {
            return localization.localizedString(for: "home.waitingForCompletion")
        }

        if appointment.startDate <= now {
            let left = String(
                format: localization.localizedString(for: "home.endsIn"),
                locale: localization.locale,
                duration(HomeTiming.minutes(from: now, to: appointment.endDate))
            )
            return "\(localization.localizedString(for: "home.inProgress")) · \(left)"
        }

        switch HomeTiming.countdown(from: now, to: appointment.startDate) {

        case .minutes(let minutes):
            return String(
                format: localization.localizedString(for: "home.startsIn"),
                locale: localization.locale,
                duration(minutes)
            )

        case .hours(let hours, let minutes):
            return String(
                format: localization.localizedString(for: "home.startsIn"),
                locale: localization.locale,
                duration(hours * 60 + minutes)
            )

        case .otherDay:
            return dateText(appointment)
        }
    }


    func duration(_ minutes: Int) -> String {
        DurationText.text(minutes, locale: localization.locale, localized: localization.localizedString(for:))
    }


    // Незавершений запис за минулий день не має виглядати сьогоднішнім
    func cardTimeText(_ appointment: Appointment) -> String {

        guard appointment.endDate < Date(),
              !Calendar.current.isDateInToday(appointment.startDate)
        else {
            return timeText(appointment)
        }

        let date = AppFormatting.date(appointment.startDate, locale: localization.locale, format: .medium)

        return "\(date) · \(timeText(appointment))"
    }


    func phoneURL(_ appointment: Appointment) -> URL? {
        clients
            .first { $0.id == appointment.clientID }?
            .phone
            .flatMap { ContactLinks.phone($0) }
    }


    var scheduleSection: some View {

        VStack(alignment: .leading, spacing: 10) {

            Text("home.schedule")
                .font(.headline)
                .foregroundColor(colors.textPrimary)

            DayTimelineView(
                day: Date(),
                appointments: todayAppointments,
                workingHours: .workingHours(
                    profiles.first { $0.authUserID == appState.session.userID }
                ),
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


    var dashboardColor: Color {

        guard let appointment = dashboardAppointment
        else {
            return colors.textSecondary
        }


        let now = Date()


        if appointment.endDate < now {

            return colors.warning
        }


        if appointment.startDate <= now {

            return colors.success
        }


        return colors.accent
    }






    func servicesText(
        _ appointment: Appointment
    ) -> String {


        appointment.services
            .map {

                $0.serviceName

            }
            .joined(separator: " • ")
    }




    func dateText(_ appointment: Appointment) -> String {
        let calendar = Calendar.current
        let date = appointment.startDate

        if calendar.isDateInToday(date) {
            return localization.localizedString(for: "home.dateToday")
        }

        if calendar.isDateInTomorrow(date) {
            return localization.localizedString(for: "home.dateTomorrow")
        }

        return AppFormatting.date(date, locale: localization.locale)
    }

    func timeText(
        _ appointment: Appointment
    ) -> String {


        "\(AppFormatting.clock(appointment.startDate)) – \(AppFormatting.clock(appointment.endDate))"
    }

}
