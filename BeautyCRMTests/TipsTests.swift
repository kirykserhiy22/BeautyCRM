//
//  TipsTests.swift
//  BeautyCRMTests
//
//  Чайові: окремо від оплати послуг і повернень; своя картка в Аналітиці,
//  але в «Прибутку» входять у дохід; «День завершено»; демо-дані.
//

import XCTest
@testable import BeautyCRM

@MainActor
final class TipsTests: XCTestCase {

    private typealias F = AuditFixtures

    private let calendar = AnalyticsEngine.calendar()
    private let cut = UUID()

    private func completed(_ start: Date, price: Decimal = 100, tip: Decimal? = nil) -> Appointment {
        let appointment = F.appointment(start: start, minutes: 60)
        appointment.services = [AppointmentServiceItem(serviceID: cut, serviceName: "Cut", plannedPrice: price)]
        AppointmentEngine.complete(appointment: appointment, finalServicePrices: [:], tip: tip)
        return appointment
    }

    private func summary(_ items: [Appointment], month: Int = 11) throws -> AnalyticsSummary {
        let interval = try XCTUnwrap(
            AnalyticsEngine.interval(for: .month, reference: F.date(2026, month, 4, 12), month: month, year: 2026, calendar: calendar)
        )
        return AnalyticsEngine.summary(
            appointments: items, userID: F.userID, clientNames: [:], serviceNames: [:],
            period: .month, interval: interval, calendar: calendar, now: F.date(2030, 1, 1, 12)
        )
    }


    // MARK: - ENGINE

    func testCompleteStoresTipSeparatelyFromPrice() {
        let appointment = completed(F.date(2026, 11, 4, 10), price: 100, tip: 15)

        XCTAssertEqual(appointment.finalPrice, 100, "Чайові не входять в оплату послуг")
        XCTAssertEqual(appointment.netPrice, 100)
        XCTAssertEqual(appointment.tipAmount, 15)
    }

    func testZeroOrMissingTipMeansNoTip() {
        XCTAssertNil(completed(F.date(2026, 11, 4, 10), tip: 0).tipAmount)
        XCTAssertNil(completed(F.date(2026, 11, 4, 12)).tipAmount)
    }

    func testSetTipFixesAndRemovesTipOnlyOnCompleted() throws {
        let appointment = completed(F.date(2026, 11, 4, 10), tip: 10)

        try AppointmentEngine.setTip(appointment: appointment, amount: 25).get()
        XCTAssertEqual(appointment.tipAmount, 25)
        XCTAssertEqual(appointment.finalPrice, 100)

        try AppointmentEngine.setTip(appointment: appointment, amount: nil).get()
        XCTAssertNil(appointment.tipAmount)

        let active = F.appointment(start: F.date(2026, 11, 5, 10), minutes: 60)
        guard case .failure(.invalidStatus) = AppointmentEngine.setTip(appointment: active, amount: 5) else {
            return XCTFail("Чайові — лише в завершеному записі")
        }
        XCTAssertNil(active.tipAmount)
    }

    func testRefundDoesNotTouchTip() throws {
        let appointment = completed(F.date(2026, 11, 4, 10), price: 100, tip: 20)

        // Повернути можна не більше за оплату послуг — чайові сюди не додаються
        guard case .failure(.refundTooLarge) = AppointmentEngine.refund(appointment: appointment, amount: 110, reason: nil) else {
            return XCTFail("Повернення більше за оплату послуг")
        }

        try AppointmentEngine.refund(appointment: appointment, amount: 40, reason: nil).get()
        XCTAssertEqual(appointment.netPrice, 60)
        XCTAssertEqual(appointment.tipAmount, 20)
    }

    func testReopenClearsTip() throws {
        let appointment = completed(F.date(2026, 11, 4, 10), tip: 20)
        try AppointmentEngine.reopen(appointment: appointment, existingAppointments: [appointment]).get()
        XCTAssertNil(appointment.tipAmount)
    }

    func testEditCompletedKeepsTip() throws {
        let appointment = completed(F.date(2026, 11, 4, 10), tip: 20)
        try AppointmentEngine.editCompleted(appointment: appointment, finalServicePrices: [cut: 80]).get()
        XCTAssertEqual(appointment.finalPrice, 80)
        XCTAssertEqual(appointment.tipAmount, 20)
    }


