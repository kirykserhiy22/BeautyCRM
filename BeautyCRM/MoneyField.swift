//
//  MoneyField.swift
//  BeautyCRM
//
//  Поле для суми. Читає введене через AppFormatting.parseMoney:
//  неправильний текст підсвічується червоним і дає nil, а не 0.
//

import SwiftUI


struct MoneyField: View {

    let placeholder: String

    // nil — поле порожнє або там не сума
    @Binding var value: Decimal?

    // Необов'язково: екран дізнається, що введено не суму (щоб вимкнути «Підтвердити»)
    var isInvalid: Binding<Bool>? = nil

    @EnvironmentObject var theme: ThemeManager

    @State private var text = ""

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundColor(colors.textSecondary))
            .keyboardType(.decimalPad)
            .moneyFieldStyle(colors, isInvalid: Self.isInvalid(text))
            .onAppear {
                text = value.map { AppFormatting.moneyInput($0) } ?? ""
            }
            .onChange(of: text) {
                value = AppFormatting.parseMoney(text)
                isInvalid?.wrappedValue = Self.isInvalid(text)
            }
    }


    // Щось введено, але це не сума
    static func isInvalid(_ text: String) -> Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && AppFormatting.parseMoney(text) == nil
    }
}


extension View {

    // Системна рамка в темному режимі чорна, тому поле бере кольори теми
    func moneyFieldStyle(_ colors: ThemeColors, isInvalid: Bool) -> some View {
        self
            .foregroundColor(colors.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(colors.inputBackground)
            .cornerRadius(8)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(
                        isInvalid ? colors.danger : colors.border,
                        lineWidth: isInvalid ? 1.5 : 1
                    )
            )
    }
}
