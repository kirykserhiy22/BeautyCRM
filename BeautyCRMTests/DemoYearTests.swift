//
//  DemoYearTests.swift
//  BeautyCRMTests
//
//  Демо-рік: покриття 12 місяців + 4 тижні, щонайменше 2 записи в кожен робочий день минулого,
//  вільні вікна, різні статуси, сезонність, детермінованість, приватність і повне видалення.
//

import XCTest
import SwiftData
@testable import BeautyCRM

@MainActor
final class DemoYearTests: XCTestCase {

    private let calendar = Calendar(identifier: .gregorian)
    private let now = DateComponents(calendar: Calendar(identifier: .gregorian), year: 2026, month: 11, day: 30, hour: 13).date!

    private func plan(_ profession: Profession = .hairStylist, now: Date? = nil) -> DemoYearPlan {
        DemoYear.plan(content: DemoContent.forProfession(profession), profession: profession, now: now ?? self.now, calendar: calendar)
    }

    private func offset(_ date: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
    }

    func testCoversYearAndFourWeeksAhead() {
        for profession in Profession.allCases {
            let plan = plan(profession)
            let offsets = plan.visits.map { offset($0.start) }
            XCTAssertLessThanOrEqual(offsets.min() ?? 0, -355, "\(profession)")
            XCTAssertGreaterThanOrEqual(offsets.max() ?? 0, 18, "\(profession)")
            XCTAssertTrue((60...120).contains(plan.clients.count), "\(profession): \(plan.clients.count)")
            XCTAssertGreaterThan(plan.dayOffs.count, 15, "\(profession): відпустки й окремі вихідні")
        }
    }

