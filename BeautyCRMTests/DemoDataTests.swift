//
//  DemoDataTests.swift
//  BeautyCRMTests
//
//  Демо під кожну спеціалізацію; «Почати роботу» видаляє лише демо, справжні дані лишаються.
//

import XCTest
import SwiftData
@testable import BeautyCRM

@MainActor
final class DemoDataTests: XCTestCase {

    private func context() throws -> ModelContext {
        let container = try ModelContainer(
            for: UserProfile.self, Client.self, ClientPhoto.self, Appointment.self, AppointmentServiceItem.self, Service.self, DayOff.self, Expense.self, MyTimeBlock.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    override func tearDown() {
        DemoStore.clear(userID: "demo-test")
        super.tearDown()
    }

    func testEachProfessionHasItsOwnServices() {
        let hair = Set(DemoContent.forProfession(.hairStylist).services.map(\.name))
        let nails = Set(DemoContent.forProfession(.nailArtist).services.map(\.name))
        let lash = Set(DemoContent.forProfession(.lashBrowArtist).services.map(\.name))
        XCTAssertTrue(hair.isDisjoint(with: nails))
        XCTAssertTrue(nails.isDisjoint(with: lash))
        XCTAssertTrue(hair.isDisjoint(with: lash))
    }

    // Помилка в назві файлу не падає, а просто лишає клієнтку без фото — ловимо тут
    func testEveryDemoPhotoIsInTheApp() {
        for profession in Profession.allCases {
            let content = DemoContent.forProfession(profession)
            let files = content.workPairs.flatMap { [$0.before, $0.after] } + content.workSingles.map(\.file) + content.references
            for file in files {
                XCTAssertNotNil(Bundle.main.url(forResource: file, withExtension: "jpg"), file)
            }
        }
    }

    func testLoadAndClearKeepsRealData() throws {
        let context = try context()
        let real = Client(userID: "demo-test", name: "Справжня клієнтка")
        context.insert(real)
        try context.save()

        let snapshot = DemoData.load(userID: "demo-test", profession: .nailArtist, context: context)
        XCTAssertTrue(DemoStore.isActive(userID: "demo-test"))
        XCTAssertTrue((60...120).contains(snapshot.clients.count), "\(snapshot.clients.count)")
        XCTAssertGreaterThan(snapshot.appointments.count, 500)
        XCTAssertGreaterThan(snapshot.dayOffs.count, 10)
        XCTAssertFalse(snapshot.expenses?.isEmpty ?? true, "Демо показує витрати й прибуток")
        let base = AnalyticsInsights.clientBase(
            clients: try context.fetch(FetchDescriptor<Client>()),
            appointments: try context.fetch(FetchDescriptor<Appointment>())
        )
        XCTAssertGreaterThanOrEqual(base.dormant, 1, "У демо є кого показати у «Давно не були»")

        let appointments = try context.fetch(FetchDescriptor<Appointment>())
        XCTAssertTrue(appointments.contains { $0.status == .completed })
        XCTAssertTrue(appointments.contains { $0.status == .active && $0.startDate > Date() })

        DemoData.clear(userID: "demo-test", context: context)

        XCTAssertFalse(DemoStore.isActive(userID: "demo-test"))
        XCTAssertEqual(try context.fetch(FetchDescriptor<Client>()).map(\.name), ["Справжня клієнтка"])
        XCTAssertTrue(try context.fetch(FetchDescriptor<Appointment>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<Service>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<DayOff>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<AppointmentServiceItem>()).isEmpty)
        XCTAssertTrue(try context.fetch(FetchDescriptor<Expense>()).isEmpty)
    }
}

@MainActor
final class DemoDataPrivacyTests: XCTestCase {

    // Ніки в соцмережах можуть належати реальним людям; телефони — лише з вигаданого діапазону
    func testDemoClientsHaveNoSocialHandlesAndFictionalPhones() {
        for profession in Profession.allCases {
            for client in DemoContent.forProfession(profession).clients {
                XCTAssertNil(client.instagram, "\(profession): \(client.name)")
                XCTAssertTrue(client.phone.hasPrefix("+44 7700 900"), "\(profession): \(client.name)")
            }
        }
    }
}
