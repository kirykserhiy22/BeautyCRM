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

        // 11:00–15:30 (4,5 год): година від місця дотику
        let gap = WeekBoard.freeGap(atMinute: 13 * 60 + 10, day: day, hours: 8...20, now: now)
        XCTAssertEqual(gap?.lower, 11 * 60)
        XCTAssertEqual(gap?.upper, 15 * 60 + 30)
        XCTAssertEqual(gap?.start, 13 * 60)
        XCTAssertEqual(gap?.minutes, 60)
        XCTAssertEqual(gap?.date(minute: 13 * 60), F.date(2026, 11, 26, 13))

        // Кнопки: 2 год від 13:00 не влазить до 15:30 — зсуваємо початок; «весь» — від 11:00
        XCTAssertEqual(gap?.with(minutes: 120).start, 13 * 60)
        XCTAssertEqual(gap?.with(minutes: 120).minutes, 120)
        let late = WeekBoard.freeGap(atMinute: 15 * 60 + 5, day: day, hours: 8...20, now: now)
        XCTAssertEqual(late?.with(minutes: 120).start, 13 * 60 + 30, "Кінець — на початку наступного запису")
        XCTAssertEqual(gap?.whole.start, 11 * 60)
        XCTAssertEqual(gap?.whole.minutes, 270)
        XCTAssertEqual(gap?.durationOptions, [30, 60, 90, 120])

        // 8:00–9:00 (до 2 год) — одразу весь проміжок
        let morning = WeekBoard.freeGap(atMinute: 8 * 60 + 20, day: day, hours: 8...20, now: now)
        XCTAssertEqual(morning?.start, 8 * 60)
        XCTAssertEqual(morning?.minutes, 60)
        XCTAssertEqual(morning?.isWhole, true)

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
}
