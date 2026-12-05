//
//  DemoData.swift
//  BeautyCRM
//
//  «Пісочниця» для нового майстра: демо-клієнтки, рік записів (DemoYear), фото й вихідні —
//  окремий набір під кожну спеціалізацію (перукар, нігті, вії й брови). Усі люди вигадані,
//  фото — AI-рендери з BeautyCRM/DemoPhotos. Без Instagram/Telegram (вигадані ніки бувають чиїмись
//  справжніми сторінками); телефони — з діапазону +44 7700 900xxx, який Ofcom резервує для вигаданих номерів.
//  Дати рахуються від моменту завантаження демо — приклад завжди «навколо сьогодні».
//
//  Демо-записи запам'ятовуються за id (DemoStore). «Почати роботу» видаляє саме їх,
//  справжні дані майстра не чіпаються. Демо ніколи не синхронізується, тому видаляється
//  повністю (context.delete), а не «м'яко», як справжні записи.
//

import Foundation
import SwiftData
import UIKit


// MARK: - STORE

// Чи ввімкнено демо і які записи — демо (окремо для кожного майстра)
enum DemoStore {

    struct Snapshot: Codable, Equatable {
        var clients: [UUID] = []
        var services: [UUID] = []
        var appointments: [UUID] = []
        var dayOffs: [UUID] = []
        // Optional: старі збережені демо (без витрат) читаються далі
        var expenses: [UUID]? = nil
        var myTime: [UUID]? = nil
    }

    private static func key(_ userID: String) -> String { "demo.data.\(userID)" }

    static func snapshot(userID: String, defaults: UserDefaults = .standard) -> Snapshot? {
        guard let data = defaults.data(forKey: key(userID)) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    static func isActive(userID: String?, defaults: UserDefaults = .standard) -> Bool {
        guard let userID else { return false }
        return snapshot(userID: userID, defaults: defaults) != nil
    }

    static func save(_ snapshot: Snapshot, userID: String, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: key(userID))
        }
    }

    static func clear(userID: String, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(userID))
    }
}


// MARK: - CONTENT

// Що саме бачить майстер певної спеціалізації
struct DemoContent {

    struct DemoService {
        let name: String
        let price: Decimal?      // nil — змінна ціна
        let minutes: Int
        let typicalPrice: Decimal
    }

    let services: [DemoService]
    let clients: [(name: String, phone: String, instagram: String?, notes: String?)]
    // Нотатки до візитів (формула, що сподобалось)
    let visitNotes: [String]
    // Фото робіт: пари «до/після» або одиночні; references — фото від клієнток
    let workPairs: [(before: String, after: String, caption: String)]
    let workSingles: [(file: String, caption: String)]
    let references: [String]

