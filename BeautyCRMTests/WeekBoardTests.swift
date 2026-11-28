import XCTest
@testable import BeautyCRM

@MainActor
final class WeekBoardTests: XCTestCase {

    private typealias F = AuditFixtures

    private func appt(_ name: String, _ start: Date, _ minutes: Int, _ status: AppointmentStatus = .active) -> Appointment {
        let a = Appointment(userID: F.userID, clientID: UUID(), clientName: name, startDate: start, duration: minutes)
        a.status = status
        return a
    }

    func testDaysSegmentsAndHours() {
        let now = F.date(2026, 11, 25, 12)     // середа
        let reminded = appt("Олена Коваль", F.date(2026, 11, 26, 10), 90)
        reminded.clientReminderSentAt = now
        let appointments = [
            appt("Сергій Кірик", F.date(2026, 11, 23, 9), 120, .completed),
            appt("Ірина", F.date(2026, 11, 23, 18), 240),                 // до 22:00 — рамка ширшає
            reminded,
            appt("Марина Шевчук", F.date(2026, 11, 27, 11), 60),
            appt("Скасована", F.date(2026, 11, 27, 13), 60, .cancelled),
            appt("Наступний тиждень", F.date(2026, 11, 30, 10), 60)
        ]
        let days = WeekBoard.days(appointments: appointments, dayOffKeys: [DayOff.key(for: F.date(2026, 11, 28, 12))],
                                  reference: now, now: now)

        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days[0].segments.map(\.initials), ["СК", "І"])
        XCTAssertEqual(days[0].segments[0].endMinute - days[0].segments[0].startMinute, 120)
        XCTAssertTrue(days[0].segments[0].isCompleted)
        XCTAssertFalse(days[3].segments[0].notReminded, "Нагадування надіслано")
        XCTAssertTrue(days[4].segments[0].notReminded)
        XCTAssertEqual(days[4].segments.count, 1, "Скасованих немає")
        XCTAssertTrue(days[5].isDayOff)

        let hours = WeekBoard.hourRange(days: days, workingHours: .defaultFlexibleWindow)
        XCTAssertEqual(hours, 8...22)
    }

    func testFreeSlot() {
        let now = F.date(2026, 11, 25, 12)
        let day = WeekDay(day: F.date(2026, 11, 26, 0), segments: [
            WeekSegment(id: UUID(), startMinute: 9 * 60, endMinute: 11 * 60, initials: "А", isCompleted: false, notReminded: false),
            WeekSegment(id: UUID(), startMinute: 15 * 60 + 30, endMinute: 17 * 60, initials: "Б", isCompleted: false, notReminded: false)
        ], isDayOff: false)

        let slot = WeekBoard.freeSlot(atMinute: 13 * 60 + 10, day: day, hours: 8...20, now: now)
        XCTAssertEqual(slot?.start, F.date(2026, 11, 26, 13))
        XCTAssertEqual(slot?.minutes, 60)

        XCTAssertEqual(WeekBoard.freeSlot(atMinute: 15 * 60 + 5, day: day, hours: 8...20, now: now)?.minutes, 30, "До наступного запису")
        XCTAssertNil(WeekBoard.freeSlot(atMinute: 10 * 60, day: day, hours: 8...20, now: now), "Зайнято")

        let past = WeekDay(day: F.date(2026, 11, 24, 0), segments: [], isDayOff: false)
        XCTAssertNil(WeekBoard.freeSlot(atMinute: 13 * 60, day: past, hours: 8...20, now: now), "У минулому")
    }
}

@MainActor
final class WeekSlotStretchTests: XCTestCase {

    private typealias F = AuditFixtures

    func testStretchWithinNeighbours() {
        let now = F.date(2026, 11, 25, 12)
        let day = WeekDay(day: F.date(2026, 11, 26, 0), segments: [
            WeekSegment(id: UUID(), startMinute: 9 * 60, endMinute: 11 * 60, initials: "А", isCompleted: false, notReminded: false),
            WeekSegment(id: UUID(), startMinute: 17 * 60, endMinute: 18 * 60, initials: "Б", isCompleted: false, notReminded: false)
        ], isDayOff: false)
        let bounds = WeekBoard.slotBounds(startMinute: 13 * 60, day: day, hours: 8...20, now: now)
        XCTAssertEqual(bounds, (11 * 60)...(17 * 60))

        // 13:00–14:00 → тягнемо вниз на 3 год → до 17:00 (не далі за наступний запис)
        let down = WeekBoard.stretched(start: 13 * 60, minutes: 60, dragMinutes: 200, bounds: bounds)
        XCTAssertEqual(down.start, 13 * 60)
        XCTAssertEqual(down.minutes, 4 * 60)

        // Угору на 45 хв → 12:15–14:00
        let up = WeekBoard.stretched(start: 13 * 60, minutes: 60, dragMinutes: -45, bounds: bounds)
        XCTAssertEqual(up.start, 12 * 60 + 15)
        XCTAssertEqual(up.minutes, 105)

        // Угору далеко — не раніше кінця попереднього запису
        XCTAssertEqual(WeekBoard.stretched(start: 13 * 60, minutes: 60, dragMinutes: -500, bounds: bounds).start, 11 * 60)

        // Сьогодні — не раніше «зараз» (12:00 → округлено до 12:00)
        let today = WeekDay(day: F.date(2026, 11, 25, 0), segments: [], isDayOff: false)
        XCTAssertEqual(WeekBoard.slotBounds(startMinute: 14 * 60, day: today, hours: 8...20, now: now).lowerBound, 12 * 60)
    }
}
