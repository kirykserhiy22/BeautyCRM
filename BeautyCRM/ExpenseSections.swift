//
//  ExpenseSections.swift
//  BeautyCRM
//
//  Вкладки Аналітики «Витрати» і «Прибуток» (перемикач «Доходи | Витрати | Прибуток»).
//  Числа рахує AnalyticsEngine (ExpenseAnalytics.swift); графік і вибір стовпчика дає AnalyticsView,
//  щоб він поводився так само, як у «Доходах».
//

import SwiftUI


enum AnalyticsSection: String, CaseIterable, Identifiable {

    case income
    case expenses
    case profit

    var id: String { rawValue }

    var titleKey: String { "analytics.section.\(rawValue)" }

    var systemImage: String {
        switch self {
        case .income: return "chart.line.uptrend.xyaxis"
        case .expenses: return "chart.line.downtrend.xyaxis"
        case .profit: return "sparkles"
        }
    }
}


// MARK: - SECTION PICKER

struct AnalyticsSectionPicker: View {

    @Binding var selection: AnalyticsSection

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        HStack(spacing: 2) {

            ForEach(AnalyticsSection.allCases) { section in

                let isSelected = selection == section

                Button {
                    withAnimation(.easeOut(duration: 0.2)) {
                        selection = section
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: section.systemImage)
                            .font(.caption.weight(.semibold))
                        Text(localization.localizedString(for: section.titleKey))
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundColor(isSelected ? .white : colors.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(isSelected ? colors.buttonPrimary : Color.clear)
                    .clipShape(Capsule())
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("analytics.section.\(section.rawValue)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(colors.card)
        .clipShape(Capsule())
    }
}


// MARK: - EXPENSES TAB

struct ExpensesTabView<ChartView: View>: View {

    let summary: ExpenseSummary
    // «Листопад», «2026», «2–8 лист.»
    let periodTitle: String
    // Стовпчик графіка, на який натиснули
    let selected: AnalyticsChartItem?
    let selectionTitle: (Date) -> String
    let chart: ChartView
    let onAdd: () -> Void
    let onEdit: (Expense) -> Void
    let onDelete: (Expense) -> Void

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var currency: CurrencyManager

    // Витрата, яку просять видалити (чекає підтвердження)
    @State private var pendingDelete: Expense?

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private func localized(_ key: String) -> String {
        localization.localizedString(for: key)
    }

    var body: some View {

        if summary.items.isEmpty {
            ExpensesEmptyCard(periodTitle: periodTitle, onAdd: onAdd)
        } else {
            totalCard

            ServiceDonutCard(
                slices: slices,
                periodTitle: periodTitle,
                titleKey: "expenses.byCategory",
                identifier: "expenses.byCategory"
            )
            .id(slices.map(\.id).joined() + periodTitle)

            listCard
        }
    }


    private var totalCard: some View {

        VStack(alignment: .leading, spacing: 4) {

            HStack(alignment: .top) {
                Text(selected.map { selectionTitle($0.date) } ?? "\(periodTitle) · \(localized("expenses.spent"))")
                    .font(.subheadline)
                    .foregroundColor(colors.textSecondary)
                Spacer()
                ExpenseAddButton(onAdd: onAdd)
            }

            Text(currency.format(selected?.revenue ?? summary.total))
                .font(.system(size: 36, weight: .bold))
                .foregroundColor(colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier("expenses.total")

            chart
                .padding(.top, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(colors.card)
        .cornerRadius(24)
    }


    private var slices: [AnalyticsServiceSlice] {
        summary.byCategory.map {
            AnalyticsServiceSlice(
                id: $0.category.rawValue,
                name: localized($0.category.titleKey),
                revenue: $0.amount,
                share: $0.share,
                count: $0.count,
                isOther: false
            )
        }
    }


    // Кожна витрата — окрема картка: тап або «…» → «Редагувати» відкриває форму, «Видалити» — з підтвердженням
    private var listCard: some View {

        VStack(alignment: .leading, spacing: 10) {

            Text(localized("expenses.list"))
                .font(.headline)
                .foregroundColor(colors.textPrimary)
                .padding(.horizontal, 4)
                .padding(.top, 4)

            ForEach(summary.items) { expense in

                HStack(spacing: 4) {

                    Button {
                        onEdit(expense)
                    } label: {
                        row(expense)
                    }
                    .buttonStyle(.plain)

                    Menu {
                        Button {
                            onEdit(expense)
                        } label: {
                            Label(localized("expenses.editAction"), systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            pendingDelete = expense
                        } label: {
                            Label(localized("expenses.delete"), systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.body.weight(.semibold))
                            .foregroundColor(colors.textSecondary)
                            .frame(width: 36, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("expense.menu")
                }
                .padding(.leading, 14)
                .padding(.trailing, 6)
                .padding(.vertical, 6)
                .background(colors.card)
                .cornerRadius(18)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityIdentifier("expenses.list")
        .confirmationDialog(
            localized("expenses.delete.confirm"),
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { expense in
            Button(localized("expenses.delete"), role: .destructive) {
                onDelete(expense)
                pendingDelete = nil
            }
        }
    }


    private func row(_ expense: Expense) -> some View {

        HStack(spacing: 12) {

            Image(systemName: expense.category.systemImage)
                .font(.subheadline)
                .foregroundColor(colors.accent)
                .frame(width: 36, height: 36)
                .background(colors.accent.opacity(0.15))
                .clipShape(RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 2) {
                Text(expense.title.isEmpty ? localized(expense.category.titleKey) : expense.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(colors.textPrimary)
                    .lineLimit(1)
                Text(detail(expense))
                    .font(.caption)
                    .foregroundColor(colors.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(currency.format(expense.amount))
                .font(.subheadline.weight(.semibold))
                .foregroundColor(colors.textPrimary)
                .monospacedDigit()
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }


    // «Матеріали · 24 лист.»; без назви категорія вже в заголовку
    private func detail(_ expense: Expense) -> String {
        let date = AppFormatting.template("dMMM", expense.date, locale: localization.locale)
        return expense.title.isEmpty ? date : "\(localized(expense.category.titleKey)) · \(date)"
    }
}


// MARK: - PROFIT TAB

struct ProfitTabView<ChartView: View>: View {

    let profit: ProfitSummary
    let periodTitle: String
    let chartTitleKey: String
    let selected: ProfitChartPoint?
    let selectionTitle: (Date) -> String
    let chart: ChartView
    let onAdd: () -> Void

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var currency: CurrencyManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private func localized(_ key: String) -> String {
        localization.localizedString(for: key)
    }

    var body: some View {

        HStack(alignment: .top, spacing: 12) {
            profitTile
            marginTile
        }

        if profit.expenses == 0 {
            ExpensesEmptyCard(periodTitle: periodTitle, onAdd: onAdd)
        }

        if profit.revenue != 0 || profit.expenses != 0 {
            chartCard
            splitCard
        }
    }


    private var profitTile: some View {

        VStack(alignment: .leading, spacing: 6) {

            Text(selected.map { selectionTitle($0.date) } ?? localized("profit.net"))
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Text(currency.format(selected?.profit ?? profit.profit))
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("profit.net")

            Text("\(currency.format(selected?.revenue ?? profit.revenue)) − \(currency.format(selected?.expenses ?? profit.expenses))")
                .font(.caption)
                .foregroundColor(.white.opacity(0.85))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .padding()
        .background(colors.buttonPrimary)
        .cornerRadius(20)
    }


    private var marginTile: some View {

        VStack(alignment: .leading, spacing: 6) {

            Text(localized("profit.margin"))
                .font(.subheadline)
                .foregroundColor(colors.textSecondary)

            Text(profit.marginPercent.map(percent) ?? "—")
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(colors.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("profit.margin")

            Text(localized("profit.margin.hint"))
                .font(.caption)
                .foregroundColor(colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .padding()
        .background(colors.card)
        .cornerRadius(20)
    }


    private var chartCard: some View {

        VStack(alignment: .leading, spacing: 12) {

            VStack(alignment: .leading, spacing: 2) {
                Text(localized(chartTitleKey))
                    .font(.headline)
                    .foregroundColor(colors.textPrimary)
                Text(localized("profit.chart.hint"))
                    .font(.caption)
                    .foregroundColor(colors.textSecondary)
            }

            chart
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(colors.card)
        .cornerRadius(18)
    }


    // «Куди йдуть гроші»: смужка витрати / чистими і три рядки
    private var splitCard: some View {

        let spentShare = profit.revenue > 0
            ? min(max((profit.expenses / profit.revenue).doubleValue, 0), 1)
            : (profit.expenses > 0 ? 1 : 0)

        return VStack(alignment: .leading, spacing: 12) {

            Text(localized("profit.split"))
                .font(.headline)
                .foregroundColor(colors.textPrimary)

            GeometryReader { geometry in
                HStack(spacing: 2) {
                    if spentShare > 0 {
                        Capsule()
                            .fill(colors.textSecondary.opacity(0.45))
                            .frame(width: max(geometry.size.width * spentShare - 1, 6))
                    }
                    if spentShare < 1 {
                        Capsule().fill(colors.accent)
                    }
                }
            }
            .frame(height: 10)

            VStack(spacing: 8) {
                splitRow(
                    color: colors.textPrimary.opacity(0.25),
                    title: "profit.split.revenue",
                    percent: profit.revenue > 0 ? 100 : nil,
                    amount: profit.revenue
                )
                if profit.tips > 0 {
                    Text(String(format: localized("profit.split.tipsIncluded"), currency.format(profit.tips)))
                        .font(.caption)
                        .foregroundColor(colors.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 20)
                        .accessibilityIdentifier("profit.tips")
                }
                splitRow(
                    color: colors.textSecondary.opacity(0.45),
                    title: "profit.split.expenses",
                    percent: profit.expensePercent,
                    amount: profit.expenses
                )
                splitRow(
                    color: colors.accent,
                    title: "profit.split.net",
                    percent: profit.marginPercent,
                    amount: profit.profit,
                    highlighted: true
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(colors.card)
        .cornerRadius(18)
    }


    private func splitRow(
        color: Color,
        title: String,
        percent value: Int?,
        amount: Decimal,
        highlighted: Bool = false
    ) -> some View {

        HStack(spacing: 10) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
            Text(localized(title))
                .font(.subheadline)
                .foregroundColor(colors.textPrimary)
            Spacer(minLength: 8)
            Text([value.map(percent), currency.format(amount)].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline.weight(highlighted ? .semibold : .regular))
                .foregroundColor(highlighted ? colors.accent : colors.textSecondary)
                .monospacedDigit()
        }
    }


    private func percent(_ value: Int) -> String {
        (Double(value) / 100).formatted(.percent.locale(localization.locale))
    }
}


// MARK: - SHARED

// Кругла кнопка «+ Додати» у картці витрат
struct ExpenseAddButton: View {

    let onAdd: () -> Void

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {
        Button(action: onAdd) {
            Label(localization.localizedString(for: "expenses.add.short"), systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(colors.buttonPrimary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("expenses.add")
    }
}


// Витрат за період ще немає: пояснення і кнопка
struct ExpensesEmptyCard: View {

    let periodTitle: String
    let onAdd: () -> Void

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        VStack(spacing: 10) {

            Image(systemName: "receipt")
                .font(.system(size: 34))
                .foregroundColor(colors.accent)

            Text(String(format: localization.localizedString(for: "expenses.empty.title"), periodTitle))
                .font(.headline)
                .foregroundColor(colors.textPrimary)
                .multilineTextAlignment(.center)

            Text(localization.localizedString(for: "expenses.empty.message"))
                .font(.subheadline)
                .foregroundColor(colors.textSecondary)
                .multilineTextAlignment(.center)

            Button(action: onAdd) {
                Label(localization.localizedString(for: "expenses.add"), systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(colors.buttonPrimary)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 4)
            .accessibilityIdentifier("expenses.empty.add")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .padding(.horizontal)
        .background(colors.card)
        .cornerRadius(18)
    }
}
