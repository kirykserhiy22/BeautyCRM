//
//  BeautyCRMApp.swift
//  BeautyCRM
//
//  Created by Serhii Kiryk on 30.04.26.
//
import SwiftUI
import SwiftData
import UserNotifications

@main
struct BeautyCRMApp: App {
    
    @StateObject private var appState = AppState()
    @StateObject private var router = AppRouter()
    @StateObject private var theme = ThemeManager()
    @StateObject private var localization = LocalizationManager()
    @StateObject private var currency = CurrencyManager()
    @StateObject private var profession = ProfessionManager()


    init() {
        SyncTracking.start()
        BrandFont.register()
        // Тап по нагадуванню відкриває запис
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        // З сервером паролі на телефоні не потрібні: прибираємо старі (#21)
        if AuthMode.usesServer {
            LegacyAccounts.stripPasswords()
        }
        #if DEBUG
        SupabaseService.logConnection()
        #endif
    }

    var body: some Scene {
        
        WindowGroup {
            
            RootView()
                // Як в iPhone або вибраний майстром світлий чи темний вигляд
                .preferredColorScheme(theme.appearance.colorScheme)
                .tint(theme.colors(for: theme.currentTheme).accent)
                .environment(\.locale, localization.locale)
                .environmentObject(appState)
                .environmentObject(router)
                .environmentObject(theme)
                .environmentObject(localization)
                .environmentObject(currency)
                .environmentObject(profession)
                .onAppear {
                    currency.setLocale(localization.locale)
                    NotificationRouter.shared.appState = appState
                }
                .onChange(of: localization.languageCode) {
                    currency.setLocale(localization.locale)
                }
                .modelContainer(for: [
                    UserProfile.self,
                    Client.self,
                    Appointment.self,
                    Service.self,
                    DayOff.self,
                    Expense.self,
                    MyTimeBlock.self
                ])
                .onAppear {
                    theme.loadSavedTheme()
                }
        }
    }
}
