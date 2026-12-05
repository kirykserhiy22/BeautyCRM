//
//  DemoYear.swift
//  BeautyCRM
//
//  План демо-року: ~90 вигаданих клієнток, записи за 12 місяців і 4 тижні наперед, відпустки й вихідні.
//  Постійні приходять із ритмом 3–7 тижнів, щомісяця є нові, кілька «пропали»; ціни ростуть,
//  грудень і весна сильніші, серпень слабший. Без соцмереж, телефони — вигадані +44 7700 900xxx.
//  Генерація детермінована (фіксований seed), дати — від «сьогодні», тож демо завжди свіже.
//  Тут лише розрахунок (без бази) — його легко перевірити тестами; записує в базу DemoData.load.
//

import Foundation


// Передбачуваний «випадок»: той самий seed — ті самі дані (SplitMix64)
struct DemoRandom {

    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func int(_ range: ClosedRange<Int>) -> Int {
        let width = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(next() % width)
    }

    mutating func chance(_ probability: Double) -> Bool {
        Double(next() >> 11) / Double(UInt64(1) << 53) < probability
    }

    mutating func element<T>(_ items: [T]) -> T {
        items[int(0...(items.count - 1))]
    }
}


struct DemoYearPlan {

    struct PlannedClient {
        let name: String
        let phone: String
        let notes: String?
        let createdAt: Date
    }

    struct PlannedVisit {
        let client: Int                                // індекс у clients
        let start: Date
        let minutes: Int
        let services: [(index: Int, price: Decimal)]   // індекс у DemoContent.services і планова ціна
        let tip: Decimal?                              // чайові при завершенні (окремо від оплати послуг)
        let status: AppointmentStatus
        let refund: (amount: Decimal, reason: String)?
        let note: String?
    }

    var clients: [PlannedClient] = []
    var visits: [PlannedVisit] = []
    var dayOffs: [Date] = []
    // «Мій час»: кілька блоків для своїх справ (у минулому й попереду)
    var myTime: [(start: Date, end: Date, note: String)] = []
}


enum DemoYear {

    static let pastDays = 365
    static let futureDays = 28

    // Робочий день 9:00–19:00; не більше 8 годин записів і 6 візитів — завжди лишаються вікна
    static let dayStart = 9 * 60
    static let dayEnd = 19 * 60
    static let dayCapacity = 8 * 60
    static let maxVisitsPerDay = 6

    // Програма клієнтки: які послуги по черзі (індекси DemoContent.services) і як часто
    struct Program {
        let visits: [[Int]]
        let weeks: ClosedRange<Int>
        let weight: Int
    }

    // Скільки давніх постійних: у нігтях і віях візити частіші, тож менше людей заповнюють той самий тиждень
    static func longTimeRegulars(for profession: Profession?) -> Int {
        switch profession ?? .hairStylist {
        case .hairStylist: return 40
        case .nailArtist: return 28
        case .lashBrowArtist: return 34
        }
    }

    static func programs(for profession: Profession?) -> (programs: [Program], seasonal: Int) {
        switch profession ?? .hairStylist {
        case .hairStylist:
            // 0 стрижка, 1 корінь, 2 AirTouch, 3 тотал блонд, 4 тонування, 5 укладка
            return ([
                Program(visits: [[1], [1], [1, 0]], weeks: 5...6, weight: 4),
                Program(visits: [[0], [0], [0, 5]], weeks: 5...7, weight: 3),
                Program(visits: [[2], [4], [4, 0]], weeks: 6...7, weight: 2),
                Program(visits: [[3], [4], [1, 4]], weeks: 5...6, weight: 1)
            ], 5)
        case .nailArtist:
            // 0 з покриттям, 1 без покриття, 2 педикюр, 3 нарощення, 4 дизайн, 5 зняття
            return ([
                Program(visits: [[0], [0, 4], [0]], weeks: 3...4, weight: 4),
                Program(visits: [[0, 2], [0], [0]], weeks: 4...5, weight: 1),
                Program(visits: [[3], [3, 4], [5, 0]], weeks: 3...4, weight: 2),
                Program(visits: [[1], [2], [1]], weeks: 4...6, weight: 1)
            ], 4)
        case .lashBrowArtist:
            // 0 нарощення 2D, 1 корекція, 2 ламінування вій, 3 корекція брів, 4 фарбування брів, 5 ламінування брів
            return ([
                Program(visits: [[0], [1], [1]], weeks: 3...4, weight: 4),
                Program(visits: [[2], [2, 3]], weeks: 5...6, weight: 2),
                Program(visits: [[3, 4], [5], [3]], weeks: 4...5, weight: 3)
            ], 2)
        }
    }

