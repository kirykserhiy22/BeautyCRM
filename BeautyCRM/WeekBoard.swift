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
    // Ім'я для блоку в сітці («Олена»)
    let firstName: String
    let isCompleted: Bool
    // Заплановано, але клієнтці ще не надіслано нагадування
    let notReminded: Bool
}


// «Мій час» у дні: хвилини від 00:00 і нотатка
struct WeekMyTime: Identifiable, Equatable {
    let id: UUID
    let startMinute: Int
    let endMinute: Int
    let note: String
}


struct WeekDay: Identifiable, Equatable {
    let day: Date
    let segments: [WeekSegment]
    let isDayOff: Bool
    var myTime: [WeekMyTime] = []
    var id: Date { day }

    // Зайнятий час дня: записи й «Мій час» — для вільних проміжків
    var busy: [(start: Int, end: Int)] {
        segments.map { ($0.startMinute, $0.endMinute) } + myTime.map { ($0.startMinute, $0.endMinute) }
    }
}


enum WeekBoard {

    // Тиждень (з понеділка), що містить `reference`
    static func days(
        appointments: [Appointment],
        dayOffKeys: Set<String>,
        myTime: [MyTimeBlock] = [],
        reference: Date,
        now: Date = Date(),
        calendar: Calendar = AnalyticsEngine.calendar()
    ) -> [WeekDay] {

        guard let week = calendar.dateInterval(of: .weekOfYear, for: reference) else {
            return []
        }
        return days(appointments: appointments, dayOffKeys: dayOffKeys, myTime: myTime, from: week.start, now: now, calendar: calendar)
    }

