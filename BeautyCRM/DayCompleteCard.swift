//
//  DayCompleteCard.swift
//  BeautyCRM
//
//  «День завершено» на Головній: коли всі сьогоднішні записи завершені — підсумок дня
//  (заробила, клієнтки, час, що зробила), як іде тиждень і що завтра (+ «Нагадати»).
//

import SwiftUI


struct DayCompleteCard: View {

    let summary: DayCompleteSummary

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var currency: CurrencyManager
    @EnvironmentObject var appState: AppState

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 14) {

            HStack(spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.subheadline.bold())
                    .foregroundColor(.white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(colors.accent))
                Text(localization.localizedString(for: "home.dayComplete"))
                    .font(.title3.bold())
                    .foregroundColor(colors.textPrimary)
            }

            HStack(spacing: 8) {
                tile(currency.format(summary.earned), "day.earned")
                if summary.tips > 0 {
                    tile(currency.format(summary.tips), "day.tips")
                }
                tile("\(summary.clientCount)", "day.clients")
                tile(DurationText.text(summary.workMinutes, locale: localization.locale, localized: localization.localizedString(for:)), "day.inWork")
            }

            if !summary.done.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(summary.done, id: \.id) { item in
                        Text(item.services.isEmpty ? item.clientFirstName : "\(item.services) · \(item.clientFirstName)")
                            .font(.subheadline)
                            .foregroundColor(colors.textPrimary)
                            .lineLimit(1)
                    }
                }
            }

            Text(String(format: localization.localizedString(for: "day.week"),
                        summary.weekCompleted, currency.format(summary.weekEarned)))
                .font(.caption)
                .foregroundColor(colors.textSecondary)

            Divider().overlay(colors.textMuted.opacity(0.4))

            tomorrow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22).fill(colors.card))
        // Фірмова картка вишнева в обох режимах iPhone — як смужка наступного запису
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("home.dayComplete")
    }

    private func tile(_ value: String, _ key: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline)
                .foregroundColor(colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(localization.localizedString(for: key))
                .font(.caption)
                .foregroundColor(colors.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12).fill(colors.cardSecondary))
    }

    // Що завтра: хто перший, скільки всього; кому ще не нагадали — одна кнопка
    @ViewBuilder
    private var tomorrow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(localization.localizedString(for: "clients.when.tomorrow"))
                .font(.caption)
                .foregroundColor(colors.textSecondary)

            if let first = summary.tomorrowFirst {
                Text(String(format: localization.localizedString(for: "day.tomorrowFirst"),
                            AppFormatting.clock(first.startDate),
                            String(first.clientName.split(separator: " ").first ?? ""),
                            summary.tomorrowCount))
                    .font(.subheadline)
                    .foregroundColor(colors.textPrimary)
            } else {
                Text(localization.localizedString(for: "day.tomorrowFree"))
                    .font(.subheadline)
                    .foregroundColor(colors.textPrimary)
            }

            if summary.tomorrowNotReminded > 0 {
                Button {
                    appState.openCalendarAsWeek = true
                    appState.openCalendarDay = summary.tomorrow
                } label: {
                    Label(String(format: localization.localizedString(for: "day.remind"), summary.tomorrowNotReminded),
                          systemImage: "bell")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(colors.buttonPrimary))
                }
                .padding(.top, 4)
                .accessibilityIdentifier("home.dayComplete.remind")
            }
        }
    }
}