    // MARK: - ANALYTICS

    func testTipsAreSeparateFromRevenueAndChart() throws {
        let result = try summary([
            completed(F.date(2026, 11, 4, 10), price: 100, tip: 10),
            completed(F.date(2026, 11, 4, 12), price: 100, tip: 30),
            completed(F.date(2026, 11, 5, 10), price: 100),
            completed(F.date(2026, 10, 20, 10), price: 100, tip: 500)    // жовтень
        ])

        XCTAssertEqual(result.revenue, 300, "Дохід — лише послуги")
        XCTAssertEqual(result.averageCheck, 100)
        XCTAssertEqual(result.chart.reduce(Decimal(0)) { $0 + $1.revenue }, 300)

        XCTAssertEqual(result.tips.total, 40)
        XCTAssertEqual(result.tips.count, 2)
        XCTAssertEqual(result.tips.average, 20)
        XCTAssertEqual(result.chart.reduce(Decimal(0)) { $0 + $1.tips }, 40)
        XCTAssertEqual(result.tips.comparison?.percent, -92, "40 проти 500 у жовтні")
    }

    func testNoTipsGiveEmptyTipsAndNoComparison() throws {
        let result = try summary([completed(F.date(2026, 11, 4, 10))])
        XCTAssertEqual(result.tips, AnalyticsTips(total: 0, count: 0, average: 0, comparison: nil))
    }

    func testProfitCountsTipsAsIncome() throws {
        let revenue = try summary([
            completed(F.date(2026, 11, 4, 10), price: 100, tip: 20),
            completed(F.date(2026, 11, 5, 10), price: 80)
        ])
        let interval = try XCTUnwrap(
            AnalyticsEngine.interval(for: .month, reference: F.date(2026, 11, 4, 12), month: 11, year: 2026, calendar: calendar)
        )
        let expenses = AnalyticsEngine.expenseSummary(
            expenses: [Expense(userID: F.userID, amount: 50, title: "", category: .materials,
                               date: F.date(2026, 11, 4, 12), calendar: calendar)],
            userID: F.userID, period: .month, interval: interval, calendar: calendar
        )

        let profit = AnalyticsEngine.profit(revenue: revenue, expenses: expenses)

        XCTAssertEqual(profit.revenue, 200, "Послуги 180 + чайові 20")
        XCTAssertEqual(profit.tips, 20)
        XCTAssertEqual(profit.profit, 150)
        XCTAssertEqual(profit.marginPercent, 75)

        let day = try XCTUnwrap(profit.chart.first { calendar.isDate($0.date, inSameDayAs: F.date(2026, 11, 4, 12)) })
        XCTAssertEqual(day.revenue, 120)
        XCTAssertEqual(day.profit, 70)
    }


    // MARK: - DAY COMPLETE

    func testDayCompleteShowsTipsApartFromEarned() {
        let now = F.date(2026, 11, 4, 20)
        let summary = DayComplete.summary(
            appointments: [
                completed(F.date(2026, 11, 4, 10), price: 100, tip: 15),
                completed(F.date(2026, 11, 4, 12), price: 50)
            ],
            now: now
        )
        XCTAssertEqual(summary.earned, 150)
        XCTAssertEqual(summary.tips, 15)
    }


    // MARK: - DEMO

    func testDemoYearHasTipsOnSomeCompletedVisitsOnly() {
        let plan = DemoYear.plan(content: .forProfession(.hairStylist), profession: .hairStylist, now: F.date(2026, 11, 4, 12))
        let completed = plan.visits.filter { $0.status == .completed }
        let tipped = completed.filter { $0.tip != nil }

        XCTAssertFalse(tipped.isEmpty)
        XCTAssertLessThan(tipped.count, completed.count / 3, "Чайові — у частини записів")
        XCTAssertTrue(plan.visits.filter { $0.status != .completed }.allSatisfy { $0.tip == nil })
        XCTAssertTrue(tipped.allSatisfy { ($0.tip ?? 0) >= 5 && ($0.tip ?? 0) <= 20 })
    }
}