    // `count` днів поспіль від `start` (міні-тиждень на Головній починається з сьогодні)
    static func days(
        appointments: [Appointment],
        dayOffKeys: Set<String>,
        myTime: [MyTimeBlock] = [],
        from start: Date,
        count: Int = 7,
        now: Date = Date(),
        calendar: Calendar = AnalyticsEngine.calendar()
    ) -> [WeekDay] {

        let first = calendar.startOfDay(for: start)
        let visible = appointments.filter { $0.status == .active || $0.status == .completed }

        return (0..<count).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: first),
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
                        firstName: String(appointment.clientName.split(separator: " ").first ?? ""),
                        isCompleted: appointment.status == .completed,
                        notReminded: appointment.status == .active
                            && appointment.clientReminderSentAt == nil
                            && appointment.endDate > now
                    )
                }
            let blocks = myTime
                .filter { $0.deletedAt == nil && $0.start < next && $0.end > day }
                .sorted { $0.start < $1.start }
                .map { block -> WeekMyTime in
                    let startMinute = max(0, Int(block.start.timeIntervalSince(day) / 60))
                    let endMinute = min(24 * 60, Int(block.end.timeIntervalSince(day) / 60))
                    return WeekMyTime(id: block.id, startMinute: startMinute, endMinute: endMinute, note: block.note)
                }
            return WeekDay(
                day: day,
                segments: segments,
                isDayOff: dayOffKeys.contains(DayOff.key(for: day, calendar: calendar)),
                myTime: blocks
            )
        }
    }

    // Рамка годин: робочі/рамка графіка, розширена до записів тижня (цілі години)
    static func hourRange(days: [WeekDay], workingHours: DayTimeScale) -> ClosedRange<Int> {
        let starts = days.flatMap(\.busy).map(\.start)
        let ends = days.flatMap(\.busy).map(\.end)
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

    // Вільний проміжок, куди торкнулись: від кінця попереднього запису (або початку рамки,
    // або «зараз» сьогодні) до початку наступного (або кінця рамки). Час запису майстер
    // виставляє у формі — тут лише показуємо, скільки вільно.
    // nil — місце зайняте, у минулому або вільно менше 15 хв.
    static func freeGap(
        atMinute minute: Int,
        day: WeekDay,
        hours: ClosedRange<Int>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> FreeGap? {

        let tapped = max(minute, hours.lowerBound * 60)
        guard tapped < hours.upperBound * 60,
              !day.busy.contains(where: { $0.start <= tapped && $0.end > tapped }) else {
            return nil
        }

        var lower = day.busy.map(\.end).filter { $0 <= tapped }.max() ?? hours.lowerBound * 60
        lower = max(lower, hours.lowerBound * 60)
        let upper = min(
            day.busy.map(\.start).filter { $0 > tapped }.min() ?? hours.upperBound * 60,
            hours.upperBound * 60
        )

        let dayStart = calendar.startOfDay(for: day.day)
        if calendar.isDate(day.day, inSameDayAs: now) {
            let parts = calendar.dateComponents([.hour, .minute], from: now)
            let nowMinute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            lower = max(lower, Int((Double(nowMinute) / 15).rounded(.up)) * 15)
        } else if dayStart < now {
            return nil
        }

        guard upper - lower >= 15 else { return nil }

        return FreeGap(day: dayStart, lower: lower, upper: upper)
    }

    // Вільні віконця для Головної: проміжки від `minimumMinutes` у робочих годинах,
    // без вихідних і минулого (сьогодні — від «зараз»), по днях і за часом.
    static func freeWindows(
        days: [WeekDay],
        hours: ClosedRange<Int>,
        now: Date = Date(),
        minimumMinutes: Int = 60,
        calendar: Calendar = .current
    ) -> [FreeGap] {

        let dayEnd = hours.upperBound * 60

        return days.filter { !$0.isDayOff }.flatMap { day -> [FreeGap] in
            let dayStart = calendar.startOfDay(for: day.day)
            var cursor = hours.lowerBound * 60

            if calendar.isDate(day.day, inSameDayAs: now) {
                let parts = calendar.dateComponents([.hour, .minute], from: now)
                let nowMinute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                cursor = max(cursor, Int((Double(nowMinute) / 15).rounded(.up)) * 15)
            } else if dayStart < now {
                return []
            }

            var result: [FreeGap] = []
            for busy in day.busy.sorted(by: { $0.start < $1.start }) {
                let upper = min(busy.start, dayEnd)
                if upper - cursor >= minimumMinutes {
                    result.append(FreeGap(day: dayStart, lower: cursor, upper: upper))
                }
                cursor = max(cursor, busy.end)
            }
            if dayEnd - cursor >= minimumMinutes {
                result.append(FreeGap(day: dayStart, lower: cursor, upper: dayEnd))
            }
            return result
        }
    }

    // Підсумок тижня під сіткою: що вже виконано і що попереду. Вільний час рахуємо
    // лише з сьогоднішнього дня (сьогодні — від «зараз») і в робочих годинах.
    static func summary(
        days: [WeekDay],
        workingHours: DayTimeScale,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> WeekSummary {
        let today = calendar.startOfDay(for: now)
        let ahead = days.filter { calendar.startOfDay(for: $0.day) >= today }
        let workAhead = ahead.filter { !$0.isDayOff }
        let hours = (workingHours.startMinute / 60)...max(Int((Double(workingHours.endMinute) / 60).rounded(.up)), workingHours.startMinute / 60 + 1)
        let windows = freeWindows(days: workAhead, hours: hours, now: now, minimumMinutes: 1, calendar: calendar)
        let free = windows.reduce(0) { sum, window in
            sum + max(0, min(window.upper, workingHours.endMinute) - max(window.lower, workingHours.startMinute))
        }
        let segments = days.flatMap(\.segments)
        return WeekSummary(
            completedCount: segments.filter(\.isCompleted).count,
            plannedCount: segments.filter { !$0.isCompleted }.count,
            freeMinutes: free,
            workingDaysAhead: workAhead.count,
            daysOff: days.filter(\.isDayOff).count,
            hasPast: days.contains { calendar.startOfDay(for: $0.day) < today }
        )
    }

    // Межі, до яких можна розтягнути «+»: від кінця попереднього запису (або початку рамки,
    // або «зараз» сьогодні) до початку наступного (або кінця рамки). Хвилини від 00:00.
    static func slotBounds(
        startMinute: Int,
        day: WeekDay,
        hours: ClosedRange<Int>,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ClosedRange<Int> {
        var lower = day.busy.map(\.end).filter { $0 <= startMinute }.max() ?? hours.lowerBound * 60
        lower = max(lower, hours.lowerBound * 60)
        if calendar.isDate(day.day, inSameDayAs: now) {
            let parts = calendar.dateComponents([.hour, .minute], from: now)
            let nowMinute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            lower = max(lower, Int((Double(nowMinute) / 15).rounded(.up)) * 15)
        }
        let upper = day.busy.map(\.start).filter { $0 > startMinute }.min() ?? hours.upperBound * 60
        return min(lower, startMinute)...max(upper, startMinute + 15)
    }

    // Новий проміжок після перетягування: униз — подовжуємо кінець, угору — раніший початок.
    // Крок 15 хв, щонайменше 15 хв, у межах `bounds`.
    static func stretched(
        start: Int,
        minutes: Int,
        dragMinutes: Int,
        bounds: ClosedRange<Int>
    ) -> (start: Int, minutes: Int) {
        let step = 15
        let delta = Int((Double(dragMinutes) / Double(step)).rounded()) * step
        if delta >= 0 {
            let end = min(start + minutes + delta, bounds.upperBound)
            return (start, max(end - start, step))
        } else {
            let newStart = max(start + delta, bounds.lowerBound)
            return (newStart, start + minutes - newStart)
        }
    }

    // Дві ручки, як у «Календарі» iPhone: верхня рухає лише початок, нижня — лише кінець,
    // тяга за середину пересуває весь проміжок. Крок 15 хв, щонайменше 15 хв, у межах `bounds`.
    static func resized(
        start: Int,
        minutes: Int,
        topDelta: Int,
        bottomDelta: Int,
        moveDelta: Int,
        bounds: ClosedRange<Int>
    ) -> (start: Int, minutes: Int) {
        func step(_ value: Int) -> Int { Int((Double(value) / 15).rounded()) * 15 }
        var newStart = start
        var newEnd = start + minutes
        if moveDelta != 0 {
            let shift = min(max(step(moveDelta), bounds.lowerBound - start), bounds.upperBound - newEnd)
            newStart += shift
            newEnd += shift
        }
        newStart = min(max(newStart + step(topDelta), bounds.lowerBound), newEnd - 15)
        newEnd = max(min(newEnd + step(bottomDelta), bounds.upperBound), newStart + 15)
        return (newStart, newEnd - newStart)
    }
}


struct WeekSummary: Equatable {
    let completedCount: Int
    let plannedCount: Int
    let freeMinutes: Int
    let workingDaysAhead: Int
    let daysOff: Int
    // Тиждень уже (частково) минув — показуємо «виконано / зароблено»
    let hasPast: Bool
}


// Вільний проміжок між записами (хвилини від 00:00)
struct FreeGap: Hashable {
    let day: Date
    let lower: Int
    let upper: Int

    var length: Int { upper - lower }

    func date(minute: Int, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .minute, value: minute, to: day) ?? day
    }
}


extension WeekDay {
    // Частка зайнятого часу в рамці годин: 0…1 — від неї залежить колір свічки
    func load(hours: ClosedRange<Int>) -> Double {
        let total = Double((hours.upperBound - hours.lowerBound) * 60)
        guard total > 0 else { return 0 }
        let busy = segments.reduce(0) { $0 + max(0, $1.endMinute - $1.startMinute) }
        return min(Double(busy) / total, 1)
    }
}
