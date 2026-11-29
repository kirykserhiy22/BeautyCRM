//
//  DashboardAppointmentCard.swift
//  BeautyCRM
//
//  Головна картка: хто наступний і коли.
//

import SwiftUI

struct DashboardAppointmentCard: View {

    let appointment: Appointment
    let title: String
    let services: String
    let timeText: String
    let statusText: String
    let statusColor: Color
    let phoneURL: URL?

    @EnvironmentObject var theme: ThemeManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    // Компактна смужка над тижнем: тап — відкрити запис, трубка — подзвонити
    var body: some View {

        HStack(spacing: 12) {

            NavigationLink {
                AppointmentDetailScreen(appointment: appointment)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(LocalizedStringKey(title))
                            .foregroundColor(colors.textSecondary)
                        Text(statusText)
                            .fontWeight(.semibold)
                            .foregroundColor(statusColor)
                    }
                    .font(.caption)
                    .lineLimit(1)

                    Text(appointment.clientName)
                        .font(.headline)
                        .foregroundColor(colors.textPrimary)
                        .lineLimit(1)

                    Text([timeText, services].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundColor(colors.textSecondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.open")

            if let phoneURL {
                Link(destination: phoneURL) {
                    Image(systemName: "phone.fill")
                        .font(.subheadline)
                        .foregroundColor(colors.textPrimary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(colors.buttonSecondary))
                }
                .accessibilityLabel(Text("clients.phone"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(colors.card)
        )
        // Фірмова картка вишнева в обох режимах iPhone
        .environment(\.colorScheme, .dark)
    }
}


// Коли наступного запису немає: день завершено або вільний
struct DashboardMessageCard: View {

    var title: String? = nil
    let message: String

    @EnvironmentObject var theme: ThemeManager

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }

    var body: some View {

        VStack(alignment: .leading, spacing: 4) {

            if let title {
                Text(LocalizedStringKey(title))
                    .font(.caption)
                    .foregroundColor(colors.textSecondary)
            }

            Text(LocalizedStringKey(message))
                .font(.headline)
                .foregroundColor(colors.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(colors.card)
        )
    }
}


// Запис з Головної: той самий рядок, що в календарі, одразу розгорнутий
struct AppointmentDetailScreen: View {

    let appointment: Appointment

    @EnvironmentObject var theme: ThemeManager
    @Environment(\.dismiss) private var dismiss
    @State private var expandedID: UUID?

    var body: some View {

        ScrollView {
            AppointmentRow(
                appt: appointment,
                expandedAppointmentID: $expandedID
            )
            .padding()
        }
        .background(theme.colors(for: theme.currentTheme).background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            expandedID = appointment.id
        }
        // Прихований запис зникає звідусіль — і це вікно теж закривається
        .onChange(of: appointment.status) { _, status in
            if status == .archived {
                dismiss()
            }
        }
    }
}
