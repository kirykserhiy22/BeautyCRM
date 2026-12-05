//
//  TipsCard.swift
//  BeautyCRM
//
//  Картка «Чайові» в Аналітиці (вкладка «Доходи»): скільки майстер отримав чайовими
//  за період — окремо від доходу за послуги, який показує графік.
//

import SwiftUI


struct TipsCard: View {

    let tips: AnalyticsTips
    // Усі завершені записи періоду: «18 із 42 записів»
    let appointmentCount: Int
    // «Грудень», «2026»…
    let periodTitle: String
    // Готовий текст порівняння («+12% до листопада») або nil
    let comparisonText: String?

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var currency: CurrencyManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 4) {

            HStack(spacing: 10) {
                Image(systemName: "heart")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(colors.accent)
                    .frame(width: 32, height: 32)
                    .background(colors.accent.opacity(0.14))
                    .clipShape(Circle())

                Text("\(periodTitle) · \(localization.localizedString(for: "tips.analytics.title"))")
                    .font(.subheadline)
                    .foregroundColor(colors.textSecondary)
            }

            Text(currency.format(tips.total))
                .font(.system(size: 28, weight: .bold))
                .foregroundColor(colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 4)
                .accessibilityIdentifier("analytics.tips")

            Text(
                String(
                    format: localization.localizedString(for: "tips.analytics.detail"),
                    tips.count,
                    appointmentCount,
                    currency.format(tips.average)
                )
            )
            .font(.subheadline)
            .foregroundColor(colors.textSecondary)

            if let comparisonText {
                Text(comparisonText)
                    .font(.subheadline)
                    .foregroundColor((tips.comparison?.percent ?? 0) > 0 ? colors.accent : colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(colors.card)
        .cornerRadius(18)
    }
}
