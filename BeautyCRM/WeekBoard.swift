//
//  WeekBoard.swift
//  BeautyCRM
//
//  Розрахунки тижневого блоку на Головній: 7 днів-«свічок», сегменти записів,
//  рамка годин (робочі або 8–20 при вільному графіку, ширше, якщо записи виходять за неї)
//  і час для «+» на порожньому місці. Без SwiftUI — перевіряється тестами.
//

import Foundation


struct WeekSegment: Identifiable, Equatable {
    let id: UUID
    let startMinute: Int
    let endMinute: Int
    let initials: String
    let isCompleted: Bool
    // Заплановано, але клієнтці ще не надіслано нагадування
    let notReminded: Bool
}


struct WeekDay: Identifiable, Equatable {
    let day: Date
    let segments: [WeekSegment]
    let isDayOff: Bool
    var id: Date { day }
}


enum WeekBoard {

    // Тиждень (з понеділка), що містить `reference`
    static func days(
        appointments: [Appointment],
        dayOffKeys: Set<String>,
        reference: Date,
        now: Date = Date(),
        calendar: Calendar = AnalyticsEngine.calendar()
    ) -> [WeekDay] {

        guard let week = calendar.dateInterval(of: .weekOfYear, for: reference) else {
            return []
        }

        let visible = appointments.filter { $0.status == .active || $0.status == .completed }

        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: week.start),
                  let next = calendar.date(byAdding: .day, value: 1, to: day) else {
                return nil
            }
            let segments = visible
                .filter { $0.startDate >= day && $0.startDate < next }
                .sorted { $0.startDate < $1.startDate }
                .map { appointment -> WeekSegment in
                    let start = calendar.dateComponents([.hour, .minute], from: appointment.startDate)
                    let startMinute = (start.hour ?? 0) * 60 + (start.minute ?? 0)
                    return WeekSegment(
                        id: appointment.id,
                        startMinute: startMinute,
                        endMinute: min(startMinute + appointment.duration, 24 * 60),
                        initials: initials(appointment.clientName),
                        isCompleted: appointment.status == .completed,
                        notReminded: appointment.status == .active
                            && appointment.clientReminderSentAt == nil
                            && appointment.endDate > now
                    )
                }
            return WeekDay(day: day, segments: segments, isDayOff: dayOffKeys.contains(DayOff.key(for: day, calendar: calendar)))
        }
    }

    // Рамка годин: робочі/рамка графіка, розширена до записів тижня (цілі години)
    static func hourRange(days: [WeekDay], workingHours: DayTimeScale) -> ClosedRange<Int> {
        let starts = days.flatMap(\.segments).map(\.startMinute)
        let ends = days.flatMap(\.segments).map(\.endMinute)
        let lower = min(workingHours.startMinute, starts.min() ?? workingHours.startMinute) / 60
        let upperMinute = max(workingHours.endMinute, ends.max() ?? workingHours.endMinute)
        let upper = min(Int((Double(upperMinute) / 60).rounded(.up)), 24)
        return lower...max(upper, lower + 1)
    }

    // «СК» з «Сергій Кірик», «О» з «Олена»
    static func initials(_ name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }

    // Час для «+»: округлено до 30 хв, не в минулому, тривалість до 60 хв і не залазить на наступний запис.
    // nil — місце зайняте, у минулому або вільного часу менше 15 хв.
    static func freeSlot(
        atMinute minute: Int,
        day: WeekDay,
        hours: ClosedRange<Int>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> (start: Date, minutes: Int)? {

        let rounded = (minute / 30) * 30
        let start = max(rounded, hours.lowerBound * 60)
        let dayEnd = hours.upperBound * 60

        guard start < dayEnd,
              !day.segments.contains(where: { $0.startMinute <= start && $0.endMinute > start }) else {
            return nil
        }

        let nextStart = day.segments.map(\.startMinute).filter { $0 > start }.min() ?? dayEnd
        let minutes = min(60, nextStart - start)

        guard minutes >= 15,
              let date = calendar.date(byAdding: .minute, value: start, to: calendar.startOfDay(for: day.day)),
              date >= now else {
            return nil
        }

        return (date, minutes)
    }
}