    // Поширені ім'я + прізвище, без нікнеймів; збіг із конкретною людиною не мається на увазі
    static let firstNames = [
        "Оксана", "Тетяна", "Наталія", "Світлана", "Людмила", "Галина", "Вікторія", "Алла", "Інна", "Ольга",
        "Яна", "Христина", "Валентина", "Лариса", "Лілія", "Надія", "Вероніка", "Аліна", "Діана", "Карина",
        "Поліна", "Єва", "Мілана", "Злата", "Віра", "Ангеліна", "Василина", "Соломія", "Уляна", "Емілія",
        "Кіра", "Леся", "Богдана", "Мирослава", "Зоряна", "Ніна", "Олеся", "Жанна", "Таїсія", "Регіна"
    ]
    static let lastNames = [
        "Бойко", "Ковальчук", "Олійник", "Поліщук", "Савченко", "Руденко", "Марченко", "Бондаренко", "Ткачук",
        "Лисенко", "Гнатюк", "Павленко", "Кравчук", "Климчук", "Петренко", "Іваненко", "Захарченко", "Василенко",
        "Левченко", "Харченко", "Сидоренко", "Юрченко", "Гончаренко", "Пономаренко", "Мельничук", "Романюк",
        "Остапчук", "Дячук", "Кушнір", "Савчук", "Мазур", "Вовк", "Зінченко", "Федорук", "Кузьменко", "Коваленко", "Приходько"
    ]

    static let refundReasons = [
        "Частково повернули: переробка",
        "Компенсація за запізнення",
        "Клієнтці не підійшов результат"
    ]

    // Нові клієнтки за календарним місяцем: грудень і весна сильніші, серпень слабший
    static let newClientsByMonth: [Int: Int] = [1: 3, 2: 3, 3: 5, 4: 5, 5: 5, 6: 3, 7: 3, 8: 2, 9: 4, 10: 3, 11: 3, 12: 6]

    private struct Profile {
        let program: Int
        let weeks: Int
        let join: Int          // зсув від сьогодні (у днях) — коли вперше прийшла
        let stop: Int          // після цього не приходить («пропала»)
        let maxVisits: Int
        let preferred: Int     // зручний час, хвилини від 00:00
    }