    static func forProfession(_ profession: Profession?) -> DemoContent {
        switch profession ?? .hairStylist {

        case .hairStylist:
            return DemoContent(
                services: [
                    .init(name: "Жіноча стрижка", price: 45, minutes: 60, typicalPrice: 45),
                    .init(name: "Фарбування корінь", price: nil, minutes: 120, typicalPrice: 75),
                    .init(name: "AirTouch", price: nil, minutes: 240, typicalPrice: 190),
                    .init(name: "Тотал блонд", price: nil, minutes: 300, typicalPrice: 220),
                    .init(name: "Тонування", price: 35, minutes: 60, typicalPrice: 35),
                    .init(name: "Укладка", price: 25, minutes: 45, typicalPrice: 25)
                ],
                clients: [
                    ("Олена Коваль", "+44 7700 900101", nil, "Холодні відтінки. Чутлива шкіра голови."),
                    ("Марина Шевчук", "+44 7700 900102", nil, nil),
                    ("Ірина Бондар", "+44 7700 900103", nil, "Завжди приходить на 10 хв раніше."),
                    ("Анна Ткаченко", "+44 7700 900104", nil, nil),
                    ("Софія Мельник", "+44 7700 900105", nil, nil),
                    ("Катерина Литвин", "+44 7700 900106", nil, "Любить мідні відтінки."),
                    ("Дарина Кравець", "+44 7700 900107", nil, nil),
                    ("Юлія Мороз", "+44 7700 900108", nil, nil)
                ],
                visitNotes: [
                    "Фарба 6.1 + 30 г освітлювача, витримка 35 хв",
                    "Тонування 9.1, без жовтизни",
                    "Наступного разу — на 1 см коротше",
                    "Корінь у тон, довжина без змін"
                ],
                workPairs: [
                    ("demo-hair-before-blond", "demo-hair-after-blond", "Корінь 6.1 + тонування 9.1"),
                    ("demo-hair-before-copper", "demo-hair-after-copper", "Мідь 7.44"),
                    ("demo-hair-before-dark", "demo-hair-after-dark", "Освітлення з темної бази"),
                    ("demo-hair-before-airtouch", "demo-hair-after-airtouch", "AirTouch, холодний блонд")
                ],
                workSingles: [
                    ("demo-hair-airtouch-1", "AirTouch, холодний блонд"),
                    ("demo-hair-airtouch-2", "AirTouch"),
                    ("demo-hair-blond-1", "Тотал блонд"),
                    ("demo-hair-blond-2", "Тотал блонд 10.1")
                ],
                references: ["demo-hair-airtouch-3", "demo-hair-airtouch-4", "demo-hair-blond-3"]
            )

        case .nailArtist:
            return DemoContent(
                services: [
                    .init(name: "Манікюр з покриттям", price: 35, minutes: 90, typicalPrice: 35),
                    .init(name: "Манікюр без покриття", price: 20, minutes: 45, typicalPrice: 20),
                    .init(name: "Педикюр", price: 40, minutes: 90, typicalPrice: 40),
                    .init(name: "Нарощення нігтів", price: nil, minutes: 150, typicalPrice: 55),
                    .init(name: "Дизайн", price: nil, minutes: 30, typicalPrice: 10),
                    .init(name: "Зняття покриття", price: 10, minutes: 30, typicalPrice: 10)
                ],
                clients: [
                    ("Олена Коваль", "+44 7700 900109", nil, "Лише нюдові відтінки."),
                    ("Марина Шевчук", "+44 7700 900110", nil, nil),
                    ("Ірина Бондар", "+44 7700 900111", nil, "Тонкі нігті — без агресивного запилу."),
                    ("Анна Ткаченко", "+44 7700 900112", nil, nil),
                    ("Софія Мельник", "+44 7700 900113", nil, nil),
                    ("Катерина Литвин", "+44 7700 900114", nil, "Любить френч."),
                    ("Дарина Кравець", "+44 7700 900115", nil, nil),
                    ("Юлія Мороз", "+44 7700 900116", nil, nil)
                ],
                visitNotes: [
                    "Форма мигдаль, база камуфлююча 03",
                    "Френч, біла смужка тонша",
                    "Бордо + золото на безіменному",
                    "Подовжили на 2 мм"
                ],
                workPairs: [],
                workSingles: [
                    ("demo-nails-manicure-1", "Нюд, мигдаль"),
                    ("demo-nails-manicure-2", "Дизайн з блиском"),
                    ("demo-nails-manicure-7", "Нюд із золотом"),
                    ("demo-nails-manicure-9", "Бордо"),
                    ("demo-nails-pedicure-1", "Педикюр, світле покриття"),
                    ("demo-nails-pedicure-2", "Педикюр, бордо")
                ],
                references: ["demo-nails-manicure-3", "demo-nails-manicure-4", "demo-nails-manicure-5", "demo-nails-manicure-6"]
            )

        case .lashBrowArtist:
            return DemoContent(
                services: [
                    .init(name: "Нарощення вій 2D", price: 40, minutes: 120, typicalPrice: 40),
                    .init(name: "Корекція нарощення", price: 30, minutes: 90, typicalPrice: 30),
                    .init(name: "Ламінування вій", price: 35, minutes: 60, typicalPrice: 35),
                    .init(name: "Корекція брів", price: 15, minutes: 30, typicalPrice: 15),
                    .init(name: "Фарбування брів", price: 15, minutes: 30, typicalPrice: 15),
                    .init(name: "Ламінування брів", price: nil, minutes: 60, typicalPrice: 35)
                ],
                clients: [
                    ("Олена Коваль", "+44 7700 900117", nil, "Ефект «лисичка», вигин C."),
                    ("Марина Шевчук", "+44 7700 900118", nil, nil),
                    ("Ірина Бондар", "+44 7700 900119", nil, "Чутливі очі — клей без запаху."),
                    ("Анна Ткаченко", "+44 7700 900120", nil, nil),
                    ("Софія Мельник", "+44 7700 900121", nil, nil),
                    ("Катерина Литвин", "+44 7700 900122", nil, "Брови — натуральна форма."),
                    ("Дарина Кравець", "+44 7700 900123", nil, nil),
                    ("Юлія Мороз", "+44 7700 900124", nil, nil)
                ],
                visitNotes: [
                    "2D, вигин C, 9–12 мм",
                    "Ламінування: склад 1 — 8 хв, склад 2 — 6 хв",
                    "Фарба для брів: коричнева 2 + графіт 1",
                    "Наступна корекція через 3 тижні"
                ],
                workPairs: [],
                workSingles: [
                    ("demo-lash-1", "2D, вигин C"),
                    ("demo-lash-2", "Ламінування вій"),
                    ("demo-lash-3", "Брови після ламінування"),
                    ("demo-lash-4", "Ефект «лисичка»")
                ],
                references: ["demo-lash-5", "demo-lash-6"]
            )
        }
    }
}


