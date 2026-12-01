//
//  ExpenseFormView.swift
//  BeautyCRM
//
//  «Нова витрата» / «Витрата»: сума, категорія, назва, дата.
//  Форма працює з копією — у базу зміни потрапляють лише після «Зберегти».
//

import SwiftUI
import SwiftData


struct ExpenseFormView: View {

    // nil — нова витрата
    let expense: Expense?
    let userID: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @EnvironmentObject var theme: ThemeManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var profession: ProfessionManager

    @State private var amount: Decimal?
    @State private var title: String
    @State private var category: ExpenseCategory
    @State private var date: Date
    @State private var confirmDelete = false

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    private func localized(_ key: String) -> String {
        localization.localizedString(for: key)
    }

    init(expense: Expense?, userID: String, defaultDate: Date = Date()) {
        self.expense = expense
        self.userID = userID
        _amount = State(initialValue: expense?.amount)
        _title = State(initialValue: expense?.title ?? "")
        _category = State(initialValue: expense?.category ?? .materials)
        _date = State(initialValue: expense?.date ?? defaultDate)
    }

    // Приклад назви під спеціалізацію майстра; без спеціалізації — нейтральний
    private var titlePlaceholder: String {
        localized(profession.current.map { "expenses.title.placeholder.\($0.rawValue)" } ?? "expenses.title.placeholder")
    }

    // Сума обов'язкова й більша за нуль; невалідний текст у полі дає nil
    private var canSave: Bool {
        (amount ?? 0) > 0
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasChanges: Bool {
        guard let expense else {
            return amount != nil || !trimmedTitle.isEmpty
        }
        return amount != expense.amount
            || trimmedTitle != expense.title
            || category != expense.category
            || !Calendar.current.isDate(date, inSameDayAs: expense.date)
    }

    var body: some View {

        NavigationStack {

            Form {

                Section {
                    MoneyField(placeholder: localized("expenses.amount"), value: $amount)
                        .accessibilityIdentifier("expense.amount")
                }
                .brandRows(colors)

                Section(localized("expenses.category")) {
                    categoryChips
                }
                .brandRows(colors)

                Section {
                    TextField(titlePlaceholder, text: $title)
                        .accessibilityIdentifier("expense.title")

                    DatePicker(
                        localized("expenses.date"),
                        selection: $date,
                        displayedComponents: .date
                    )
                    .environment(\.locale, localization.locale)
                }
                .brandRows(colors)

                FormPrimaryButton(
                    title: localized("expenses.save"),
                    isEnabled: canSave,
                    colors: colors
                ) {
                    save()
                }

                if expense != nil {
                    Section {
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Text(localized("expenses.delete"))
                                .frame(maxWidth: .infinity)
                        }
                        .accessibilityIdentifier("expense.delete")
                    }
                    .brandRows(colors)
                }
            }
            .brandForm(colors)
            .scrollDismissesKeyboard(.interactively)
            .keyboardDoneButton()
            .navigationTitle(localized(expense == nil ? "expenses.new" : "expenses.edit"))
            .navigationBarTitleDisplayMode(.inline)
            .unsavedChangesGuard(hasChanges) {
                dismiss()
            }
            .confirmationDialog(
                localized("expenses.delete.confirm"),
                isPresented: $confirmDelete,
                titleVisibility: .visible
            ) {
                Button(localized("expenses.delete"), role: .destructive) {
                    delete()
                }
            }
        }
        .featureIntro(.expenses)
    }


    // Категорії «пігулками» в кілька рядків
    private var categoryChips: some View {

        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], alignment: .leading, spacing: 8) {

            ForEach(ExpenseCategory.allCases) { item in

                let isSelected = item == category

                Button {
                    category = item
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: item.systemImage)
                            .font(.caption)
                        Text(localized(item.titleKey))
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
                .accessibilityIdentifier("expense.category.\(item.rawValue)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
    }


    private func save() {

        guard let amount, amount > 0 else {
            return
        }

        if let expense {
            expense.amount = amount
            expense.title = trimmedTitle
            expense.category = category
            expense.date = Calendar.current.startOfDay(for: date)
        } else {
            context.insert(
                Expense(userID: userID, amount: amount, title: trimmedTitle, category: category, date: date)
            )
        }

        if context.saveReportingErrors() {
            dismiss()
        }
    }


    private func delete() {
        expense?.markDeleted()
        if context.saveReportingErrors() {
            dismiss()
        }
    }
}
