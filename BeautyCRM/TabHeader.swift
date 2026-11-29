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
    @ViewBuilder var trailing: () -> Trailing

    @EnvironmentObject var theme: ThemeManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        // Заголовок завжди на тій самій висоті, навіть коли під ним є підпис (як на Головній)
        HStack(alignment: .top, spacing: 12) {

            VStack(alignment: .leading, spacing: 2) {

                Text(title)
                    .font(.title2.bold())
                    .foregroundColor(colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                if let subtitle {
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundColor(colors.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            trailing()

            BrandMarkView(letters: colors.textPrimary, brush: colors.accent, size: 44)
        }
        .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
    }
}


extension TabHeader where Trailing == EmptyView {

    init(title: String, subtitle: String? = nil) {
        self.init(title: title, subtitle: subtitle, trailing: { EmptyView() })
    }
}
