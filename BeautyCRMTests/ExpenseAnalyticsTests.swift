//
//  ExpenseAnalyticsTests.swift
//  BeautyCRMTests
//
//  Вкладки «Витрати» і «Прибуток» в Аналітиці: що потрапляє в період, категорії, чистий прибуток і маржа.
//

import XCTest
@testable import BeautyCRM

@MainActor
final class ExpenseAnalyticsTests: XCTestCase {

    private typealias F = AuditFixtures

    private let calendar = AnalyticsEngine.calendar()


    // MARK: - HELPERS

    private func expense(
        _ date: Date,
        _ amount: Decimal,
        _ category: ExpenseCategory = .materials,
        userID: String = F.userID
    ) -> Expense {
        Expense(userID: userID, amount: amount, title: "", category: category, date: date, calendar: calendar)
    }

    private func done(_ start: Date, price: Decimal) -> Appointment {
        let appointment = Appointment(
            userID: F.userID, clientID: UUID(), clientName: "Demo Client",
            startDate: start, duration: 60
        )
        AppointmentEngine.complete(appointment: appointment, finalServicePrices: [:])
        appointment.finalPrice = price
        return appointment
    }

    private func interval(_ period: AnalyticsPeriod) throws -> DateInterval {
        try XCTUnwrap(
            AnalyticsEngine.interval(
                for: period, reference: F.date(2026, 11, 4, 12), month: 11, year: 2026, calendar: calendar
            )
        )
    }

    private func expenses(_ items: [Expense], period: AnalyticsPeriod = .month) throws -> ExpenseSummary {
        AnalyticsEngine.expenseSummary(
            expenses: items, userID: F.userID, period: period, interval: try interval(period), calendar: calendar
        )
    }

    private func revenue(_ items: [Appointment], period: AnalyticsPeriod = .month) throws -> AnalyticsSummary {
        AnalyticsEngine.summary(
            appointments: items, userID: F.userID, clientNames: [:], serviceNames: [:],
            period: period, interval: try interval(period), calendar: calendar, now: F.date(2030, 1, 1, 12)
        )
    }


    // MARK: - EXPENSES

    func testOnlyOwnLiveExpensesOfThePeriodCount() throws {
        let deleted = expense(F.date(2026, 11, 10, 12), 1000)
        deleted.markDeleted()

        let result = try expenses([
            expense(F.date(2026, 10, 31, 12), 7),                          // жовтень
            expense(F.date(2026, 11, 1, 0), 10),                           // перший день
            expense(F.date(2026, 11, 30, 23, 59), 20),                     // останній день
            expense(F.date(2026, 12, 1, 0), 30),                           // грудень
            expense(F.date(2026, 11, 10, 12), 500, userID: "someone-else"),
            deleted
        ])

        XCTAssertEqual(result.total, 30)
        XCTAssertEqual(result.items.count, 2)
        XCTAssertEqual(result.chart.count, 30)
        XCTAssertEqual(result.chart.first?.revenue, 10)
        XCTAssertEqual(result.chart.last?.revenue, 20)
    }

    func testNewestFirstAndCategoriesByAmount() throws {
        let result = try expenses([
            expense(F.date(2026, 11, 1, 9), 400, .rent),
            expense(F.date(2026, 11, 8, 9), 85, .materials),
            expense(F.date(2026, 11, 20, 9), 15, .materials),
            expense(F.date(2026, 11, 3, 9), 100, .marketing)
        ])

        XCTAssertEqual(result.items.map(\.amount), [15, 85, 100, 400])
        XCTAssertEqual(result.byCategory.map(\.category), [.rent, .materials, .marketing])
        XCTAssertEqual(result.byCategory.map(\.amount), [400, 100, 100])
        XCTAssertEqual(result.byCategory[1].count, 2)
        XCTAssertEqual(result.byCategory.first?.share ?? 0, 2.0 / 3.0, accuracy: 0.0001)
    }

    func testYearChartSumsByMonth() throws {
        let result = try expenses([
            expense(F.date(2026, 3, 1, 9), 400, .rent),
            expense(F.date(2026, 3, 15, 9), 50),
            expense(F.date(2026, 11, 2, 9), 80)
        ], period: .year)

        XCTAssertEqual(result.chart.count, 12)
        XCTAssertEqual(result.chart[2].revenue, 450)
        XCTAssertEqual(result.chart[2].count, 2)
        XCTAssertEqual(result.chart[10].revenue, 80)
    }

    func testCategoryFromUnknownRawValueIsOther() {
        let item = expense(F.date(2026, 11, 2, 9), 5)
        item.categoryRaw = "future-category"
        XCTAssertEqual(item.category, .other)
    }


    // MARK: - PROFIT

    func testProfitIsRevenueMinusExpensesWithMargin() throws {
        let profit = AnalyticsEngine.profit(
            revenue: try revenue([
                done(F.date(2026, 11, 2, 10), price: 1500),
                done(F.date(2026, 11, 5, 10), price: 1060)
            ]),
            expenses: try expenses([
                expense(F.date(2026, 11, 2, 9), 400, .rent),
                expense(F.date(2026, 11, 20, 9), 320)
            ])
        )

        XCTAssertEqual(profit.revenue, 2560)
        XCTAssertEqual(profit.expenses, 720)
        XCTAssertEqual(profit.profit, 1840)
        XCTAssertEqual(profit.marginPercent, 72)
        XCTAssertEqual(profit.expensePercent, 28)

        XCTAssertEqual(profit.chart.count, 30)
        XCTAssertEqual(profit.chart[1].profit, 1100)   // 2 листопада: 1500 − 400
        XCTAssertEqual(profit.chart[19].profit, -320)  // 20 листопада: лише витрата
        XCTAssertEqual(profit.chart[1].revenue, 1500)
        XCTAssertEqual(profit.chart[1].expenses, 400)
        XCTAssertEqual(profit.chart[19].revenue, 0)
        XCTAssertEqual(profit.chart[19].expenses, 320)
    }

    func testLossAndNoRevenue() throws {
        let loss = AnalyticsEngine.profit(
            revenue: try revenue([done(F.date(2026, 11, 2, 10), price: 100)]),
            expenses: try expenses([expense(F.date(2026, 11, 2, 9), 150)])
        )
        XCTAssertEqual(loss.profit, -50)
        XCTAssertEqual(loss.marginPercent, -50)

        let empty = AnalyticsEngine.profit(
            revenue: try revenue([]),
            expenses: try expenses([expense(F.date(2026, 11, 2, 9), 150)])
        )
        XCTAssertEqual(empty.profit, -150)
        XCTAssertNil(empty.marginPercent)
        XCTAssertNil(empty.expensePercent)
    }
}
