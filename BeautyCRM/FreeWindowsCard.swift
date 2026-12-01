//
//  FreeWindowsCard.swift
//  BeautyCRM
//
//  «Вільні віконця» на Головній: міні-тиждень кольором завантаження (тап — Календар на цьому дні)
//  і картки вільного часу на цей і наступний тиждень (тап — форма запису).
//  Повна тижнева сітка — у Календарі.
//

import SwiftUI


struct FreeWindowsCard: View {

    let appointments: [Appointment]
    let dayOffKeys: Set<String>
    var myTime: [MyTimeBlock] = []
    let workingHours: DayTimeScale

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var appState: AppState

    @State private var newAppointment: WindowBooking?
    @State private var createFirst = false
    // Міні-тиждень: 0 — сім днів від сьогодні, свайп — наступні/попередні сім
    @State private var page = 0

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private var calendar: Calendar {
        AnalyticsEngine.calendar()
    }

    // Лише робочі години: віконця поза ними майстру не потрібні
    private var hours: ClosedRange<Int> {
        WeekBoard.hourRange(days: [], workingHours: workingHours)
    }


    var body: some View {

        let now = Date()
        // Віконця на 14 днів від сьогодні
        let ahead = WeekBoard.days(appointments: appointments, dayOffKeys: dayOffKeys, myTime: myTime, from: now, count: 14, now: now, calendar: calendar)
        let windows = WeekBoard.freeWindows(days: ahead, hours: hours, now: now, calendar: calendar)
        let rolling = WeekBoard.days(
            appointments: appointments,
            dayOffKeys: dayOffKeys,
            myTime: myTime,
            from: calendar.date(byAdding: .day, value: page * 7, to: now) ?? now,
            now: now,
            calendar: calendar
        )

        VStack(alignment: .leading, spacing: 14) {

            HStack {
                Text(localization.localizedString(for: "home.windows.title"))
                    .font(.headline)
                    .foregroundColor(colors.textPrimary)
                Spacer()
                // Який місяць зараз видно в міні-тижні (свайп — інші дні)
                Text(monthTitle(rolling))
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(colors.accent)
            }

            miniWeek(rolling)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 20).onEnded { value in
                        guard abs(value.translation.width) > abs(value.translation.height) else { return }
                        withAnimation(.easeOut(duration: 0.2)) {
                            page += value.translation.width < 0 ? 1 : -1
                        }
                    }
                )

            if appointments.isEmpty {
                emptyState
            } else if windows.isEmpty {
                Text(localization.localizedString(for: "home.windows.none"))
                    .font(.subheadline)
                    .foregroundColor(colors.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(windows.prefix(12)), id: \.self) { window in
                            windowCard(window)
                        }
                    }
                }
            }
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 18).fill(colors.card))
        .accessibilityIdentifier("home.windows")
        .sheet(item: $newAppointment) { item in
            AppointmentFormView(initialDate: item.date, initialDuration: item.minutes)
        }
        .sheet(isPresented: $createFirst) {
            AppointmentFormView()
        }
    }


    // MARK: - MINI WEEK

    private func miniWeek(_ days: [WeekDay]) -> some View {
        HStack(spacing: 6) {
            ForEach(days) { day in
                let isToday = calendar.isDateInToday(day.day)
                Button {
                    openCalendar(on: day.day)
                } label: {
                    VStack(spacing: 4) {
                        Text(AppFormatting.template("EEEEE", day.day, locale: localization.locale))
                            .font(.caption2)
                            .foregroundColor(colors.textSecondary)
                        Capsule(style: .continuous)
                            .fill(WeekPalette.candle(load: day.load(hours: hours)))
                            .opacity(day.isDayOff ? 0.3 : 1)
                            .frame(height: 40)
                            .overlay(
                                Capsule(style: .continuous)
                                    .inset(by: -3)
                                    .stroke(isToday ? colors.accent : Color.clear, lineWidth: 2.5)
                            )
                        Text("\(calendar.component(.day, from: day.day))")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(isToday ? colors.accent : colors.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
    }


    // MARK: - WINDOWS

    private func windowCard(_ window: FreeGap) -> some View {
        let wholeDay = window.lower == hours.lowerBound * 60 && window.upper == hours.upperBound * 60
        let range = wholeDay
            ? localization.localizedString(for: "home.windows.wholeDay")
            : AppFormatting.clock(window.date(minute: window.lower, calendar: calendar)) + "–"
                + AppFormatting.clock(window.date(minute: window.upper, calendar: calendar))

        return Button {
            newAppointment = WindowBooking(
                date: window.date(minute: window.lower, calendar: calendar),
                minutes: min(60, window.length)
            )
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(dayTitle(window.day))
                    .font(.caption)
                    .foregroundColor(colors.textSecondary)
                Text(range)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(colors.textPrimary)
                Text(DurationText.text(window.length, locale: localization.locale, localized: localization.localizedString(for:)))
                    .font(.caption)
                    .foregroundColor(colors.accent)
            }
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minWidth: 96, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14).fill(colors.cardSecondary))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.window")
    }

    private func monthTitle(_ days: [WeekDay]) -> String {
        let months = days.map { day -> String in
            let month = AppFormatting.template("LLLL", day.day, locale: localization.locale)
            return month.prefix(1).uppercased() + month.dropFirst()
        }
        var unique: [String] = []
        for month in months where !unique.contains(month) { unique.append(month) }
        return unique.joined(separator: " – ")
    }

    private func dayTitle(_ day: Date) -> String {
        if calendar.isDateInToday(day) {
            return localization.localizedString(for: "home.dateToday")
        }
        if calendar.isDateInTomorrow(day) {
            return localization.localizedString(for: "clients.when.tomorrow")
        }
        return AppFormatting.template("EEEd", day, locale: localization.locale)
    }

    // Новий майстер без записів: пояснюємо, що тут буде
    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(localization.localizedString(for: "home.windows.emptyText"))
                .font(.subheadline)
                .foregroundColor(colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                createFirst = true
            } label: {
                Label(localization.localizedString(for: "appointment.createButton"), systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(colors.buttonPrimary))
            }
        }
    }

    private func openCalendar(on day: Date) {
        appState.openCalendarAsWeek = true
        appState.openCalendarDay = day
    }
}


private struct WindowBooking: Identifiable {
    let date: Date
    let minutes: Int
    var id: Date { date }
}