    static func plan(
        content: DemoContent,
        profession: Profession?,
        now: Date,
        calendar: Calendar = .current,
        seed: UInt64 = 2026
    ) -> DemoYearPlan {

        var rng = DemoRandom(seed: seed)
        let (programs, seasonal) = programs(for: profession)
        let today = calendar.startOfDay(for: now)

        // Дні від −365 до +28; індекс у масивах = зсув + pastDays
        let dates: [Date] = (-pastDays...futureDays).map {
            calendar.date(byAdding: .day, value: $0, to: today) ?? today
        }
        func date(_ offset: Int) -> Date { dates[offset + pastDays] }
        func inRange(_ offset: Int) -> Bool { offset >= -pastDays && offset <= futureDays }
        func weekday(_ offset: Int) -> Int { calendar.component(.weekday, from: date(offset)) }
        func isWeekend(_ offset: Int) -> Bool { [1, 7].contains(weekday(offset)) }

        // MARK: Вихідні — відпустка влітку, кілька днів на початку січня, окремі дні

        var offDays = Set<Int>()
        func mostRecent(month: Int, day: Int, length: Int) -> Int? {
            stride(from: -length - 1, through: -pastDays, by: -1).first {
                let parts = calendar.dateComponents([.month, .day], from: date($0))
                return parts.month == month && parts.day == day
            }
        }
        if let start = mostRecent(month: 8, day: 10, length: 12) {
            (start..<start + 12).forEach { offDays.insert($0) }
        }
        if let start = mostRecent(month: 1, day: 2, length: 4) {
            (start..<start + 4).forEach { offDays.insert($0) }
        }
        for single in [-334, -289, -241, -183, -146, -101, -64, -29, -9] {
            var offset = single
            while isWeekend(offset) { offset -= 1 }
            if inRange(offset) { offDays.insert(offset) }
        }
        var ahead = 3
        while isWeekend(ahead) { ahead += 1 }
        offDays.insert(ahead)

        let isWork: [Bool] = (-pastDays...futureDays).map { !isWeekend($0) && !offDays.contains($0) }

        // MARK: Розклад дня

        var booked: [[(start: Int, end: Int)]] = Array(repeating: [], count: dates.count)
        var activeCount = Array(repeating: 0, count: dates.count)   // без скасованих

        // «Мій час» займаємо до записів, щоб клієнтки на нього не потрапили
        var myTimeBlocks: [(offset: Int, start: Int, end: Int, note: String)] = []
        for (wanted, start, end, note) in [
            (-40, 13 * 60, 15 * 60, "Особисті справи"),
            (-12, 9 * 60, 12 * 60, "Навчання"),
            (3, 14 * 60, 16 * 60, "Мій запис"),
            (9, 12 * 60, 13 * 60 + 30, "Особисті справи"),
            (16, 9 * 60, 12 * 60, "Навчання")
        ] {
            var offset = wanted
            while inRange(offset) && !isWork[offset + pastDays] { offset += 1 }
            guard inRange(offset) else { continue }
            booked[offset + pastDays].append((start, end))
            myTimeBlocks.append((offset, start, end, note))
        }

        func freeStart(_ offset: Int, minutes: Int, preferred: Int) -> Int? {
            let index = offset + pastDays
            let used = booked[index].reduce(0) { $0 + $1.end - $1.start }
            guard isWork[index], booked[index].count < maxVisitsPerDay, used + minutes <= dayCapacity else { return nil }
            return stride(from: dayStart, through: dayEnd - minutes, by: 30)
                .sorted { abs($0 - preferred) < abs($1 - preferred) || (abs($0 - preferred) == abs($1 - preferred) && $0 < $1) }
                .first { minute in booked[index].allSatisfy { minute + minutes <= $0.start || minute >= $0.end } }
        }

        // MARK: Клієнтки

        var plan = DemoYearPlan()
        var profiles: [Profile] = []
        let preferredTimes = [9 * 60, 10 * 60, 11 * 60, 12 * 60, 13 * 60 + 30, 15 * 60, 16 * 60, 17 * 60]

        func weightedProgram() -> Int {
            let total = programs.reduce(0) { $0 + $1.weight }
            var roll = rng.int(1...total)
            for (index, program) in programs.enumerated() {
                roll -= program.weight
                if roll <= 0 { return index }
            }
            return 0
        }

        func addClient(name: String, phone: String, notes: String?, profile: Profile) {
            let created: Date
            if profile.join <= 0 {
                let day = calendar.date(byAdding: .day, value: profile.join, to: today) ?? today
                created = calendar.date(byAdding: .hour, value: 11, to: day) ?? day
            } else {
                // Записалась наперед — у базі вже кілька днів
                created = calendar.date(byAdding: .day, value: -rng.int(1...4), to: now) ?? now
            }
            plan.clients.append(.init(name: name, phone: phone, notes: notes, createdAt: created))
            profiles.append(profile)
        }

        // Основні 8 — з нотатками й фото, з нами давно
        for (index, client) in content.clients.enumerated() {
            let program = index == 0 ? 0 : weightedProgram()
            let weeks = index == 0 ? 5 : rng.int(programs[program].weeks)
            let join = index < 6 ? -(420 + index * 35) : (index == 6 ? -300 : -210)
            addClient(name: client.name, phone: client.phone, notes: client.notes, profile: Profile(
                program: program, weeks: weeks, join: join, stop: futureDays, maxVisits: .max,
                preferred: preferredTimes[index % preferredTimes.count]
            ))
        }

        // Імена: різні пари ім'я + прізвище, не повторюють основних
        var usedNames = Set(content.clients.map(\.name))
        var nameIndex = 0
        func nextName() -> String {
            while true {
                let first = firstNames[nameIndex % firstNames.count]
                let last = lastNames[(nameIndex * 7 + nameIndex / firstNames.count) % lastNames.count]
                nameIndex += 1
                let name = "\(first) \(last)"
                if usedNames.insert(name).inserted { return name }
            }
        }
        var phoneNumber = 200
        func nextPhone() -> String {
            defer { phoneNumber += 1 }
            return "+44 7700 900\(phoneNumber)"
        }

        // Давні постійні: прийшли ще до цього року; кожна шоста «пропала» 3–7 місяців тому
        for index in 0..<longTimeRegulars(for: profession) {
            let program = weightedProgram()
            let lost = index % 6 == 3
            addClient(name: nextName(), phone: nextPhone(), notes: nil, profile: Profile(
                program: program, weeks: rng.int(programs[program].weeks),
                join: -rng.int(380...900), stop: lost ? -rng.int(100...220) : futureDays, maxVisits: .max,
                preferred: rng.element(preferredTimes)
            ))
        }

        // Нові щомісяця: більшість лишається, частина приходить кілька разів, частина — один
        for monthsBack in (0..<12).reversed() {
            guard let monthDate = calendar.date(byAdding: .month, value: -monthsBack, to: today),
                  let month = calendar.dateInterval(of: .month, for: monthDate) else { continue }
            let monthNumber = calendar.component(.month, from: monthDate)
            let daysInMonth = calendar.range(of: .day, in: .month, for: monthDate)?.count ?? 30
            let monthOffset = calendar.dateComponents([.day], from: today, to: month.start).day ?? 0
            for _ in 0..<(newClientsByMonth[monthNumber] ?? 4) {
                let join = monthOffset + rng.int(0...(daysInMonth - 1))
                guard inRange(join) else { continue }
                let program = weightedProgram()
                let roll = rng.int(1...100)
                let weeks: Int
                let maxVisits: Int
                var stop = futureDays
                if roll <= 60 {
                    weeks = rng.int(programs[program].weeks)
                    maxVisits = .max
                    if rng.chance(0.12), join + 150 < -95 { stop = join + rng.int(60...150) }
                } else if roll <= 85 {
                    weeks = rng.int(8...12)
                    maxVisits = rng.int(2...4)
                } else {
                    weeks = 52
                    maxVisits = 1
                }
                addClient(name: nextName(), phone: nextPhone(), notes: nil, profile: Profile(
                    program: program, weeks: weeks, join: join, stop: stop, maxVisits: maxVisits,
                    preferred: rng.element(preferredTimes)
                ))
            }
        }

        // MARK: Візити

        var visitDays: [[Int]] = Array(repeating: [], count: profiles.count)

        func priceFactor(_ offset: Int) -> Double {
            // Рік тому ціни на ~10 % нижчі; росте поступово
            min(1, 0.9 + 0.1 * Double(offset + pastDays) / Double(pastDays))
        }

        func services(for client: Int, offset: Int) -> [(index: Int, price: Decimal)] {
            let program = programs[profiles[client].program]
            var picked = program.visits[visitDays[client].count % program.visits.count]
            let month = calendar.component(.month, from: date(offset))
            if month == 12, !picked.contains(seasonal), rng.chance(0.35) { picked.append(seasonal) }
            let factor = priceFactor(offset)
            return picked.filter { content.services.indices.contains($0) }.map { index in
                let service = content.services[index]
                let base = NSDecimalNumber(decimal: service.price ?? service.typicalPrice).doubleValue
                if service.price != nil {
                    return (index, Decimal(Int((base * factor).rounded())))
                }
                // Змінна ціна: залежить від довжини й складності, округлено до 5
                let value = base * factor * Double(rng.int(85...120)) / 100
                return (index, Decimal(max(5, Int((value / 5).rounded()) * 5)))
            }
        }

        func book(_ client: Int, offset: Int, minute: Int, picked: [(index: Int, price: Decimal)], minutes: Int, mayCancel: Bool) {
            let index = offset + pastDays
            booked[index].append((minute, minute + minutes))
            visitDays[client].append(offset)

            let start = calendar.date(byAdding: .minute, value: minute, to: date(offset)) ?? date(offset)
            let end = start.addingTimeInterval(Double(minutes) * 60)
            var status: AppointmentStatus = .active
            var refund: (amount: Decimal, reason: String)?
            var tip: Decimal?

            if end <= now {
                if mayCancel, rng.chance(0.03) {
                    status = .cancelled
                } else {
                    status = .completed
                    // Кожна сьома-восьма залишає чайові: 5–20 (сума — від дня й клієнтки,
                    // без нового виклику rng, щоб решта річних даних не зсунулась)
                    if rng.chance(0.15) { tip = Decimal([5, 10, 5, 15, 10, 20][abs(client + offset * 7) % 6]) }
                    if rng.chance(0.012) {
                        let total = picked.reduce(Decimal(0)) { $0 + $1.price }
                        let half = NSDecimalNumber(decimal: total).doubleValue / 2
                        refund = (total <= 20 ? total : Decimal(Int((half / 5).rounded()) * 5), rng.element(refundReasons))
                    }
                }
            } else if start >= now, mayCancel, rng.chance(0.025) {
                status = .cancelled
            }
            // Скасований звільняє час — на нього можна записати іншу
            if status == .cancelled {
                booked[index].removeLast()
            } else {
                activeCount[index] += 1
            }

            // У клієнтки з фото «до/після» нотатка — про те саме фарбування, що на фото
            // (і лише до візитів зі змінною ціною: для стрижки формула фарби зайва)
            var note = rng.chance(0.2) ? rng.element(content.visitNotes) : nil
            if note != nil, client < content.workPairs.count {
                let isColoring = picked.contains { content.services[$0.index].price == nil }
                note = isColoring ? content.workPairs[client].caption : nil
            }

            plan.visits.append(.init(
                client: client, start: start, minutes: minutes, services: picked, tip: tip, status: status,
                refund: refund, note: note
            ))
        }

        // Спершу ритм кожної: наступний візит через її кількість тижнів (± кілька днів)
        var nextVisit: [Int?] = profiles.map { profile in
            profile.join < -pastDays ? -pastDays + rng.int(0...(profile.weeks * 7)) : profile.join
        }
        let shifts = [0, 1, 2, -1, 3, -2, 4, 5, -3, 6, 7, 8]

        for offset in -pastDays...futureDays {
            for client in profiles.indices where nextVisit[client] == offset {
                let profile = profiles[client]
                guard offset <= profile.stop, visitDays[client].count < profile.maxVisits else {
                    nextVisit[client] = nil
                    continue
                }
                let picked = services(for: client, offset: offset)
                let minutes = picked.reduce(0) { $0 + content.services[$1.index].minutes }
                let lower = max(profile.join, -pastDays)
                var placed: Int?
                for shift in shifts {
                    let day = offset + shift
                    guard day >= lower, day <= futureDays, day <= profile.stop,
                          let minute = freeStart(day, minutes: minutes, preferred: profile.preferred) else { continue }
                    book(client, offset: day, minute: minute, picked: picked, minutes: minutes, mayCancel: true)
                    placed = day
                    break
                }

                // Сезонність: весною й у грудні частіше, у серпні дехто у відпустці
                var gap = profile.weeks * 7 + rng.int(-4...4)
                let base = placed ?? offset
                let month = calendar.component(.month, from: date(min(futureDays, base + gap)))
                if [12, 3, 4, 5].contains(month) { gap = gap * 85 / 100 }
                if month == 8, rng.chance(0.4) { gap += 14 }
                let next = base + max(14, gap)
                nextVisit[client] = next <= futureDays ? next : nil
            }
        }

        // Щоб у кожен робочий день було щонайменше 2 записи — «вільні» клієнтки на вільний час
        for offset in -pastDays...14 where isWork[offset + pastDays] {
            var attempts = 0
            while activeCount[offset + pastDays] < 2, attempts < 300 {
                attempts += 1
                // Спершу ті, хто давно не був; якщо таких немає — ближчі за датою
                let spacing = attempts <= 150 ? 12 : 6
                let client = rng.int(0...(profiles.count - 1))
                let profile = profiles[client]
                guard profile.join <= offset, profile.stop >= offset,
                      visitDays[client].allSatisfy({ abs($0 - offset) >= spacing }) else { continue }
                var picked = services(for: client, offset: offset)
                var minutes = picked.reduce(0) { $0 + content.services[$1.index].minutes }
                if freeStart(offset, minutes: minutes, preferred: profile.preferred) == nil, let first = picked.first {
                    // Довга послуга не влазить — коротка (стрижка, корекція)
                    let short = content.services.indices.min { content.services[$0].minutes < content.services[$1].minutes } ?? first.index
                    picked = [(short, content.services[short].price ?? content.services[short].typicalPrice)]
                    minutes = content.services[short].minutes
                }
                guard let minute = freeStart(offset, minutes: minutes, preferred: profile.preferred) else { continue }
                book(client, offset: offset, minute: minute, picked: picked, minutes: minutes, mayCancel: false)
            }
        }

        plan.visits.sort { $0.start < $1.start }
        plan.dayOffs = offDays.filter(inRange).sorted().map(date)
        plan.myTime = myTimeBlocks.map { block in
            let day = date(block.offset)
            return (
                calendar.date(byAdding: .minute, value: block.start, to: day) ?? day,
                calendar.date(byAdding: .minute, value: block.end, to: day) ?? day,
                block.note
            )
        }
        return plan
    }
}
