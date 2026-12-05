//
//  ExpenseAnalytics.swift
//  BeautyCRM
//
//  Розрахунки вкладок «Витрати» і «Прибуток» в Аналітиці — без SwiftUI, перевіряються тестами.
//  Прибуток = дохід (завершені записи, як у вкладці «Доходи») − витрати за той самий період.
//

import Foundation


// Скільки пішло на одну категорію
struct ExpenseCategoryTotal: Equatable, Identifiable {

    var id: String { category.rawValue }

    let category: ExpenseCategory
    let amount: Decimal
    // Частка від усіх витрат періоду, 0…1
    let share: Double
    let count: Int
}


struct ExpenseSummary {

    let interval: DateInterval
    let total: Decimal
    // Від більшої суми до меншої
    let byCategory: [ExpenseCategoryTotal]
    // Новіші зверху
    let items: [Expense]
    // Стовпчик на кожен день (тиждень, місяць) або місяць (рік); `revenue` — сума витрат
    let chart: [AnalyticsChartItem]
}


struct ProfitSummary: Equatable {

    // Дохід разом із чайовими: це теж гроші майстра
    let revenue: Decimal
    // Скільки з доходу — чайові (показуємо окремим рядком)
    let tips: Decimal
    let expenses: Decimal
    // Може бути від'ємним — місяць у мінусі
    let profit: Decimal
    // Скільки відсотків доходу лишається; nil — доходу немає, ділити нема на що
    let marginPercent: Int?
    // Скільки відсотків доходу з'їли витрати; nil — доходу немає
    let expensePercent: Int?
    // Прибуток по днях (місяцях); `revenue` — прибуток, може бути від'ємним
    let chart: [ProfitChartPoint]
}


struct ProfitChartPoint: Equatable {
    let date: Date
    // Дохід − витрати за цей день (місяць)
    let profit: Decimal
    // Для графіка: дохід угору, витрати вниз
    let revenue: Decimal
    let expenses: Decimal
}


extension AnalyticsEngine {


    // MARK: - EXPENSES

    static func expenseSummary(
        expenses: [Expense],
        userID: String,
        period: AnalyticsPeriod,
        interval: DateInterval,
        calendar: Calendar
    ) -> ExpenseSummary {

        let own = expenses
            .filter {
                $0.userID == userID
                    && $0.deletedAt == nil
                    && $0.date >= interval.start
                    && $0.date < interval.end
            }
            .sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }

        let total = own.reduce(Decimal(0)) { $0 + $1.amount }

        var grouped: [ExpenseCategory: (amount: Decimal, count: Int)] = [:]
        for expense in own {
            grouped[expense.category, default: (0, 0)].amount += expense.amount
            grouped[expense.category, default: (0, 0)].count += 1
        }

        let order = ExpenseCategory.allCases
        let byCategory = grouped
            .map { category, value in
                ExpenseCategoryTotal(
                    category: category,
                    amount: value.amount,
                    share: total > 0 ? (value.amount / total).doubleValue : 0,
                    count: value.count
                )
            }
            .sorted {
                $0.amount != $1.amount
                    ? $0.amount > $1.amount
                    : (order.firstIndex(of: $0.category) ?? 0) < (order.firstIndex(of: $1.category) ?? 0)
            }

        return ExpenseSummary(
            interval: interval,
            total: total,
            byCategory: byCategory,
            items: own,
            chart: buckets(
                own.map { ($0.date, $0.amount) },
                period: period,
                interval: interval,
                calendar: calendar
            )
        )
    }


    // MARK: - PROFIT

    // Обидва звіти мають бути за той самий період (однакові стовпчики графіка)
    static func profit(
        revenue: AnalyticsSummary,
        expenses: ExpenseSummary
    ) -> ProfitSummary {

        let income = revenue.revenue + revenue.tips.total
        let profit = income - expenses.total

        func percent(_ value: Decimal) -> Int? {
            guard income > 0 else { return nil }
            return Int((value / income * 100).doubleValue.rounded())
        }

        let spentByDate = Dictionary(
            expenses.chart.map { ($0.date, $0.revenue) },
            uniquingKeysWith: +
        )

        return ProfitSummary(
            revenue: income,
            tips: revenue.tips.total,
            expenses: expenses.total,
            profit: profit,
            marginPercent: percent(profit),
            expensePercent: percent(expenses.total),
            chart: revenue.chart.map {
                let spent = spentByDate[$0.date] ?? 0
                let earned = $0.revenue + $0.tips
                return ProfitChartPoint(date: $0.date, profit: earned - spent, revenue: earned, expenses: spent)
            }
        )
    }


    // MARK: - BUCKETS

    // Суми по днях (тиждень, місяць) або місяцях (рік), включно з порожніми
    static func buckets(
        _ entries: [(date: Date, amount: Decimal)],
        period: AnalyticsPeriod,
        interval: DateInterval,
        calendar: Calendar
    ) -> [AnalyticsChartItem] {

        let unit: Calendar.Component = period == .year ? .month : .day

        var sums: [Date: (amount: Decimal, count: Int)] = [:]
        for entry in entries {
            guard let bucket = calendar.dateInterval(of: unit, for: entry.date)?.start else {
                continue
            }
            sums[bucket, default: (0, 0)].amount += entry.amount
            sums[bucket, default: (0, 0)].count += 1
        }

        var items: [AnalyticsChartItem] = []
        var date = interval.start

        while date < interval.end {
            let bucket = sums[date] ?? (0, 0)
            items.append(AnalyticsChartItem(date: date, revenue: bucket.amount, count: bucket.count))
            guard let next = calendar.date(byAdding: unit, value: 1, to: date) else {
                break
            }
            date = next
        }

        return items
    }
}
