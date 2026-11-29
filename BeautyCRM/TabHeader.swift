//
//  TabHeader.swift
//  BeautyCRM
//
//  Однакова шапка всіх вкладок: заголовок того самого розміру й на тому самому місці,
//  праворуч фірмовий знак — щоб при перемиканні вкладок екран не «стрибав».
//  Відступи: 16 з боків і 16 зверху від безпечної зони (дають самі екрани).
//

import SwiftUI


struct TabHeader<Trailing: View>: View {

    let title: String
    var subtitle: String? = nil
    // Невелике число біля назви (кількість клієнтів)
    var badge: String? = nil
    @ViewBuilder var trailing: () -> Trailing

    @EnvironmentObject var theme: ThemeManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        // Рядок заголовка однаковий на всіх вкладках: назва, кнопки й знак — по центру рядка.
        // Підпис (як «0 з 2 записів» на Головній) — окремим рядком нижче, назву не зсуває
        VStack(alignment: .leading, spacing: 2) {

            HStack(alignment: .center, spacing: 12) {

                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.largeTitle.bold())
                        .foregroundColor(colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if let badge {
                        Text(badge)
                            .font(.title2)
                            .foregroundColor(colors.textSecondary)
                    }
                }

                Spacer(minLength: 8)

                trailing()

                BrandMarkView(letters: colors.textPrimary, brush: colors.accent, size: 44)
            }
            .frame(minHeight: 48)

            if let subtitle {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundColor(colors.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}


extension TabHeader where Trailing == EmptyView {

    init(title: String, subtitle: String? = nil, badge: String? = nil) {
        self.init(title: title, subtitle: subtitle, badge: badge, trailing: { EmptyView() })
    }
}
