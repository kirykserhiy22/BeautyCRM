//
//  DayCompleteTests.swift
//  BeautyCRMTests
//

import XCTest
@testable import BeautyCRM

final class DayCompleteTests: XCTestCase {

    private typealias F = AuditFixtures

    private func appt(_ name: String, _ start: Date, _ minutes: Int, _ status: AppointmentStatus = .active,
                      paid: Decimal? = nil, client: UUID = UUID(), service: String? = nil) -> Appointment {
        let a = Appointment(userID: F.userID, clientID: client, clientName: name, startDate: start, duration: minutes)
        a.status = status
        a.finalPrice = paid
        if let service {
            a.services = [AppointmentServiceItem(serviceID: UUID(), serviceName: service, plannedPrice: 50)]
        }
        return a
    }

    func testSummary() {
        let now = F.date(2026, 11, 25, 20)   // середа ввечері
        let anna = UUID()
        let reminded = appt("Ольга", F.date(2026, 11, 26, 12), 60)
        reminded.clientReminderSentAt = now
        let all = [
            appt("Анна Коваль", F.date(2026, 11, 25, 10), 120, .completed, paid: 120, client: anna, service: "Фарбування"),
            appt("Анна Коваль", F.date(2026, 11, 25, 13), 60, .completed, paid: 40, client: anna, service: "Укладка"),
            appt("Катерина", F.date(2026, 11, 25, 15), 60, .completed, paid: 50),
            appt("Скасована", F.date(2026, 11, 25, 17), 60, .cancelled),
            appt("Понеділок", F.date(2026, 11, 23, 10), 60, .completed, paid: 30),
            appt("Олена Шевчук", F.date(2026, 11, 26, 10), 90),
            reminded
        ]

        XCTAssertTrue(DayComplete.isComplete(appointments: all, now: now))

        let summary = DayComplete.summary(appointments: all, now: now)
        XCTAssertEqual(summary.earned, 210)
        XCTAssertEqual(summary.clientCount, 2, "Анна двічі — одна клієнтка")
        XCTAssertEqual(summary.workMinutes, 240)
        XCTAssertEqual(summary.done.map(\.services), ["Фарбування", "Укладка", ""])
        XCTAssertEqual(summary.done.map(\.clientFirstName), ["Анна", "Анна", "Катерина"])
        XCTAssertEqual(summary.weekCompleted, 4)
        XCTAssertEqual(summary.weekEarned, 240)
        XCTAssertEqual(summary.tomorrowFirst?.clientName, "Олена Шевчук")
        XCTAssertEqual(summary.tomorrowCount, 2)
        XCTAssertEqual(summary.tomorrowNotReminded, 1)
    }

    func testNotCompleteWhileSomethingPlanned() {
        let now = F.date(2026, 11, 25, 12)
        XCTAssertFalse(DayComplete.isComplete(appointments: [
            appt("А", F.date(2026, 11, 25, 10), 60, .completed),
            appt("Б", F.date(2026, 11, 25, 14), 60)
        ], now: now))
        XCTAssertFalse(DayComplete.isComplete(appointments: [], now: now), "Без записів день не «завершено»")
    }
}
