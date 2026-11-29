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
        TabHeader(
            title: formattedDate,
            subtitle: totalToday > 0
                ? String(
                    format: localization.localizedString(for: "home.progress"),
                    locale: localization.locale,
                    completedToday,
                    totalToday
                )
                : nil
        )
    }

    private var formattedDate: String {
        let text = AppFormatting.homeDate(Date(), locale: localization.locale)
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}
