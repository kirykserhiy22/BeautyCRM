//
//  Untitled.swift
//  BeautyCRM
//
//  Created by Serhii Kiryk on 15.07.26.
//
import SwiftUI

// Шапка Головної: сьогоднішня дата і скільки записів уже виконано
struct HomeHeaderView: View {

    let totalToday: Int
    let completedToday: Int

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        HStack(alignment: .center, spacing: 12) {

            VStack(alignment: .leading, spacing: 2) {

                Text(formattedDate)
                    .font(.title2.bold())
                    .foregroundColor(colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if totalToday > 0 {
                    Text(
                        String(
                            format: localization.localizedString(for: "home.progress"),
                            locale: localization.locale,
                            completedToday,
                            totalToday
                        )
                    )
                    .font(.subheadline)
                    .foregroundColor(colors.textSecondary)
                    .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            // Фірмовий знак — завжди в шапці Головної
            BrandMarkView(letters: colors.textPrimary, brush: colors.accent, size: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var formattedDate: String {
        let text = AppFormatting.homeDate(Date(), locale: localization.locale)
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
