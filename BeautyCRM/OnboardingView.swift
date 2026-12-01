//
//  OnboardingView.swift
//  BeautyCRM
//
//  Короткий гід по додатку у форматі сторіс: один раз після реєстрації
//  і будь-коли з Налаштувань («Як користуватися»).
//  Картинки намальовані кодом: самі підлаштовуються під мову й світлий/темний вигляд.
//

import SwiftUI


// MARK: - STORE

// Гід чекає лише на щойно зареєстрованого майстра на цьому телефоні
enum OnboardingStore {

    private static func key(_ userID: String) -> String {
        "onboarding.pending.\(userID)"
    }

    static func markPending(userID: String, defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key(userID))
    }

    static func isPending(userID: String, defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key(userID))
    }

    static func markSeen(userID: String, defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: key(userID))
    }
}


// MARK: - SLIDES

enum OnboardingSlide: Int, CaseIterable, Identifiable {

    case home
    case newAppointment
    case calendar
    case complete
    case client
    case money
    case settings

    var id: Int { rawValue }

    var titleKey: String { "onboarding.\(rawValue + 1).title" }
    var textKey: String { "onboarding.\(rawValue + 1).text" }
}


// MARK: - SCREEN

struct OnboardingView: View {

    let onFinish: () -> Void

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager

    @State private var page = 0

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private var slides: [OnboardingSlide] { OnboardingSlide.allCases }

    private var isLast: Bool { page == slides.count - 1 }

    var body: some View {

        ZStack {

            colors.background
                .ignoresSafeArea()

            VStack(spacing: 14) {

                progressBars

                HStack {
                    Spacer()
                    Button(localization.localizedString(for: "onboarding.skip")) {
                        onFinish()
                    }
                    .font(.subheadline)
                    .foregroundColor(colors.textSecondary)
                    .opacity(isLast ? 0 : 1)
                    .disabled(isLast)
                    .accessibilityIdentifier("onboarding.skip")
                }

                TabView(selection: $page) {
                    ForEach(slides) { slide in
                        slideView(slide)
                            .tag(slide.rawValue)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))

                Button {
                    if isLast {
                        onFinish()
                    } else {
                        withAnimation { page += 1 }
                    }
                } label: {
                    AuthButtonLabel(
                        title: LocalizedStringKey(isLast ? "onboarding.start" : "onboarding.next"),
                        background: colors.buttonPrimary,
                        foreground: .white
                    )
                }
                .accessibilityIdentifier(isLast ? "onboarding.start" : "onboarding.next")
            }
            .padding()
        }
    }

