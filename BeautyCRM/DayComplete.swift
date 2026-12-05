//
//  DayComplete.swift
//  BeautyCRM
//
//  Підсумок дня для картки «День завершено» на Головній: скільки заробила, скільки клієнток,
//  скільки часу в роботі, що зробила; як іде тиждень; хто завтра перший і кому ще не нагадали.
//  Без SwiftUI — перевіряється тестами.
//

import Foundation


struct DayCompleteSummary {

    struct Done: Equatable {
        let id: UUID
        let services: String
        let clientFirstName: String
    }

    let earned: Decimal
    // Чайові за сьогодні — окремо від «зароблено»
    let tips: Decimal
    let clientCount: Int
    let workMinutes: Int
    let done: [Done]

    let weekCompleted: Int
    let weekEarned: Decimal

    let tomorrow: Date
    let tomorrowFirst: Appointment?
    let tomorrowCount: Int
    let tomorrowNotReminded: Int
}


enum DayComplete {

    // Сьогодні були записи (не скасовані) і жоден не лишився запланованим
    static func isComplete(appointments: [Appointment], now: Date = Date(), calendar: Calendar = .current) -> Bool {
        let today = appointments.filter {
            calendar.isDate($0.startDate, inSameDayAs: now)
                && $0.status != .cancelled && $0.status != .archived
        }
        return !today.isEmpty && today.allSatisfy { $0.status == .completed }
    }

    static func summary(
        appointments: [Appointment],
        now: Date = Date(),
        calendar: Calendar = AnalyticsEngine.calendar()
    ) -> DayCompleteSummary {

        let completedToday = appointments
            .filter { $0.status == .completed && calendar.isDate($0.startDate, inSameDayAs: now) }
            .sorted { $0.startDate < $1.startDate }

        let week = calendar.dateInterval(of: .weekOfYear, for: now)
        let weekCompleted = appointments.filter {
            $0.status == .completed && (week?.contains($0.startDate) ?? false)
        }

        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        let ofTomorrow = appointments
            .filter { $0.status == .active && calendar.isDate($0.startDate, inSameDayAs: tomorrow) }
            .sorted { $0.startDate < $1.startDate }

        return DayCompleteSummary(
            earned: completedToday.reduce(Decimal(0)) { $0 + ($1.netPrice ?? 0) },
            tips: completedToday.reduce(Decimal(0)) { $0 + ($1.tipAmount ?? 0) },
            clientCount: Set(completedToday.map(\.clientID)).count,
            workMinutes: completedToday.reduce(0) { $0 + $1.duration },
            done: completedToday.map {
                DayCompleteSummary.Done(
                    id: $0.id,
                    services: $0.services.map(\.serviceName).joined(separator: ", "),
                    clientFirstName: String($0.clientName.split(separator: " ").first ?? "")
                )
            },
            weekCompleted: weekCompleted.count,
            weekEarned: weekCompleted.reduce(Decimal(0)) { $0 + ($1.netPrice ?? 0) },
            tomorrow: tomorrow,
            tomorrowFirst: ofTomorrow.first,
            tomorrowCount: ofTomorrow.count,
            tomorrowNotReminded: ofTomorrow.filter { $0.clientReminderSentAt == nil }.count
        )
    }
}
