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

    func testFreeGap() {
        let now = F.date(2026, 11, 25, 12)
        let day = WeekDay(day: F.date(2026, 11, 26, 0), segments: [
            WeekSegment(id: UUID(), startMinute: 9 * 60, endMinute: 11 * 60, initials: "А", firstName: "А", isCompleted: false, notReminded: false),
            WeekSegment(id: UUID(), startMinute: 15 * 60 + 30, endMinute: 17 * 60, initials: "Б", firstName: "Б", isCompleted: false, notReminded: false)
        ], isDayOff: false)

        // Увесь проміжок 11:00–15:30
        let gap = WeekBoard.freeGap(atMinute: 13 * 60 + 10, day: day, hours: 8...20, now: now)
        XCTAssertEqual(gap?.lower, 11 * 60)
        XCTAssertEqual(gap?.upper, 15 * 60 + 30)
        XCTAssertEqual(gap?.length, 270)
        XCTAssertEqual(gap?.date(minute: 11 * 60), F.date(2026, 11, 26, 11))

        // Після останнього запису — до кінця рамки
        XCTAssertEqual(WeekBoard.freeGap(atMinute: 18 * 60, day: day, hours: 8...20, now: now)?.upper, 20 * 60)

        XCTAssertNil(WeekBoard.freeGap(atMinute: 10 * 60, day: day, hours: 8...20, now: now), "Зайнято")
        let past = WeekDay(day: F.date(2026, 11, 24, 0), segments: [], isDayOff: false)
        XCTAssertNil(WeekBoard.freeGap(atMinute: 13 * 60, day: past, hours: 8...20, now: now), "У минулому")

        // Сьогодні проміжок починається не раніше «зараз»
        let today = WeekDay(day: F.date(2026, 11, 25, 0), segments: [], isDayOff: false)
        XCTAssertEqual(WeekBoard.freeGap(atMinute: 9 * 60, day: today, hours: 8...20, now: now)?.lower, 12 * 60)
    }

    func testLoad() {
        let day = WeekDay(day: F.date(2026, 11, 26, 0), segments: [
            WeekSegment(id: UUID(), startMinute: 9 * 60, endMinute: 12 * 60, initials: "А", firstName: "А", isCompleted: false, notReminded: false)
        ], isDayOff: false)
        XCTAssertEqual(day.load(hours: 8...20), 0.25, accuracy: 0.001)
    }

    func testFreeWindows() {
        let now = F.date(2026, 11, 25, 12)
        let busy = WeekDay(day: F.date(2026, 11, 26, 0), segments: [
            WeekSegment(id: UUID(), startMinute: 9 * 60, endMinute: 11 * 60, initials: "А", firstName: "А", isCompleted: false, notReminded: false),
            WeekSegment(id: UUID(), startMinute: 11 * 60 + 30, endMinute: 17 * 60, initials: "Б", firstName: "Б", isCompleted: false, notReminded: false)
        ], isDayOff: false)
        let past = WeekDay(day: F.date(2026, 11, 24, 0), segments: [], isDayOff: false)
        let today = WeekDay(day: F.date(2026, 11, 25, 0), segments: [], isDayOff: false)
        let dayOff = WeekDay(day: F.date(2026, 11, 27, 0), segments: [], isDayOff: true)

        let windows = WeekBoard.freeWindows(days: [past, today, busy, dayOff], hours: 8...20, now: now)

        // Сьогодні від «зараз»; 8–9 (1 год) і 17–20; 11:00–11:30 замало; минуле й вихідний — ні
        XCTAssertEqual(windows.map { [$0.lower, $0.upper] }, [[12 * 60, 20 * 60], [8 * 60, 9 * 60], [17 * 60, 20 * 60]])
        XCTAssertEqual(windows.first?.day, F.date(2026, 11, 25, 0))
    }

    func testOutsideWorkingHours() {
        let hours = DayTimeScale(startMinute: 10 * 60, endMinute: 16 * 60 + 30, isFlexible: true)
        XCTAssertFalse(AppointmentEngine.isOutsideWorkingHours(start: F.date(2026, 12, 1, 10), duration: 60, workingHours: hours))
        XCTAssertTrue(AppointmentEngine.isOutsideWorkingHours(start: F.date(2026, 12, 1, 9), duration: 60, workingHours: hours), "Раніше")
        XCTAssertTrue(AppointmentEngine.isOutsideWorkingHours(start: F.date(2026, 12, 1, 16), duration: 60, workingHours: hours), "Кінець після 16:30")
        XCTAssertEqual(hours.rangeText, "10:00–16:30")
    }

    func testWeekSummary() {
        let hours = DayTimeScale(startMinute: 10 * 60, endMinute: 16 * 60, isFlexible: true)
        let now = F.date(2026, 12, 2, 8)
        let past = WeekDay(day: F.date(2026, 12, 1, 0), segments: [
            WeekSegment(id: UUID(), startMinute: 10 * 60, endMinute: 12 * 60, initials: "А", firstName: "А", isCompleted: true, notReminded: false)
        ], isDayOff: false)
        let today = WeekDay(day: F.date(2026, 12, 2, 0), segments: [
            WeekSegment(id: UUID(), startMinute: 9 * 60, endMinute: 12 * 60, initials: "Б", firstName: "Б", isCompleted: false, notReminded: false)
        ], isDayOff: false)
        let off = WeekDay(day: F.date(2026, 12, 3, 0), segments: [], isDayOff: true)

        let summary = WeekBoard.summary(days: [past, today, off], workingHours: hours, now: now)
        XCTAssertEqual(summary, WeekSummary(completedCount: 1, plannedCount: 1, freeMinutes: 4 * 60, workingDaysAhead: 1, daysOff: 1, hasPast: true),
                       "Вільно лише попереду і в робочих годинах: сьогодні 12–16")

        // Тиждень уже минув: нічого попереду
        let gone = WeekBoard.summary(days: [past], workingHours: hours, now: F.date(2026, 12, 9, 8))
        XCTAssertEqual(gone.workingDaysAhead, 0)
        XCTAssertEqual(gone.freeMinutes, 0)
        XCTAssertTrue(gone.hasPast)
    }
}