    func testEveryPastWorkingDayHasAtLeastTwoAndFreeWindows() {
        for profession in Profession.allCases {
            let plan = plan(profession)
            let offKeys = Set(plan.dayOffs.map { offset($0) })
            let byDay = Dictionary(grouping: plan.visits, by: { offset($0.start) })
            var roomyDays = 0
            var workDays = 0
            for day in -DemoYear.pastDays...0 {
                let date = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: now))!
                let weekday = calendar.component(.weekday, from: date)
                guard ![1, 7].contains(weekday), !offKeys.contains(day) else {
                    XCTAssertNil(byDay[day], "\(profession): запис у вихідний \(day)")
                    continue
                }
                workDays += 1
                let visits = byDay[day] ?? []
                XCTAssertGreaterThanOrEqual(visits.filter { $0.status != .cancelled }.count, 2, "\(profession): день \(day)")
                let minutes = visits.filter { $0.status != .cancelled }.reduce(0) { $0 + $1.minutes }
                XCTAssertLessThanOrEqual(minutes, DemoYear.dayCapacity)
                if minutes <= 6 * 60 { roomyDays += 1 }
            }
            // Не на 100 %: у кожен день ≥ 2 вільні години (≤ 8 год записів), а частина днів — легші, ≤ 6 год
            XCTAssertGreaterThan(Double(roomyDays) / Double(workDays), 0.25, "\(profession)")
            let average = Double(plan.visits.filter { offset($0.start) <= 0 }.count) / Double(workDays)
            XCTAssertGreaterThan(average, 2.4, "\(profession): у середньому записів на день")
        }
    }

    // У клієнток з фото «до/після» нотатки лише про фарбування з їхнього фото
    func testNotesMatchClientPhotos() {
        let pairs = DemoContent.forProfession(.hairStylist).workPairs
        let notes = plan().visits.filter { $0.client < pairs.count && $0.note != nil }
        XCTAssertFalse(notes.isEmpty)
        for visit in notes {
            XCTAssertEqual(visit.note, pairs[visit.client].caption)
        }
    }

    func testVisitsDoNotOverlap() {
        let byDay = Dictionary(grouping: plan(.nailArtist).visits.filter { $0.status != .cancelled }, by: { offset($0.start) })
        for visits in byDay.values {
            let sorted = visits.sorted { $0.start < $1.start }
            for (a, b) in zip(sorted, sorted.dropFirst()) {
                XCTAssertLessThanOrEqual(a.start.addingTimeInterval(Double(a.minutes) * 60), b.start)
            }
        }
    }

    func testStatusesRegularsNewAndLostClients() {
        let plan = plan(.lashBrowArtist)
        XCTAssertTrue(plan.visits.allSatisfy { $0.start.addingTimeInterval(Double($0.minutes) * 60) <= now || $0.status != .completed })
        XCTAssertGreaterThan(plan.visits.filter { $0.status == .cancelled }.count, 5)
        XCTAssertGreaterThanOrEqual(plan.visits.filter { $0.refund != nil }.count, 2)
        XCTAssertGreaterThan(plan.visits.filter { $0.status == .active && $0.start > now }.count, 20)

        let visitsByClient = Dictionary(grouping: plan.visits.filter { $0.status == .completed }, by: \.client)
        // Постійні: 6+ візитів за рік
        XCTAssertGreaterThan(visitsByClient.values.filter { $0.count >= 6 }.count, 30)
        // «Пропали»: останній візит понад 3 місяці тому, нічого не заплановано
        let upcoming = Set(plan.visits.filter { $0.status == .active }.map(\.client))
        let lost = visitsByClient.filter { client, visits in
            !upcoming.contains(client) && visits.allSatisfy { offset($0.start) < -90 } && visits.count >= 3
        }
        XCTAssertGreaterThanOrEqual(lost.count, 3)
        // Нові клієнтки в кожному з 12 місяців
        let months = Set(plan.clients.filter { $0.createdAt > calendar.date(byAdding: .day, value: -360, to: now)! }
            .map { calendar.component(.month, from: $0.createdAt) })
        XCTAssertEqual(months.count, 12)
    }

    func testPricesGrowAndSeasonality() {
        let plan = plan(.hairStylist)
        func average(_ visits: [DemoYearPlan.PlannedVisit]) -> Double {
            let prices = visits.flatMap(\.services).filter { $0.index == 0 }.map { NSDecimalNumber(decimal: $0.price).doubleValue }
            return prices.reduce(0, +) / Double(max(1, prices.count))
        }
        XCTAssertLessThan(average(plan.visits.filter { offset($0.start) < -300 }), average(plan.visits.filter { offset($0.start) > -30 }))

        func count(month: Int) -> Int {
            plan.visits.filter { calendar.component(.month, from: $0.start) == month && $0.status != .cancelled }.count
        }
        XCTAssertLessThan(count(month: 8), count(month: 12), "Грудень сильніший за серпень")
        XCTAssertLessThan(count(month: 8), count(month: 4), "Весна сильніша за серпень")
        XCTAssertLessThan(count(month: 8), count(month: 10), "Серпень — найслабший")
    }

    func testDeterministicAndFreshFromToday() {
        let first = plan(.nailArtist)
        let second = plan(.nailArtist)
        XCTAssertEqual(first.clients.map(\.name), second.clients.map(\.name))
        XCTAssertEqual(first.visits.map(\.start), second.visits.map(\.start))
        XCTAssertEqual(first.visits.map(\.status), second.visits.map(\.status))

        // Від сьогоднішньої дати: через пів року демо знову «навколо сьогодні»
        let later = calendar.date(byAdding: .month, value: 6, to: now)!
        let moved = plan(.nailArtist, now: later)
        XCTAssertTrue(moved.visits.contains { $0.status == .active && $0.start > later })
        XCTAssertTrue(moved.visits.contains { $0.status == .completed && $0.start > now })
    }

    func testPrivacyGeneratedClients() {
        for profession in Profession.allCases {
            let plan = plan(profession)
            XCTAssertEqual(Set(plan.clients.map(\.name)).count, plan.clients.count, "\(profession): імена не повторюються")
            XCTAssertEqual(Set(plan.clients.map(\.phone)).count, plan.clients.count)
            for client in plan.clients {
                XCTAssertTrue(client.phone.hasPrefix("+44 7700 900"), client.phone)
                XCTAssertEqual(client.phone.count, "+44 7700 900123".count, client.phone)
                XCTAssertFalse(client.name.contains("@") || client.name.contains("_"), client.name)
                XCTAssertEqual(client.name.split(separator: " ").count, 2, client.name)
            }
        }
    }

    func testLoadedYearHasNoSocialsAndClearRemovesEverything() throws {
        let container = try ModelContainer(
            for: UserProfile.self, Client.self, ClientPhoto.self, Appointment.self, AppointmentServiceItem.self, Service.self, DayOff.self, Expense.self, MyTimeBlock.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        defer { DemoStore.clear(userID: "demo-year-test") }

        let started = Date()
        let snapshot = DemoData.load(userID: "demo-year-test", profession: .hairStylist, context: context)
        let seconds = Date().timeIntervalSince(started)
        print("Demo year load: \(snapshot.appointments.count) appointments, \(snapshot.clients.count) clients, \(String(format: "%.2f", seconds)) s")

        let clients = try context.fetch(FetchDescriptor<Client>())
        XCTAssertEqual(clients.count, snapshot.clients.count)
        for client in clients {
            XCTAssertNil(client.instagram, client.name)
            XCTAssertNil(client.telegram, client.name)
            XCTAssertNil(client.whatsapp, client.name)
            XCTAssertNil(client.viber, client.name)
            XCTAssertNil(client.messenger, client.name)
            XCTAssertTrue(client.phone?.hasPrefix("+44 7700 900") ?? false, client.name)
        }
        let appointments = try context.fetch(FetchDescriptor<Appointment>())
        XCTAssertEqual(appointments.count, snapshot.appointments.count)
        XCTAssertTrue(appointments.contains { $0.refundAmount != nil })
        XCTAssertEqual(try context.fetch(FetchDescriptor<DayOff>()).count, snapshot.dayOffs.count)

        DemoData.clear(userID: "demo-year-test", context: context)
        XCTAssertTrue(try context.fetch(FetchDescriptor<Client>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<Appointment>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<AppointmentServiceItem>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<DayOff>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<Expense>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<ClientPhoto>()).isEmpty)
    }
}
