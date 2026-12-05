//
//  MarketingDemoDataSeeder.swift
//  BeautyCRMTests
//
//  Українські демо-дані для контенту Instagram (скріни, записи екрана).
//  Працює ТІЛЬКИ з MARKETING_SEED=1 (TEST_RUNNER_MARKETING_SEED=1 у xcodebuild) —
//  у звичайному прогоні тестів пропускається і нічого не чіпає.
//
//  Запуск — скриптом docs/marketing/prepare-simulator.sh на окремому симуляторі:
//  реєстрація майстра через UI (ScreenshotTourTests.test01_RegisterMaster) → цей «тест».
//  Усі люди вигадані.
//

import XCTest
import UIKit
import SwiftData
@testable import BeautyCRM

final class MarketingDemoDataSeeder: XCTestCase {

    static let email = "demo.master@example.com"

    func testSeedMarketingData() throws {
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["MARKETING_SEED"] == "1",
            "Демо-дані для контенту заливаються лише скриптом docs/marketing/prepare-simulator.sh"
        )

        let container = try ModelContainer(
            for: UserProfile.self, Client.self, Appointment.self, Service.self, DayOff.self, Expense.self, MyTimeBlock.self
        )
        let context = ModelContext(container)
        SyncTracking.start()

        let userID = try XCTUnwrap(registeredUserID(), "Спершу зареєструйте майстра (test01_RegisterMaster)")
        let profile = try XCTUnwrap(UserProfileManager.profile(context: context, userID: userID))
        SyncTracking.currentWorkspaceID = profile.workspaceID

        // Майстер без особистого імені: на Головній «Доброго дня, Майстер» —
        // кожен глядач бачить себе, а не конкретну людину
        let language = ProcessInfo.processInfo.environment["MARKETING_LANG"] ?? "uk"
        let neutralNames = ["uk": "Майстер", "en": "Master", "de": "Meister", "pl": "Mistrz", "cs": "Mistr"]
        profile.firstName = neutralNames[language] ?? "Майстер"
        profile.lastName = ""
        profile.businessName = "Beauty Studio"
        profile.reminderSignature = "Beauty Studio"
        profile.workStartMinute = 9 * 60
        profile.workEndMinute = 19 * 60
        profile.reminderAddress = "вул. Шевченка 12, каб. 4"
        // Мова додатку береться з профілю при кожному запуску
        profile.languageCode = language

        // Гід уже бачили — не перекриває екрани
        OnboardingStore.markSeen(userID: userID)
        FeatureIntroStore.markAllSeen()

