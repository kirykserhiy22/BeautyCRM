//
//  MyTimeTests.swift
//  BeautyCRMTests
//
//  «Мій час»: попередження при записі, вільні віконця й «Ритм місяця» його не рахують вільним,
//  демо має кілька блоків без накладок із записами, знайомство показується один раз.
//

import XCTest
import SwiftData
@testable import BeautyCRM

@MainActor
final class MyTimeTests: XCTestCase {

    private typealias F = AuditFixtures

    private func block(_ start: Date, minutes: Int, note: String = "Особисті справи") -> MyTimeBlock {
        MyTimeBlock(userID: F.userID, start: start, end: start.addingTimeInterval(TimeInterval(minutes * 60)), note: note)
    }

    // MARK: - ENGINE

    func testConflictFindsOverlappingBlock() {
        let blocks = [
            block(F.date(2026, 12, 7, 14), minutes: 180, note: "Навчання"),   // 14:00–17:00
            block(F.date(2026, 12, 8, 10), minutes: 60)
        ]

        let hit = AppointmentEngine.myTimeConflict(start: F.date(2026, 12, 7, 16), duration: 60, blocks: blocks)
        XCTAssertEqual(hit?.note, "Навчання")

        // Запис закінчується рівно о 14:00 — не перетинається
        XCTAssertNil(AppointmentEngine.myTimeConflict(start: F.date(2026, 12, 7, 13), duration: 60, blocks: blocks))
        // Починається рівно о 17:00 — теж ні
        XCTAssertNil(AppointmentEngine.myTimeConflict(start: F.date(2026, 12, 7, 17), duration: 60, blocks: blocks))
        // Довгий запис, що накриває блок цілком
        XCTAssertNotNil(AppointmentEngine.myTimeConflict(start: F.date(2026, 12, 7, 12), duration: 360, blocks: blocks))
    }

    func testConflictIgnoresDeletedAndReturnsEarliest() {
        let deleted = block(F.date(2026, 12, 7, 10), minutes: 60, note: "Видалений")
        deleted.markDeleted()
        let later = block(F.date(2026, 12, 7, 11), minutes: 60, note: "Пізніший")
        let earlier = block(F.date(2026, 12, 7, 10), minutes: 90, note: "Раніший")

        XCTAssertEqual(
            AppointmentEngine.myTimeConflict(start: F.date(2026, 12, 7, 10), duration: 120, blocks: [deleted, later, earlier])?.note,
            "Раніший"
        )
        XCTAssertNil(AppointmentEngine.myTimeConflict(start: F.date(2026, 12, 7, 10), duration: 30, blocks: [deleted]))
    }

    func testSetTimeUpdatesDayKey() {
        let item = block(F.date(2026, 12, 7, 14), minutes: 60)
        XCTAssertEqual(item.dayKey, "2026-12-07")
        item.setTime(start: F.date(2026, 12, 9, 10), end: F.date(2026, 12, 9, 11))
        XCTAssertEqual(item.dayKey, "2026-12-09")
    }

    // MARK: - WEEK

    func testWeekDayCarriesMyTimeAndFreeWindowsSkipIt() {
        let now = F.date(2026, 12, 1, 8)    // вівторок, до початку дня
        let blocks = [block(F.date(2026, 12, 2, 12), minutes: 180)]   // середа 12:00–15:00
        let days = WeekBoard.days(appointments: [], dayOffKeys: [], myTime: blocks, from: F.date(2026, 12, 2, 0), count: 1, now: now)

        XCTAssertEqual(days[0].myTime.map(\.startMinute), [12 * 60])
        XCTAssertEqual(days[0].myTime.map(\.endMinute), [15 * 60])
        XCTAssertTrue(days[0].segments.isEmpty, "«Мій час» — не запис клієнтки")

        let windows = WeekBoard.freeWindows(days: days, hours: 9...19, now: now)
        XCTAssertEqual(windows.map(\.lower), [9 * 60, 15 * 60])
        XCTAssertEqual(windows.map(\.upper), [12 * 60, 19 * 60])

        // Тап по «Моєму часу» — це не вільний проміжок
        XCTAssertNil(WeekBoard.freeGap(atMinute: 13 * 60, day: days[0], hours: 9...19, now: now))
        XCTAssertEqual(WeekBoard.freeGap(atMinute: 16 * 60, day: days[0], hours: 9...19, now: now)?.lower, 15 * 60)

        // Вільний час тижня зменшився на 3 години
        let summary = WeekBoard.summary(days: days, workingHours: DayTimeScale(startMinute: 9 * 60, endMinute: 19 * 60), now: now)
        XCTAssertEqual(summary.freeMinutes, 7 * 60)
    }

