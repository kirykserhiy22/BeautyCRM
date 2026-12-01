//
//  MyTimeBlock.swift
//  BeautyCRM
//
//  «Мій час»: майстер закриває години для своїх справ (лікар, навчання, особисте).
//  Як вихідний, але лише проміжок дня і з нотаткою для себе. Клієнтам не видно.
//

import Foundation
import SwiftData

@Model
final class MyTimeBlock: SyncTrackable {

    var id: UUID

    var userID: String

    var start: Date

    var end: Date

    // Календарний день рядком «2026-12-07», як у DayOff: групування не залежить від часового поясу
    var dayKey: String = ""

    // Нотатка для себе: «Особисте», «Навчання» або свій текст. Може бути порожньою
    var note: String = ""

    var createdAt: Date

    // MARK: - SYNC

    var workspaceID: UUID? = nil
    var updatedAt: Date? = nil
    var deletedAt: Date? = nil

    init(
        userID: String,
        start: Date,
        end: Date,
        note: String = "",
        calendar: Calendar = .current
    ) {
        self.id = UUID()
        self.userID = userID
        self.start = start
        self.end = end
        self.note = note
        self.dayKey = DayOff.key(for: start, calendar: calendar)
        self.createdAt = Date()
    }

    // Змінити час: dayKey оновлюється разом із початком
    func setTime(start: Date, end: Date, calendar: Calendar = .current) {
        self.start = start
        self.end = end
        self.dayKey = DayOff.key(for: start, calendar: calendar)
    }

    func overlaps(start: Date, end: Date) -> Bool {
        self.start < end && start < self.end
    }

    var duration: TimeInterval { max(0, end.timeIntervalSince(start)) }
}

// Готові нотатки-чипи: нейтральні, підходять будь-якому майстру
enum MyTimePreset: String, CaseIterable, Identifiable {
    case personal
    case appointment
    case study
    case rest

    var id: String { rawValue }

    var titleKey: String { "myTime.preset.\(rawValue)" }

    var icon: String {
        switch self {
        case .personal: return "person"
        case .appointment: return "clock.badge.checkmark"
        case .study: return "graduationcap"
        case .rest: return "cup.and.saucer"
        }
    }
}