        let existing = try context.fetch(FetchDescriptor<Client>(predicate: #Predicate { $0.userID == userID }))
        guard existing.isEmpty else {
            try context.save()
            return // уже заповнено
        }

        // SPEC=hair|nails|lash — повний демо-рік з додатку (DemoData), але без банера «демо-дані»
        if let spec = ProcessInfo.processInfo.environment["MARKETING_SPEC"], !spec.isEmpty {
            let profession = try XCTUnwrap(Self.profession(spec), "Невідома SPEC «\(spec)»: hair, colorist, nails, lash")
            profile.profession = profession
            try seedDemoYear(profession: profession, userID: userID, context: context)
            return
        }

        // MARK: Послуги

        let haircut = Service(userID: userID, name: "Жіноча стрижка", pricingType: .fixed, price: 45)
        let roots = Service(userID: userID, name: "Фарбування корінь", pricingType: .variable)
        let toning = Service(userID: userID, name: "Тонування", pricingType: .fixed, price: 35)
        let styling = Service(userID: userID, name: "Укладка", pricingType: .fixed, price: 25)
        let airtouch = Service(userID: userID, name: "AirTouch", pricingType: .variable)
        let keratin = Service(userID: userID, name: "Кератин", pricingType: .fixed, price: 120)
        [haircut, roots, toning, styling, airtouch, keratin].forEach(context.insert)

        // MARK: Клієнтки (вигадані)

        func client(_ name: String, phone: String?, instagram: String? = nil, telegram: String? = nil, notes: String? = nil) -> Client {
            let item = Client(userID: userID, name: name, phone: phone, instagram: instagram, telegram: telegram, notes: notes)
            context.insert(item)
            return item
        }

        let olena = client("Олена Коваль", phone: "+44 7700 900101", instagram: nil, telegram: nil,
                           notes: "Холодні відтінки. Чутлива шкіра голови.")
        let maryna = client("Марина Шевчук", phone: "+44 7700 900102", instagram: nil)
        let iryna = client("Ірина Бондар", phone: "+44 7700 900103", telegram: nil, notes: "Завжди приходить на 10 хв раніше.")
        let anna = client("Анна Ткаченко", phone: "+44 7700 900104", instagram: nil)
        let sofia = client("Софія Мельник", phone: "+44 7700 900105")
        let kateryna = client("Катерина Литвин", phone: "+44 7700 900106", instagram: nil)
        let daryna = client("Дарина Кравець", phone: "+44 7700 900107", telegram: nil)
        let yulia = client("Юлія Мороз", phone: "+44 7700 900108")
        let clients = [olena, maryna, iryna, anna, sofia, kateryna, daryna, yulia]
        try context.save()

        // Фото «до / після» — допис-карусель у Олени
        let post = UUID()
        ClientPhotoService.addPhoto(fileName: try store(Self.demoImage(hue: 0.08)), stage: .before,
                                    caption: "Корінь 6.1 + тонування 9.1, без жовтизни", postID: post,
                                    client: olena, context: context)
        ClientPhotoService.addPhoto(fileName: try store(Self.demoImage(hue: 0.12, light: true)), stage: .after,
                                    postID: post, client: olena, context: context)

        // MARK: Записи

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        func at(_ dayOffset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let day = calendar.date(byAdding: .day, value: dayOffset, to: today)!
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
        }

        @discardableResult
        func book(
            _ client: Client, _ start: Date, _ minutes: Int, _ picked: [Service],
            variable: Decimal = 80, paid: Decimal? = nil, notes: String? = nil,
            status: AppointmentStatus = .active
        ) -> Appointment {
            let appointment = Appointment(
                userID: userID, clientID: client.id, clientName: client.name,
                startDate: start, duration: minutes, notes: notes
            )
            appointment.services = picked.map {
                AppointmentServiceItem(
                    serviceID: $0.id, serviceName: $0.name,
                    plannedPrice: $0.pricingType == .fixed ? ($0.price ?? 0) : variable
                )
            }
            context.insert(appointment)

            switch status {
            case .completed:
                // Перша послуга — фактична ціна (буває більша за план: більше фарби)
                var prices: [UUID: Decimal] = [:]
                for item in appointment.services { prices[item.serviceID] = item.plannedPrice }
                if let paid, let first = appointment.services.first {
                    prices[first.serviceID] = paid - appointment.services.dropFirst().reduce(0) { $0 + $1.plannedPrice }
                }
                AppointmentEngine.complete(appointment: appointment, finalServicePrices: prices)
                appointment.completedAt = start.addingTimeInterval(Double(minutes) * 60)
            case .cancelled:
                AppointmentEngine.cancel(appointment: appointment)
            default:
                break
            }
            return appointment
        }

        // Олена: фарбує корінь кожні ~6 тижнів — ідеально для «Записати так само»
        for (weeksAgo, paid) in [(6, 115), (12, 110), (18, 110), (24, 105), (30, 105)] {
            book(olena, at(-weeksAgo * 7, 10), 120, [roots, toning], variable: 75, paid: Decimal(paid),
                 notes: "Фарба 6.1 + 30 г освітлювача, витримка 35 хв", status: .completed)
        }

        // Решта — різні послуги за останні пів року (для Аналітики)
        let rotations: [[Service]] = [[haircut, styling], [airtouch], [haircut], [keratin], [roots], [haircut, toning]]
        for monthsAgo in 1...6 {
            for (index, client) in clients.dropFirst().enumerated() where (index + monthsAgo) % 3 != 0 {
                let base = calendar.date(byAdding: .month, value: -monthsAgo, to: today)!
                let day = calendar.date(byAdding: .day, value: index * 3 - 9, to: base)!
                let start = calendar.date(bySettingHour: 10 + index % 7, minute: 0, second: 0, of: day)!
                let picked = rotations[(index + monthsAgo) % rotations.count]
                book(client, start, picked.count * 60 + 30, picked, variable: 140 + Decimal(index * 10), status: .completed)
            }
        }

        // Цей тиждень
        book(maryna, at(-2, 10), 90, [haircut, styling], status: .completed)
        book(iryna, at(-1, 12), 180, [airtouch], variable: 180, paid: 190, status: .completed)
        book(sofia, at(-1, 16), 60, [haircut], status: .cancelled)
        book(anna, at(0, 9, 30), 90, [haircut, styling], status: .completed)
        book(olena, at(0, 12), 120, [roots, toning], variable: 75, notes: "Фарба 6.1 + 30 г освітлювача")
        book(kateryna, at(0, 15), 60, [haircut])
        book(daryna, at(0, 16, 30), 120, [keratin])
        book(yulia, at(1, 10), 60, [haircut, styling])
        book(maryna, at(1, 13), 180, [airtouch], variable: 180)
        book(iryna, at(2, 11), 60, [toning])

        // Вихідний через три дні
        context.insert(DayOff(userID: userID, date: at(3, 0)))

        try context.save()
    }


    // MARK: - DEMO YEAR (SPEC)

    static func profession(_ spec: String) -> Profession? {
        switch spec.lowercased() {
        case "hair", "colorist": return .hairStylist
        case "nails": return .nailArtist
        case "lash", "brows": return .lashBrowArtist
        default: return nil
        }
    }

    // Рік записів, фото, вихідні й витрати — як «Спробувати демо» в додатку.
    // Потім демо «забуваємо» (DemoStore.clear): дані лишаються, банера «Ви переглядаєте демо-дані» немає.
    // Сьогодні й завтра перебудовуються від поточного часу: є виконаний, «чекає завершення» і найближчі.
    private func seedDemoYear(profession: Profession, userID: String, context: ModelContext) throws {
        let now = Date()
        let calendar = Calendar.current
        DemoData.load(userID: userID, profession: profession, context: context, now: now, calendar: calendar)
        DemoStore.clear(userID: userID)

        let content = DemoContent.forProfession(profession)
        let today = calendar.startOfDay(for: now)
        let afterTomorrow = calendar.date(byAdding: .day, value: 2, to: today)!

        // Прибрати згенеровані записи на сьогодні й завтра
        let all = try context.fetch(FetchDescriptor<Appointment>())
        for appointment in all where appointment.startDate >= today && appointment.startDate < afterTomorrow {
            appointment.services.forEach { context.delete($0) }
            context.delete(appointment)
        }

        // «Мій час» на ці два дні теж: він стояв між старими записами й наклався б на нові
        for block in try context.fetch(FetchDescriptor<MyTimeBlock>()) where block.start >= today && block.start < afterTomorrow {
            context.delete(block)
        }

        let services = try context.fetch(FetchDescriptor<Service>(predicate: #Predicate { $0.userID == userID }))
        func service(_ index: Int) -> (Service, Decimal) {
            let item = content.services[index]
            return (services.first { $0.name == item.name }!, item.price ?? item.typicalPrice)
        }
        let clients = try context.fetch(FetchDescriptor<Client>(predicate: #Predicate { $0.userID == userID }))
        let core = content.clients.compactMap { item in clients.first { $0.name == item.name } }
        XCTAssertEqual(core.count, content.clients.count)

        // Референси від клієнтки — до найближчого запису сьогодні
        let photos = try context.fetch(FetchDescriptor<ClientPhoto>())
        let references = photos.filter { $0.kind == .reference }
        let referenceClient = clients.first { $0.id == references.first?.clientID } ?? core[0]

        @discardableResult
        func book(_ client: Client, _ start: Date, _ picked: [Int], completed: Bool = false) -> Appointment {
            let minutes = picked.reduce(0) { $0 + content.services[$1].minutes }
            let appointment = Appointment(
                userID: userID, clientID: client.id, clientName: client.name, startDate: start, duration: minutes
            )
            appointment.services = picked.map {
                let (item, price) = service($0)
                return AppointmentServiceItem(serviceID: item.id, serviceName: item.name, plannedPrice: price)
            }
            context.insert(appointment)
            if completed {
                AppointmentEngine.complete(appointment: appointment, finalServicePrices: Dictionary(
                    uniqueKeysWithValues: appointment.services.map { ($0.serviceID, $0.plannedPrice) }
                ))
                appointment.completedAt = start.addingTimeInterval(Double(minutes) * 60)
            }
            return appointment
        }

        // Опорна точка — зараз, округлено до пів години, у межах робочого дня 11:00–18:00
        let minutesNow = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let base = min(max(minutesNow / 30 * 30, 11 * 60), 18 * 60)
        func at(_ day: Int, _ minute: Int) -> Date {
            calendar.date(byAdding: .minute, value: minute, to: calendar.date(byAdding: .day, value: day, to: today)!)!
        }
        let others = core.filter { $0.id != referenceClient.id }

        book(others[0], at(0, base - 270), [0], completed: true)
        book(others[1], at(0, base - 120), [1])                   // закінчився, ще не завершений
        let next = book(referenceClient, at(0, base + 30), [1, 0])
        book(others[2], at(0, base + 240), [0])

        // Завтра: чотири записи підряд з 9:00 до 18:30 — проміжки від тривалості послуг, без накладань
        let tomorrow = [0, 1, 2, 4]
        let busy = tomorrow.reduce(0) { $0 + content.services[$1].minutes }
        let gap = max(0, (9 * 60 + 30 - busy) / (tomorrow.count - 1) / 30 * 30)
        var start = 9 * 60
        for (index, picked) in tomorrow.enumerated() {
            book(others[index + 3], at(1, start), [picked])
            start += content.services[picked].minutes + gap
        }
        references.forEach { $0.appointmentID = next.id }

        try context.save()
    }


    // MARK: - HELPERS

    private func registeredUserID() -> String? {
        guard
            let data = UserDefaults.standard.data(forKey: "local_users"),
            let users = try? JSONDecoder().decode([AuthCredentials].self, from: data)
        else {
            return nil
        }
        return users.first { $0.email == Self.email }?.userID
    }

    private func store(_ image: UIImage) throws -> String {
        try XCTUnwrap(ClientPhotoService.storeFiles(for: image))
    }

    // Абстрактна картинка-заглушка (тепло-русяві тони) замість реального фото
    private static func demoImage(hue: CGFloat, light: Bool = false) -> UIImage {
        let size = CGSize(width: 1080, height: 1350)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [
                UIColor(hue: hue, saturation: light ? 0.25 : 0.45, brightness: light ? 0.98 : 0.8, alpha: 1).cgColor,
                UIColor(hue: hue, saturation: light ? 0.4 : 0.65, brightness: light ? 0.85 : 0.55, alpha: 1).cgColor
            ] as CFArray
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1])!
            ctx.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            UIColor.white.withAlphaComponent(0.3).setFill()
            ctx.cgContext.fillEllipse(in: CGRect(x: 290, y: 330, width: 500, height: 640))
        }
    }
}