    // MARK: - MONTH RHYTHM

    func testMonthRhythmCountsMyTimeSeparately() {
        let hours = DayTimeScale(startMinute: 9 * 60, endMinute: 19 * 60)
        let appointments = [F.appointment(start: F.date(2026, 12, 7, 10), minutes: 120, status: .active)]   // 10–12
        let blocks = [
            block(F.date(2026, 12, 7, 14), minutes: 180),    // 14–17
            block(F.date(2026, 12, 7, 16), minutes: 60),     // 16–17 — накладка, не двічі
            block(F.date(2026, 12, 7, 18), minutes: 120)     // 18–20: у робочих лише година
        ]
        let days = HomeInsights.monthLoad(
            appointments: appointments,
            dayOffKeys: [],
            myTime: blocks,
            workingHours: hours,
            month: F.date(2026, 12, 15, 12)
        )
        let seventh = days[6]

        XCTAssertEqual(seventh.bookedMinutes, 120, "Записи — без змін")
        XCTAssertEqual(seventh.myTimeMinutes, 240)
        XCTAssertEqual(seventh.freeMinutes, 600 - 120 - 240)
        XCTAssertEqual(HomeInsights.percent([seventh]), 20, "Заповненість рахує лише записи")
    }

    // MARK: - DEMO

    func testDemoYearHasMyTimeWithoutClientOverlap() {
        let calendar = Calendar.current
        let now = F.date(2026, 12, 1, 12)
        let plan = DemoYear.plan(content: DemoContent.forProfession(.nailArtist), profession: .nailArtist, now: now, calendar: calendar)

        XCTAssertGreaterThanOrEqual(plan.myTime.count, 3)
        XCTAssertTrue(plan.myTime.contains { $0.start > now }, "Є блоки попереду")

        let active = plan.visits.filter { $0.status != .cancelled }
        for block in plan.myTime {
            XCTAssertLessThan(block.start, block.end)
            for visit in active {
                let end = visit.start.addingTimeInterval(TimeInterval(visit.minutes * 60))
                XCTAssertFalse(visit.start < block.end && end > block.start, "Запис на «Мій час»: \(visit.start)")
            }
        }
    }

    // MARK: - INTRO

    func testFeatureIntroShownOnce() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "MyTimeTests.intro"))
        defaults.removePersistentDomain(forName: "MyTimeTests.intro")

        XCTAssertFalse(FeatureIntroStore.hasSeen(.myTime, defaults: defaults))
        FeatureIntroStore.markSeen(.myTime, defaults: defaults)
        XCTAssertTrue(FeatureIntroStore.hasSeen(.myTime, defaults: defaults))
    }

    func testIntroAndMyTimeTextsInAllLanguages() throws {
        let keys = ["myTime.title", "myTime.warning.message", "intro.gotIt"]
            + FeatureIntro.allCases.flatMap { [$0.titleKey, $0.subtitleKey] + $0.points.map(\.key) }
            + MyTimePreset.allCases.map(\.titleKey)
        let bundle = Bundle(for: MyTimeBlock.self)
        for language in ["uk", "en", "de", "pl", "cs"] {
            let path = try XCTUnwrap(bundle.path(forResource: language, ofType: "lproj"), language)
            let strings = try XCTUnwrap(NSDictionary(contentsOfFile: path + "/Localizable.strings") as? [String: String])
            for key in keys {
                XCTAssertNotNil(strings[key], "\(language): немає \(key)")
            }
        }
    }
}
