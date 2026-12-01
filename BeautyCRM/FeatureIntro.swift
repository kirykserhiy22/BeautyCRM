//
//  FeatureIntro.swift
//  BeautyCRM
//
//  Знайомство з функцією: коротке вікно при першому відкритті («що це, що можна, на що впливає»).
//  Показується один раз на телефоні. Нова функція — новий `case` і тексти в Localizable.strings.
//

import SwiftUI


enum FeatureIntro: String, CaseIterable {

    case myTime
    case calendar
    case analytics
    case expenses
    case postpone
    case dayOff
    case clientReminder
    case rescheduleQueue

    var icon: String {
        switch self {
        case .myTime: return "cup.and.saucer"
        case .calendar: return "calendar"
        case .analytics: return "chart.bar.xaxis"
        case .expenses: return "creditcard"
        case .postpone: return "arrow.uturn.forward"
        case .dayOff: return "moon.zzz"
        case .clientReminder: return "paperplane"
        case .rescheduleQueue: return "clock.arrow.circlepath"
        }
    }

    var titleKey: String { "intro.\(rawValue).title" }

    var subtitleKey: String { "intro.\(rawValue).subtitle" }

    // Пункти: значок і ключ тексту
    var points: [(icon: String, key: String)] {
        switch self {
        case .myTime:
            return [
                ("lock", "intro.myTime.point.block"),
                ("exclamationmark.bubble", "intro.myTime.point.warning"),
                ("chart.bar", "intro.myTime.point.stats")
            ]
        case .calendar:
            return [
                ("rectangle.split.3x1", "intro.calendar.point.modes"),
                ("hand.tap", "intro.calendar.point.day"),
                ("chart.bar", "intro.calendar.point.busy")
            ]
        case .analytics:
            return [
                ("banknote", "intro.analytics.point.income"),
                ("cart", "intro.analytics.point.expenses"),
                ("equal.circle", "intro.analytics.point.profit")
            ]
        case .expenses:
            return [
                ("square.and.pencil", "intro.expenses.point.add"),
                ("minus.circle", "intro.expenses.point.profit"),
                ("checkmark.shield", "intro.expenses.point.safe")
            ]
        case .postpone:
            return [
                ("tray.and.arrow.down", "intro.postpone.point.queue"),
                ("moon", "intro.postpone.point.daysOff"),
                ("person.2", "intro.postpone.point.first")
            ]
        case .dayOff:
            return [
                ("calendar", "intro.dayOff.point.striped"),
                ("exclamationmark.bubble", "intro.dayOff.point.warning"),
                ("chart.bar", "intro.dayOff.point.stats")
            ]
        case .clientReminder:
            return [
                ("paperplane", "intro.clientReminder.point.channels"),
                ("square.and.pencil", "intro.clientReminder.point.template"),
                ("hand.raised", "intro.clientReminder.point.you")
            ]
        case .rescheduleQueue:
            return [
                ("hand.tap", "intro.rescheduleQueue.point.tap"),
                ("checkmark.circle", "intro.rescheduleQueue.point.done")
            ]
        }
    }
}


enum FeatureIntroStore {

    private static func key(_ intro: FeatureIntro) -> String {
        "featureIntro.seen.\(intro.rawValue)"
    }

    static func hasSeen(_ intro: FeatureIntro, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key(intro))
    }

    static func markSeen(_ intro: FeatureIntro, defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key(intro))
    }

    // Маркетинговий симулятор: вікна не перекривають екрани
    static func markAllSeen(defaults: UserDefaults = .standard) {
        FeatureIntro.allCases.forEach { markSeen($0, defaults: defaults) }
    }

    // Налаштування → «Показати підказки знову»
    static func resetAll(defaults: UserDefaults = .standard) {
        FeatureIntro.allCases.forEach { defaults.removeObject(forKey: key($0)) }
    }

    // UI-тести запускають додаток з `-skipFeatureIntros YES`
    static let skipKey = "skipFeatureIntros"

    static func shouldShow(_ intro: FeatureIntro, defaults: UserDefaults = .standard) -> Bool {
        !defaults.bool(forKey: skipKey) && !hasSeen(intro, defaults: defaults)
    }
}


extension View {
    // Показати знайомство з функцією, якщо його ще не бачили
    func featureIntro(_ intro: FeatureIntro?) -> some View {
        modifier(FeatureIntroModifier(intro: intro))
    }
}


private struct FeatureIntroModifier: ViewModifier {

    let intro: FeatureIntro?

    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                if let intro, FeatureIntroStore.shouldShow(intro) {
                    isPresented = true
                }
            }
            .sheet(isPresented: $isPresented, onDismiss: { intro.map { FeatureIntroStore.markSeen($0) } }) {
                if let intro {
                    FeatureIntroSheet(intro: intro) {
                        FeatureIntroStore.markSeen(intro)
                        isPresented = false
                    }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
            }
    }
}


struct FeatureIntroSheet: View {

    let intro: FeatureIntro
    let onDone: () -> Void

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private func localized(_ key: String) -> String {
        localization.localizedString(for: key)
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 18) {

            HStack(spacing: 14) {
                Image(systemName: intro.icon)
                    .font(.title2)
                    .foregroundColor(colors.accent)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(colors.card))

                VStack(alignment: .leading, spacing: 3) {
                    Text(localized(intro.titleKey))
                        .font(.title3.weight(.bold))
                        .foregroundColor(colors.textPrimary)
                    Text(localized(intro.subtitleKey))
                        .font(.subheadline)
                        .foregroundColor(colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                ForEach(intro.points, id: \.key) { point in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: point.icon)
                            .font(.body)
                            .foregroundColor(colors.accent)
                            .frame(width: 24)
                        Text(localized(point.key))
                            .font(.subheadline)
                            .foregroundColor(colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16).fill(colors.card))

            Spacer(minLength: 0)

            Button(action: onDone) {
                Text(localized("intro.gotIt"))
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(colors.buttonPrimary))
            }
            .accessibilityIdentifier("featureIntro.done")
        }
        .padding(20)
        .padding(.top, 8)
        .background(colors.background.ignoresSafeArea())
    }
}