// MARK: - SEED / CLEAR

enum DemoData {

    // Заповнити демо: послуги, ~90 клієнток, рік записів і 4 тижні наперед, вихідні, витрати, фото
    @discardableResult
    static func load(
        userID: String,
        profession: Profession?,
        context: ModelContext,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> DemoStore.Snapshot {

        let content = DemoContent.forProfession(profession)
        var snapshot = DemoStore.Snapshot()

        // Послуги
        let services: [(Service, DemoContent.DemoService)] = content.services.map { item in
            let service = Service(
                userID: userID,
                name: item.name,
                pricingType: item.price == nil ? .variable : .fixed,
                price: item.price
            )
            context.insert(service)
            snapshot.services.append(service.id)
            return (service, item)
        }

        // Рік роботи: клієнтки, записи, вихідні — див. DemoYear
        let plan = DemoYear.plan(content: content, profession: profession, now: now, calendar: calendar)

        let clients: [Client] = plan.clients.map { item in
            let client = Client(userID: userID, name: item.name, phone: item.phone, notes: item.notes)
            client.createdAt = item.createdAt
            context.insert(client)
            snapshot.clients.append(client.id)
            return client
        }

        let today = calendar.startOfDay(for: now)
        var upcoming: Appointment?
        let coreClients = Set(clients.prefix(content.clients.count).map(\.id))

        for visit in plan.visits {
            let client = clients[visit.client]
            let appointment = Appointment(
                userID: userID, clientID: client.id, clientName: client.name,
                startDate: visit.start, duration: visit.minutes, notes: visit.note
            )
            appointment.createdAt = min(visit.start, max(client.createdAt, visit.start.addingTimeInterval(-21 * 86_400)))
            appointment.services = visit.services.map {
                let service = services[$0.index].0
                return AppointmentServiceItem(serviceID: service.id, serviceName: service.name, plannedPrice: $0.price)
            }
            context.insert(appointment)
            snapshot.appointments.append(appointment.id)

            let end = visit.start.addingTimeInterval(Double(visit.minutes) * 60)
            switch visit.status {
            case .completed:
                var prices: [UUID: Decimal] = [:]
                for item in appointment.services { prices[item.serviceID] = item.plannedPrice }
                if let first = appointment.services.first {
                    prices[first.serviceID] = first.plannedPrice + visit.extra
                }
                AppointmentEngine.complete(appointment: appointment, finalServicePrices: prices)
                appointment.completedAt = end
                if let refund = visit.refund {
                    _ = AppointmentEngine.refund(appointment: appointment, amount: refund.amount, reason: refund.reason,
                                             now: end.addingTimeInterval(86_400))
                }
            case .cancelled:
                AppointmentEngine.cancel(appointment: appointment)
            default:
                if upcoming == nil, visit.start > now, coreClients.contains(client.id) {
                    upcoming = appointment
                }
            }
        }

        // Вихідні й відпустки
        for day in plan.dayOffs {
            let dayOff = DayOff(userID: userID, date: day, calendar: calendar)
            context.insert(dayOff)
            snapshot.dayOffs.append(dayOff.id)
        }

        // «Мій час»
        var myTimeIDs: [UUID] = []
        for block in plan.myTime {
            let item = MyTimeBlock(userID: userID, start: block.start, end: block.end, note: block.note, calendar: calendar)
            context.insert(item)
            myTimeIDs.append(item.id)
        }
        snapshot.myTime = myTimeIDs

        // Витрати за рік: оренда щомісяця, матеріали, навчання, реклама — щоб було видно прибуток
        var expenseIDs: [UUID] = []
        func spend(_ monthsAgo: Int, day: Int, _ amount: Decimal, _ title: String, _ category: ExpenseCategory) {
            let month = calendar.date(byAdding: .month, value: -monthsAgo, to: today) ?? today
            guard let start = calendar.dateInterval(of: .month, for: month)?.start,
                  let date = calendar.date(byAdding: .day, value: day - 1, to: start),
                  date <= today else { return }
            let expense = Expense(userID: userID, amount: amount, title: title, category: category, date: date, calendar: calendar)
            context.insert(expense)
            expenseIDs.append(expense.id)
        }
        // Назви під спеціалізацію: робоче місце, основні матеріали, дрібниці, курс, інструмент
        let names: (place: String, main: String, small: String, course: String, tool: String)
        switch profession ?? .hairStylist {
        case .hairStylist:
            names = ("Оренда крісла", "Фарба й оксиди", "Рукавички, фольга", "Курс з колористики", "Ножиці")
        case .nailArtist:
            names = ("Оренда місця", "Гель-лаки й база", "Пилки, бафи", "Курс з дизайну нігтів", "Фрези")
        case .lashBrowArtist:
            names = ("Оренда кабінету", "Вії та клей", "Патчі, мікробраші", "Курс з ламінування", "Пінцети")
        }
        for monthsAgo in 0..<12 {
            spend(monthsAgo, day: 1, monthsAgo < 7 ? 400 : 370, names.place, .rent)
            spend(monthsAgo, day: 8, 85 + Decimal(monthsAgo % 6 * 5), names.main, .materials)
            spend(monthsAgo, day: 20, 30, names.small, .materials)
        }
        for monthsAgo in [0, 4, 8] { spend(monthsAgo, day: 3, 50, "Реклама в Instagram", .marketing) }
        spend(1, day: 14, 120, names.course, .education)
        spend(7, day: 18, 150, names.course, .education)
        spend(2, day: 11, 65, names.tool, .tools)
        spend(9, day: 5, 40, names.tool, .tools)
        snapshot.expenses = expenseIDs

        context.saveReportingErrors()

        // Фото: роботи «до/після», одиночні, референси до найближчого запису
        func file(_ name: String) -> String? {
            guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
                  let image = UIImage(contentsOfFile: url.path) else { return nil }
            return ClientPhotoService.storeFiles(for: image)
        }

        for (index, pair) in content.workPairs.enumerated() {
            let client = clients[index % clients.count]
            let post = UUID()
            if let before = file(pair.before) {
                ClientPhotoService.addPhoto(fileName: before, stage: .before, caption: pair.caption, postID: post, client: client, context: context)
            }
            if let after = file(pair.after) {
                ClientPhotoService.addPhoto(fileName: after, stage: .after, postID: post, client: client, context: context)
            }
        }
        for (index, single) in content.workSingles.enumerated() {
            let client = clients[(index + content.workPairs.count) % clients.count]
            if let name = file(single.file) {
                ClientPhotoService.addPhoto(fileName: name, caption: single.caption, client: client, context: context)
            }
        }
        if let upcoming, let referenceClient = clients.first(where: { $0.id == upcoming.clientID }) {
            for reference in content.references {
                if let name = file(reference) {
                    ClientPhotoService.addPhoto(fileName: name, kind: .reference, appointmentID: upcoming.id, client: referenceClient, context: context)
                }
            }
        }

        DemoStore.save(snapshot, userID: userID)
        return snapshot
    }


    // «Почати роботу»: видалити все демо (і файли фото). Справжні записи майстра не чіпаються
    static func clear(userID: String, context: ModelContext) {

        guard let snapshot = DemoStore.snapshot(userID: userID) else {
            return
        }

        let clientIDs = Set(snapshot.clients)
        let serviceIDs = Set(snapshot.services)
        let appointmentIDs = Set(snapshot.appointments)
        let dayOffIDs = Set(snapshot.dayOffs)

        let clients = (try? context.fetch(FetchDescriptor<Client>())) ?? []
        for client in clients where clientIDs.contains(client.id) {
            for photo in client.photos {
                ClientPhotoStorage.deleteImage(at: photo.fileName)
                context.delete(photo)
            }
            context.delete(client)
        }

        for appointment in (try? context.fetch(FetchDescriptor<Appointment>())) ?? [] where appointmentIDs.contains(appointment.id) {
            // Послуги запису — окремі об'єкти: без цього лишилися б «сиротами» в базі
            appointment.services.forEach { context.delete($0) }
            context.delete(appointment)
        }
        for service in (try? context.fetch(FetchDescriptor<Service>())) ?? [] where serviceIDs.contains(service.id) {
            context.delete(service)
        }
        for dayOff in (try? context.fetch(FetchDescriptor<DayOff>())) ?? [] where dayOffIDs.contains(dayOff.id) {
            context.delete(dayOff)
        }

        let expenseIDs = Set(snapshot.expenses ?? [])
        for expense in (try? context.fetch(FetchDescriptor<Expense>())) ?? [] where expenseIDs.contains(expense.id) {
            context.delete(expense)
        }

        let myTimeIDs = Set(snapshot.myTime ?? [])
        for block in (try? context.fetch(FetchDescriptor<MyTimeBlock>())) ?? [] where myTimeIDs.contains(block.id) {
            context.delete(block)
        }

        context.saveReportingErrors()
        DemoStore.clear(userID: userID)
    }
}
