//
//  MyTimeFormView.swift
//  BeautyCRM
//
//  «Мій час»: закрити години для своїх справ. Дата, з — до, нотатка для себе.
//  Форма працює з копією — у базу зміни потрапляють лише після «Зберегти».
//

import SwiftUI
import SwiftData


struct MyTimeFormView: View {

    // nil — новий блок
    let block: MyTimeBlock?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var appState: AppState

    @Query private var appointments: [Appointment]

    @State private var day: Date
    @State private var startTime: Date
    @State private var endTime: Date
    @State private var note: String
    @State private var confirmDelete = false

    private let initial: (day: Date, start: Date, end: Date, note: String)

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private func localized(_ key: String) -> String {
        localization.localizedString(for: key)
    }

    // Новий блок: `start`/`end` — з вільного проміжку в Календарі; інакше — наступна година на годину
    init(block: MyTimeBlock? = nil, start: Date? = nil, end: Date? = nil) {
        self.block = block
        let calendar = Calendar.current
        let defaultStart: Date = {
            let now = Date()
            let hour = calendar.dateInterval(of: .hour, for: now)?.end ?? now
            return min(hour, calendar.date(bySettingHour: 22, minute: 0, second: 0, of: now) ?? hour)
        }()
        let startValue = block?.start ?? start ?? defaultStart
        let endValue = block?.end ?? end ?? startValue.addingTimeInterval(3600)
        let noteValue = block?.note ?? ""
        initial = (calendar.startOfDay(for: startValue), startValue, endValue, noteValue)
        _day = State(initialValue: calendar.startOfDay(for: startValue))
        _startTime = State(initialValue: startValue)
        _endTime = State(initialValue: endValue)
        _note = State(initialValue: noteValue)
    }

    // MARK: - DERIVED

    private var interval: (start: Date, end: Date) {
        (Self.combine(day: day, time: startTime), Self.combine(day: day, time: endTime))
    }

    static func combine(day: Date, time: Date, calendar: Calendar = .current) -> Date {
        let parts = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: parts.hour ?? 0, minute: parts.minute ?? 0, second: 0, of: day) ?? day
    }

    private var trimmedNote: String {
        note.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSave: Bool {
        interval.end > interval.start
    }

    private var hasChanges: Bool {
        let now = interval
        return now.start != Self.combine(day: initial.day, time: initial.start)
            || now.end != Self.combine(day: initial.day, time: initial.end)
            || trimmedNote != initial.note
    }

    // Записи клієнток, що вже стоять на цей час: не скасовуються, лише нагадуємо
    private var overlapping: [Appointment] {
        let (start, end) = interval
        return appointments.filter {
            $0.userID == appState.session.userID
                && $0.status == .active
                && $0.startDate < end && $0.endDate > start
        }
    }

    // MARK: - BODY

    var body: some View {

        Form {

            Section {
                DatePicker(localized("myTime.date"), selection: $day, displayedComponents: .date)
                    .environment(\.locale, localization.locale)
                DatePicker(localized("myTime.from"), selection: $startTime, displayedComponents: .hourAndMinute)
                    .environment(\.locale, localization.locale)
                    .accessibilityIdentifier("myTime.from")
                DatePicker(localized("myTime.to"), selection: $endTime, displayedComponents: .hourAndMinute)
                    .environment(\.locale, localization.locale)
                    .accessibilityIdentifier("myTime.to")
            } footer: {
                if !canSave {
                    Text(localized("myTime.invalidRange"))
                        .foregroundColor(colors.danger)
                } else if !overlapping.isEmpty {
                    Text(String(format: localized("myTime.overlapsAppointments"), overlapping.count))
                        .foregroundColor(colors.warning)
                }
            }
            .brandRows(colors)

            Section {
                presetChips
                TextField(localized("myTime.note.placeholder"), text: $note)
                    .accessibilityIdentifier("myTime.note")
            } header: {
                Text(localized("myTime.note"))
            } footer: {
                Text(localized("myTime.note.footer"))
            }
            .brandRows(colors)

            FormPrimaryButton(
                title: localized(block == nil ? "myTime.save" : "common.save"),
                isEnabled: canSave,
                colors: colors
            ) {
                save()
            }

            if block != nil {
                Section {
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Text(localized("myTime.delete"))
                            .frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("myTime.delete")
                }
                .brandRows(colors)
            }
        }
        .brandForm(colors)
        .scrollDismissesKeyboard(.interactively)
        .keyboardDoneButton()
        .navigationTitle(localized(block == nil ? "myTime.new" : "myTime.title"))
        .navigationBarTitleDisplayMode(.inline)
        .unsavedChangesGuard(hasChanges) {
            dismiss()
        }
        .confirmationDialog(
            localized("myTime.delete.confirm"),
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button(localized("myTime.delete"), role: .destructive) {
                delete()
            }
        }
        .featureIntro(.myTime)
    }

    // Готові нотатки: тап підставляє текст, далі можна дописати
    private var presetChips: some View {

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], alignment: .leading, spacing: 8) {

            ForEach(MyTimePreset.allCases) { preset in

                let title = localized(preset.titleKey)
                let isSelected = trimmedNote == title

                Button {
                    note = isSelected ? "" : title
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: preset.icon)
                            .font(.caption)
                        Text(title)
                            .font(.footnote)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .foregroundColor(isSelected ? .white : colors.textPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(isSelected ? colors.buttonPrimary : colors.inputBackground)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("myTime.preset.\(preset.rawValue)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - SAVE

    private func save() {

        guard canSave, let userID = appState.session.userID else {
            return
        }
        let (start, end) = interval

        if let block {
            block.setTime(start: start, end: end)
            block.note = trimmedNote
        } else {
            context.insert(MyTimeBlock(userID: userID, start: start, end: end, note: trimmedNote))
        }

        if context.saveReportingErrors() {
            dismiss()
        }
    }

    private func delete() {
        block?.markDeleted()
        if context.saveReportingErrors() {
            dismiss()
        }
    }
}


// MARK: - HATCH

// Штриховка вихідних і «Мого часу»: діагональні смужки — час зайнятий, але це не клієнтка
struct HatchPattern: View {

    var color: Color
    var spacing: CGFloat = 7
    var lineWidth: CGFloat = 1.2

    var body: some View {
        Canvas { context, size in
            var path = Path()
            var x: CGFloat = -size.height
            while x < size.width {
                path.move(to: CGPoint(x: x, y: size.height))
                path.addLine(to: CGPoint(x: x + size.height, y: 0))
                x += spacing
            }
            context.stroke(path, with: .color(color), lineWidth: lineWidth)
        }
        .allowsHitTesting(false)
    }
}