    // Смужки зверху, як у сторіс: пройдені й поточна — яскраві
    private var progressBars: some View {

        HStack(spacing: 4) {
            ForEach(slides) { slide in
                Capsule()
                    .fill(slide.rawValue <= page ? colors.textPrimary : colors.textMuted.opacity(0.5))
                    .frame(height: 3)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: page)
        .accessibilityHidden(true)
    }

    private func slideView(_ slide: OnboardingSlide) -> some View {

        VStack(alignment: .leading, spacing: 14) {

            OnboardingIllustration(slide: slide, isActive: page == slide.rawValue)
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .background(colors.card.opacity(0.55))
                .clipShape(RoundedRectangle(cornerRadius: 24))
                .accessibilityHidden(true)

            Text(localization.localizedString(for: slide.titleKey))
                .font(.title2.bold())
                .foregroundColor(colors.textPrimary)

            Text(localization.localizedString(for: slide.textKey))
                .font(.body)
                .foregroundColor(colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}


// MARK: - ILLUSTRATIONS

// Мініекрани з фірмовими кольорами і пальцем, що показує дотик чи перетягування
struct OnboardingIllustration: View {

    let slide: OnboardingSlide
    let isActive: Bool

    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var currency: CurrencyManager
    @EnvironmentObject var profession: ProfessionManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var animate = false

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        Group {
            switch slide {
            case .home: home
            case .newAppointment: newAppointment
            case .calendar: calendar
            case .complete: complete
            case .client: client
            case .money: money
            case .settings: settings
            }
        }
        .padding(18)
        .onAppear { restart() }
        .onChange(of: isActive) { restart() }
    }

    // Анімація пальця — лише на видимому слайді і не при «Зменшенні руху»
    private func restart() {
        animate = false
        guard isActive, !reduceMotion else {
            return
        }
        withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true).delay(0.3)) {
            animate = true
        }
    }

    private func t(_ key: String) -> String {
        localization.localizedString(for: key)
    }

    // MARK: Pieces

    private var finger: some View {
        Image(systemName: "hand.point.up.left.fill")
            .font(.system(size: 34))
            .foregroundColor(colors.textPrimary)
            .shadow(color: colors.shadow, radius: 4, y: 2)
    }

    private var tapFinger: some View {
        finger
            .scaleEffect(animate ? 0.85 : 1)
            .opacity(animate ? 1 : 0.85)
    }

    private func pill(_ icon: Image, _ text: String, highlighted: Bool = false) -> some View {
        HStack(spacing: 10) {
            icon
                .foregroundColor(highlighted ? colors.warning : colors.accent)
                .frame(width: 20)
            Text(text)
                .font(.subheadline)
                .foregroundColor(highlighted ? colors.warning : colors.textPrimary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(colors.card)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func primaryButton(_ key: String) -> some View {
        Text(t(key))
            .font(.subheadline.bold())
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(colors.buttonPrimary)
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // dashed — «тінь» на місці, звідки запис забрали
    private func block(_ name: String, time: String?, filled: Bool, dashed: Bool = false, height: CGFloat? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.caption.bold())
            if let time {
                Text(time).font(.caption2)
            }
        }
        .foregroundColor(filled ? .white : colors.textSecondary)
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(filled ? colors.buttonPrimary : colors.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(dashed ? colors.accent : Color.clear, style: StrokeStyle(lineWidth: 1, dash: [4]))
        )
    }

    private func hourLine(_ text: String) -> some View {
        HStack(spacing: 8) {
            Text(text)
                .font(.caption2)
                .foregroundColor(colors.textMuted)
                .frame(width: 38, alignment: .leading)
            Rectangle()
                .fill(colors.divider)
                .frame(height: 1)
        }
    }

    // MARK: Slides

    // Головна — кабінет: наступний запис, вільні віконця на два тижні
    private var home: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("home.nextAppointment"))
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.8))
                    Text("Anna K. · 14:00")
                        .font(.headline)
                        .foregroundColor(.white)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .foregroundColor(.white.opacity(0.8))
            }
            .padding(12)
            .background(colors.buttonPrimary)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(alignment: .bottomTrailing) {
                tapFinger.offset(x: -20, y: 22)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(t("home.windows.title"))
                    .font(.subheadline.bold())
                    .foregroundColor(colors.textPrimary)

                // Міні-тиждень: висота — скільки вільного часу в день
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array([0.3, 0.7, 0.15, 0.5, 0.9, 0.0, 0.4].enumerated()), id: \.offset) { index, free in
                        VStack(spacing: 4) {
                            Capsule()
                                .fill(index == 1 ? colors.buttonPrimary : colors.accent.opacity(0.35))
                                .frame(width: 14, height: max(6, 54 * free))
                            Text("\(index + 1)")
                                .font(.caption2)
                                .foregroundColor(colors.textMuted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 74, alignment: .bottom)

                pill(Image(systemName: "clock"), "\(t("clients.when.tomorrow")) · 11:00 – 14:00")
            }
            .padding(12)
            .background(colors.card)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .frame(maxHeight: .infinity)
    }

    // Кнопки дій на Головній і форма запису з попередженням про зайнятий час
    private var newAppointment: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                actionCircle("calendar.badge.plus", "home.action.appointment", highlighted: true)
                actionCircle("person.badge.plus", "home.action.client")
                actionCircle("cup.and.saucer", "myTime.title")
                actionCircle("moon", "home.dayOff")
                actionCircle("calendar.badge.clock", "home.action.postpone")
            }
            .overlay(alignment: .topLeading) {
                tapFinger.offset(x: 46, y: 12)
            }

            pill(Image(systemName: "person.fill"), "Anna K.")
            pill(Image(systemName: "clock"), "14:00 · 90 min")
            pill(Image(systemName: "exclamationmark.triangle.fill"), t("onboarding.busy"), highlighted: true)
        }
        .frame(maxHeight: .infinity)
    }

    private func actionCircle(_ icon: String, _ key: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundColor(highlighted ? .white : colors.accent)
                .frame(width: 42, height: 42)
                .background(Circle().fill(highlighted ? colors.buttonPrimary : colors.card))
            Text(t(key))
                .font(.system(size: 9))
                .foregroundColor(colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    // Календар: Тиждень | Місяць і перенесення запису перетягуванням
    private var calendar: some View {
        VStack(spacing: 12) {
            HStack(spacing: 0) {
                segment("calendar.mode.week", selected: true)
                segment("calendar.mode.month", selected: false)
            }
            .padding(3)
            .background(Capsule().fill(colors.card))

            GeometryReader { geo in
                let rowHeight = (geo.size.height - 10) / 4
                ZStack(alignment: .topLeading) {
                    VStack(spacing: 0) {
                        ForEach(["10:00", "11:00", "12:00", "13:00"], id: \.self) { hour in
                            hourLine(hour)
                                .frame(height: rowHeight, alignment: .top)
                        }
                    }

                    // Тінь там, звідки запис забрали
                    block("Anna K.", time: "10:00", filled: false, dashed: true, height: rowHeight - 10)
                        .padding(.leading, 46)
                        .offset(y: 8)

                    // Запис «їде» вниз за пальцем
                    block("Anna K.", time: nil, filled: true, height: rowHeight - 10)
                        .padding(.leading, 46)
                        .offset(y: 8 + (animate ? rowHeight * 2 : 0))
                        .overlay(alignment: .trailing) {
                            finger
                                .offset(x: -30, y: 8 + (animate ? rowHeight * 2 : 0) + 6)
                        }
                }
            }
        }
    }

    private func segment(_ key: String, selected: Bool) -> some View {
        Text(t(key))
            .font(.caption.bold())
            .foregroundColor(selected ? .white : colors.textSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 7)
            .background(Capsule().fill(selected ? colors.buttonPrimary : Color.clear))
    }

    private var complete: some View {
        VStack(spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Anna K.").font(.headline).foregroundColor(colors.textPrimary)
                    Text("14:00 – 15:30").font(.caption).foregroundColor(colors.textSecondary)
                }
                Spacer()
                Text(currency.format(85))
                    .font(.title3.bold())
                    .foregroundColor(colors.textPrimary)
            }
            .padding(12)
            .background(colors.card)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            primaryButton("appointment.complete")
                .overlay(alignment: .trailing) {
                    tapFinger.offset(x: -24, y: 24)
                }

            // Увечері — підсумок «День завершено»
            HStack(spacing: 10) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundColor(colors.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("home.dayComplete"))
                        .font(.subheadline.bold())
                        .foregroundColor(colors.textPrimary)
                    Text("5 · \(currency.format(410))")
                        .font(.caption)
                        .foregroundColor(colors.textSecondary)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(colors.card)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .opacity(animate ? 1 : 0.5)
            .padding(.top, 8)
        }
    }

    private var client: some View {
        VStack(spacing: 10) {
            Circle()
                .fill(colors.cardSecondary)
                .frame(width: 54, height: 54)
                .overlay(Text("A").font(.title2.bold()).foregroundColor(colors.accent))
            Text("Anna K.")
                .font(.headline)
                .foregroundColor(colors.textPrimary)

            HStack(spacing: 10) {
                contactCircle { Image(systemName: "phone.fill") }
                contactCircle { ContactNetworkIcon(network: .instagram, size: 18) }
                contactCircle { ContactNetworkIcon(network: .telegram, size: 18) }
            }

            primaryButton("visits.repeat")
                .overlay(alignment: .trailing) {
                    tapFinger.offset(x: -24, y: 24)
                }

            HStack(spacing: 8) {
                photo("clients.photo.before", color: colors.cardSecondary)
                photo("clients.photo.after", color: colors.buttonPrimary.opacity(0.6))
            }
        }
    }

    private func contactCircle<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .foregroundColor(colors.accent)
            .frame(width: 36, height: 36)
            .background(Circle().fill(colors.card))
    }

    private func photo(_ key: String, color: Color) -> some View {
        RoundedRectangle(cornerRadius: 10)
            .fill(color)
            .frame(height: 44)
            .overlay(alignment: .topLeading) {
                Text(t(key))
                    .font(.caption2.bold())
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .padding(5)
            }
    }

    // Доходи й витрати по місяцях і прибуток
    private var money: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t("analytics.section.profit"))
                .font(.caption)
                .foregroundColor(colors.textSecondary)
            Text(currency.format(2340))
                .font(.title2.bold())
                .foregroundColor(colors.textPrimary)

            HStack(alignment: .bottom, spacing: 14) {
                ForEach(Array([(0.6, 0.22), (0.75, 0.3), (0.95, 0.25)].enumerated()), id: \.offset) { index, pair in
                    HStack(alignment: .bottom, spacing: 4) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(colors.buttonPrimary)
                            .frame(height: 130 * (index == 2 && !animate ? pair.0 * 0.7 : pair.0))
                        RoundedRectangle(cornerRadius: 4)
                            .fill(colors.textMuted.opacity(0.6))
                            .frame(height: 130 * pair.1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 140, alignment: .bottom)
            .padding(.top, 8)

            HStack(spacing: 14) {
                legend(colors.buttonPrimary, "analytics.section.income")
                legend(colors.textMuted.opacity(0.6), "analytics.section.expenses")
            }
            .padding(.top, 6)
        }
        .padding(14)
        .background(colors.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .frame(maxHeight: .infinity)
    }

    private func legend(_ color: Color, _ key: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(t(key)).font(.caption).foregroundColor(colors.textSecondary)
        }
    }

    private var settings: some View {
        VStack(spacing: 0) {
            settingsRow(profession.config.serviceIcon.image, t("settings.services"), value: "4")
            Divider().overlay(colors.divider)
            settingsRow(Image(systemName: "clock"), t("settings.workingHours"), value: "9:00–19:00")
            Divider().overlay(colors.divider)
            settingsRow(Image(systemName: "questionmark.circle"), t("settings.guide"), value: nil)
                .background(colors.accent.opacity(animate ? 0.18 : 0.06))
            Divider().overlay(colors.divider)
            settingsRow(Image(systemName: "lightbulb"), t("settings.showTipsAgain"), value: nil)
        }
        .background(colors.card)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(alignment: .bottomTrailing) {
            tapFinger.offset(x: -30, y: 20)
        }
        .frame(maxHeight: .infinity)
    }

    private func settingsRow(_ icon: Image, _ title: String, value: String?) -> some View {
        HStack(spacing: 10) {
            icon
                .foregroundColor(colors.accent)
                .frame(width: 20)
            Text(title)
                .font(.subheadline)
                .foregroundColor(colors.textPrimary)
            Spacer()
            if let value {
                Text(value)
                    .font(.caption)
                    .foregroundColor(colors.textSecondary)
            }
            Image(systemName: "chevron.right")
                .font(.caption2.bold())
                .foregroundColor(colors.textMuted)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
    }
}
