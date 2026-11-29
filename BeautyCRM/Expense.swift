//
//  Expense.swift
//  BeautyCRM
//
//  Витрата майстра: оренда, матеріали, навчання…
//  Аналітика віднімає витрати від доходу — так видно чистий прибуток.
//  На сервері — таблиця `expenses` (supabase/migrations/20261129120000_expenses.sql).
//

import Foundation
import SwiftData


enum ExpenseCategory: String, CaseIterable, Identifiable, Codable {

    case materials
    case tools
    case rent
    case education
    case marketing
    case other

    var id: String { rawValue }

    // Ключ у Localizable.strings
    var titleKey: String { "expenses.category.\(rawValue)" }

    var systemImage: String {
        switch self {
        case .materials: return "drop"
        case .tools: return "scissors"
        case .rent: return "house"
        case .education: return "graduationcap"
        case .marketing: return "megaphone"
        case .other: return "ellipsis.circle"
        }
    }
}


@Model
final class Expense: SyncTrackable {

    var id: UUID

    var userID: String

    // Сума завжди додатна; вводиться через MoneyField
    var amount: Decimal

    // Назва за бажанням: «Фарба Wella», «Оренда крісла»
    var title: String

    // Рядком, щоб нова категорія в майбутньому не ламала старі дані
    var categoryRaw: String

    // День витрати (початок дня)
    var date: Date

    var createdAt: Date

    // MARK: - SYNC

    var workspaceID: UUID? = nil
    var updatedAt: Date? = nil
    var deletedAt: Date? = nil

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    init(
        userID: String,
        amount: Decimal,
        title: String = "",
        category: ExpenseCategory,
        date: Date,
        calendar: Calendar = .current
    ) {
        self.id = UUID()
        self.userID = userID
        self.amount = amount
        self.title = title
        self.categoryRaw = category.rawValue
        self.date = calendar.startOfDay(for: date)
        self.createdAt = Date()
    }
}
