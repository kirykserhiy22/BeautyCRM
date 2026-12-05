//
//  Untitled.swift
//  BeautyCRM
//
//  Created by Serhii Kiryk on 03.05.26.
//
import SwiftUI
import SwiftData

struct AppointmentRow: View {
    @EnvironmentObject var currencyManager: CurrencyManager
    @EnvironmentObject var localization: LocalizationManager
    @EnvironmentObject var profession: ProfessionManager
    @Environment(\.modelContext) private var context
    // Живі клієнти: запис видаленого клієнта не відновлюється
    @Query(filter: #Predicate<Client> { $0.deletedAt == nil })
    private var activeClients: [Client]

    @Query(filter: #Predicate<Service> { $0.deletedAt == nil })
    private var services: [Service]
    
    let appt: Appointment
    let expandedAppointmentID: Binding<UUID?>
    // MARK: - UI
    
    var isExpanded: Bool {
        expandedAppointmentID.wrappedValue == appt.id
    }
    
    @State private var showEdit = false
    @State private var showComplete = false
    @State private var showAddService = false
    @State private var addedServiceIDs: Set<UUID> = []
    @State private var showCancelConfirm = false
    @State private var showClientReminder = false
    @State private var showRestoreConflict = false
    @State private var finalServicePrices: [UUID: String] = [:]
    @State private var completionItems: [CompletionServiceItem] = []
    // Референс, відкритий на весь екран
    @State private var referenceStart: ReferenceViewerStart?
    // Нотатка до візиту: що робили, що не сподобалось — потім видно в історії візитів клієнта
    @State private var completionNotes = ""
    // Чайові: поле з'являється лише після «+ Чайові» (чайові залишають не завжди)
    @State private var tip: Decimal?
    @State private var showTipField = false
    @State private var isTipInvalid = false
    // Завершений запис: «Виправити» → змінити суму, повернення, повернути в заплановані
    @State private var showFixMenu = false
    @State private var isEditingAmount = false
    @State private var showRefund = false
    @State private var showReopenConfirm = false
    // «Приховати» прибирає скасований запис звідусіль — спершу питаємо
    @State private var showHideConfirm = false
    
    @EnvironmentObject var theme: ThemeManager
    
    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }
    func loadServices() {

        let services = Array(appt.services)

        completionNotes = appt.notes ?? ""
        tip = appt.tipAmount
        showTipField = appt.tipAmount != nil
        isTipInvalid = false

        completionItems = services.map {
            CompletionServiceItem(
                serviceID: $0.serviceID,
                serviceName: $0.serviceName,
                plannedPrice: $0.finalPrice ?? $0.plannedPrice
            )
        }

        finalServicePrices = Dictionary(
            uniqueKeysWithValues:
                completionItems.map {
                    (
                        $0.serviceID,
                        AppFormatting.moneyInput($0.plannedPrice)
                    )
                }
        )
    }
    
    // MARK: - BODY
    
    var body: some View {
        
        VStack(alignment: .leading, spacing: 14) {
            
            // HEADER
            
            Button {

                withAnimation(
                    .spring(
                        response: 0.28,
                        dampingFraction: 0.82
                    )
                ) {

                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {

                        if expandedAppointmentID.wrappedValue == appt.id {
                            expandedAppointmentID.wrappedValue = nil
                        } else {
                            expandedAppointmentID.wrappedValue = appt.id
                        }
                    }
                }

            } label: {
                
                HStack(alignment: .top) {
                    
                    VStack(
                        alignment: .leading,
                        spacing: 6
                    ) {
                        
                        Text(appt.clientName)
                            .font(.headline)
                            .foregroundColor(colors.textPrimary)
                        
                        Text(
                            appt.services
                                .map { $0.serviceName }
                                .joined(separator: " + ")
                        )
                        .font(.subheadline)
                        .foregroundColor(colors.textSecondary)
                        
                        HStack(spacing: 6) {
                            
                            Image(systemName: "clock")
                                .foregroundColor(colors.textSecondary)
                            
                            Text(
                                "\(time(appt.startDate)) - \(time(appt.endDate))"
                            )
                            .font(.caption)
                            .foregroundColor(colors.textSecondary)
                        }
                    }
                    
                    Spacer()
                    
                    VStack(
                        alignment: .trailing,
                        spacing: 10
                    ) {
                        
                        Text(statusText)
                            .font(.caption.bold())
                            .foregroundColor(statusColor)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(colors.card)
                            .cornerRadius(10)
                        
                        Image(
                            systemName: isExpanded
                            ? "chevron.up"
                            : "chevron.down"
                        )
                        .font(.caption.bold())
                        .foregroundColor(colors.textSecondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .animation(
                .spring(
                    response: 0.35,
                    dampingFraction: 0.85
                ),
                value: isExpanded
            )
            
            // EXPANDED
            
            if isExpanded {
                
                VStack(spacing: 16) {
                    
                    Divider()
                    
                    VStack(
                        alignment: .leading,
                        spacing: 10
                    ) {
                        
                        HStack(spacing: 8) {
                            
                            Image(systemName: "eurosign.circle")
                                .foregroundColor(colors.textSecondary)
                            
                            Text(
                                currencyManager.format(displayPrice(appt))
                            )
                            .font(.subheadline)
                            .foregroundColor(colors.textPrimary)

                            // Було повернення — поруч закреслена повна оплата
                            if appt.status == .completed, appt.refundAmount != nil, let paid = appt.finalPrice {
                                Text(currencyManager.format(paid))
                                    .font(.caption)
                                    .strikethrough()
                                    .foregroundColor(colors.textSecondary)
                            }
                            Spacer()
                            
                            if hasNotes {
                                
                                Image(systemName: "info.circle")
                                    .foregroundColor(colors.textSecondary)
                            }
                        }
                        
                        if appt.status == .completed, let refund = appt.refundAmount {
                            Text(refundLine(refund))
                                .font(.caption)
                                .foregroundColor(colors.warning)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .accessibilityIdentifier("appointment.refundLine")
                        }

                        if let notes = appt.notes,
                           !notes.trimmingCharacters(
                                in: .whitespacesAndNewlines
                           ).isEmpty {
                            
                            Text(notes)
                                .font(.caption)
                                .foregroundColor(colors.textSecondary)
                                .frame(
                                    maxWidth: .infinity,
                                    alignment: .leading
                                )
                        }

                        // Референси від клієнта — лише якщо вони є
                        if !references.isEmpty {
                            ReferenceStrip(
                                photos: references,
                                colors: colors,
                                title: localization.localizedString(for: "appointment.references.short")
                            ) { index in
                                referenceStart = ReferenceViewerStart(index: index)
                            }
                            .padding(.top, 4)
                        }
                    }
                    
                    
                    // ACTIONS

                    VStack(spacing: 10) {

                        // Нагадати клієнту — для записів, які ще попереду або тривають
                        if appt.status == .active && appt.endDate > Date() {

                            Button {
                                showClientReminder = true
                            } label: {
                                Label(
                                    localization.localizedString(for: "clientMessage.button"),
                                    systemImage: "paperplane.fill"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(colors.accent)
                            .accessibilityIdentifier("appointment.remindClient")

                            if let sent = appt.clientReminderSentAt {
                                Label(
                                    String(
                                        format: localization.localizedString(for: "clientMessage.sent"),
                                        AppFormatting.pattern("d MMM, HH:mm", sent, locale: localization.locale)
                                    ),
                                    systemImage: "checkmark.circle"
                                )
                                .font(.caption)
                                .foregroundColor(colors.success)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }

                        // Перший ряд кнопок

                        HStack(spacing: 10) {

                            if appt.status == .active {

                                Button {
                                    showComplete = true
                                } label: {
                                    Label(
                                        localization.localizedString(for: "appointment.complete"),
                                        systemImage: "checkmark.circle.fill"
                                    )
                                    .frame(maxWidth: .infinity)
                                    .multilineTextAlignment(.center)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(colors.buttonPrimary)
                                .frame(maxWidth: .infinity)

                                Button {
                                    showEdit = true
                                } label: {
                                    Label(
                                        localization.localizedString(for: "appointment.edit"),
                                        systemImage: "pencil"
                                    )
                                    .frame(maxWidth: .infinity)
                                    .multilineTextAlignment(.center)
                                }
                                .buttonStyle(.bordered)
                                .frame(maxWidth: .infinity)
                            }
                        }

                        // Завершений запис: одна тиха кнопка, дії — у меню
                        if appt.status == .completed {
                            Button {
                                showFixMenu = true
                            } label: {
                                Label(
                                    localization.localizedString(for: "appointment.fix"),
                                    systemImage: "square.and.pencil"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                            .tint(colors.accent)
                            .accessibilityIdentifier("appointment.fix")
                        }

                        // Другий ряд — скасування або архівування

                        if appt.status == .active {

                            // Скасування — лише після підтвердження
                            Button {
                                showCancelConfirm = true
                            } label: {
                                Label(
                                    localization.localizedString(for: "appointment.cancel"),
                                    systemImage: "xmark.circle"
                                )
                                .frame(maxWidth: .infinity)
                                .multilineTextAlignment(.center)
                            }
                            .buttonStyle(.bordered)
                            .tint(colors.danger)
                            .frame(maxWidth: .infinity)

                        } else if appt.status == .cancelled {

                            HStack(spacing: 10) {

                                // Повернути випадково скасований запис —
                                // але не коли клієнта вже видалено (видалення остаточне)
                                if isClientDeleted {
                                    Label(
                                        localization.localizedString(for: "appointment.clientDeleted"),
                                        systemImage: "person.crop.circle.badge.xmark"
                                    )
                                    .font(.subheadline)
                                    .foregroundColor(colors.textSecondary)
                                    .frame(maxWidth: .infinity)
                                    .multilineTextAlignment(.center)
                                    .accessibilityIdentifier("appointment.clientDeleted")
                                } else {
                                    Button {
                                        restore()
                                    } label: {
                                        Label(
                                            localization.localizedString(for: "appointment.restore"),
                                            systemImage: "arrow.uturn.backward.circle"
                                        )
                                        .frame(maxWidth: .infinity)
                                        .multilineTextAlignment(.center)
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(colors.accent)
                                    .frame(maxWidth: .infinity)
                                }

                                Button {
                                    showHideConfirm = true
                                } label: {
                                    Label(
                                        localization.localizedString(for: "appointment.hide"),
                                        systemImage: "archivebox"
                                    )
                                    .frame(maxWidth: .infinity)
                                    .multilineTextAlignment(.center)
                                }
                                .buttonStyle(.bordered)
                                .tint(colors.textSecondary)
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 2)

                    }
                
                .transition(
                    .asymmetric(
                        insertion: .opacity.combined(
                            with: .move(edge: .top)
                        ),
                        removal: .opacity
                    )
                )
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 18)
                .fill(colors.card)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .stroke(colors.border, lineWidth: 1)
        )
        .shadow(color: colors.shadow, radius: 6, y: 2)

        .fullScreenCover(item: $referenceStart) { start in
            ReferenceViewer(photos: references, index: start.index)
        }
        .sheet(isPresented: $showClientReminder) {
            ClientReminderView(appointment: appt)
        }

        // CANCEL CONFIRMATION

        .confirmationDialog(
            localization.localizedString(for: "appointment.cancelConfirm.title"),
            isPresented: $showCancelConfirm,
            titleVisibility: .visible
        ) {
            // Клієнта треба записати знову — він з'явиться в списку «Чекають перенесення»
            Button(localization.localizedString(for: "appointment.cancelConfirm.reschedule")) {
                AppointmentEngine.cancel(appointment: appt, rescheduleLater: true)
                context.saveReportingErrors()
            }

            Button(
                localization.localizedString(for: "appointment.cancelConfirm.confirm"),
                role: .destructive
            ) {
                AppointmentEngine.cancel(appointment: appt)
                context.saveReportingErrors()
            }

            Button(
                localization.localizedString(for: "appointment.cancelConfirm.keep"),
                role: .cancel
            ) { }
        } message: {
            Text(localization.localizedString(for: "appointment.cancelConfirm.message"))
        }

        // FIX COMPLETED

        .confirmationDialog(
            localization.localizedString(for: "appointment.fix.title"),
            isPresented: $showFixMenu,
            titleVisibility: .visible
        ) {
            Button(localization.localizedString(for: "appointment.fix.amount")) {
                isEditingAmount = true
                showComplete = true
            }
            Button(localization.localizedString(for: "appointment.fix.refund")) {
                showRefund = true
            }
            Button(localization.localizedString(for: "appointment.fix.reopen")) {
                showReopenConfirm = true
            }
            Button(localization.localizedString(for: "common.cancel"), role: .cancel) { }
        }
        .alert(
            localization.localizedString(for: "appointment.reopen.title"),
            isPresented: $showReopenConfirm
        ) {
            Button(localization.localizedString(for: "common.cancel"), role: .cancel) { }
            Button(localization.localizedString(for: "appointment.reopen.confirm")) {
                reopen()
            }
        } message: {
            Text(String(
                format: localization.localizedString(for: "appointment.reopen.message"),
                currencyManager.format(displayPrice(appt))
            ))
        }
        .sheet(isPresented: $showRefund) {
            RefundSheet(appointment: appt)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }

        .alert(
            localization.localizedString(for: "appointment.hideConfirm.title"),
            isPresented: $showHideConfirm
        ) {
            Button(localization.localizedString(for: "common.cancel"), role: .cancel) { }
            Button(localization.localizedString(for: "appointment.hide"), role: .destructive) {
                AppointmentEngine.archive(appointment: appt)
                context.saveReportingErrors()
            }
        } message: {
            Text(localization.localizedString(for: "appointment.hideConfirm.message"))
        }

        // RESTORE CONFLICT

        .alert(
            localization.localizedString(for: "appointment.restoreConflict.title"),
            isPresented: $showRestoreConflict
        ) {
            Button(localization.localizedString(for: "common.ok"), role: .cancel) { }
        } message: {
            Text(localization.localizedString(for: "appointment.restoreConflict.message"))
        }

        // COMPLETE SHEET
        
        .sheet(
            isPresented: $showComplete,
            onDismiss: {
                completionItems = []
                finalServicePrices = [:]
                completionNotes = ""
                addedServiceIDs = []
                isEditingAmount = false
                tip = nil
                showTipField = false
                isTipInvalid = false
            }
        ) {
            
            NavigationStack {
                
                ScrollView {
                    
                    VStack(
                        alignment: .leading,
                        spacing: 20
                    ) {
                        
                        Text(
                            localization.localizedString(
                                for: isEditingAmount ? "appointment.editAmount.title" : "appointment.finalizeServices"
                            )
                        )
                        .font(.title2.bold())
                        
                        LazyVStack(spacing: 16) {
                            
                            ForEach(
                                completionItems,
                                id: \.serviceID
                            ) { item in
                                
                                VStack(
                                    alignment: .leading,
                                    spacing: 8
                                ) {
                                    
                                    HStack {

                                        Text(item.serviceName)
                                            .font(.headline)

                                        Spacer()

                                        if item.isAdded {
                                            Button {
                                                addedServiceIDs.remove(item.serviceID)
                                                syncAddedServices()
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .foregroundColor(colors.textSecondary)
                                            }
                                            .accessibilityLabel(
                                                localization.localizedString(for: "common.delete")
                                            )
                                        }
                                    }

                                    TextField(
                                        localization.localizedString(for: "appointment.price"),
                                        text: Binding(
                                            get: {
                                                finalServicePrices[
                                                    item.serviceID
                                                ] ?? ""
                                            },
                                            set: {
                                                finalServicePrices[
                                                    item.serviceID
                                                ] = $0
                                            }
                                        )
                                    )
                                    .keyboardType(.decimalPad)
                                    .moneyFieldStyle(colors, isInvalid: isPriceInvalid(item.serviceID))

                                    if isPriceInvalid(item.serviceID) {
                                        Text(localization.localizedString(for: "money.invalid"))
                                            .font(.caption)
                                            .foregroundColor(colors.danger)
                                    }
                                }
                                .padding()
                                .background(colors.card)
                                .cornerRadius(16)
                            }
                        }

                        if !isEditingAmount {
                        Button {
                            showAddService = true
                        } label: {
                            Label(
                                localization.localizedString(for: "appointment.addServices"),
                                systemImage: "plus"
                            )
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(colors.accent)
                        }
                        .accessibilityIdentifier("completion.addService")
                        }

                        Divider()
                        
                        HStack {
                            
                            Text(localization.localizedString(for: "appointment.total"))
                                .font(.headline)
                            
                            Spacer()
                            
                            Text(
                                currencyManager.format(finalTotal)
                            )
                            .font(.title3.bold())
                        }

                        tipSection

                        VStack(alignment: .leading, spacing: 8) {

                            FormSectionTitle(
                                text: localization.localizedString(for: "appointment.completionNote.title"),
                                colors: colors
                            )

                            TextField(
                                localization.localizedString(for: profession.config.noteExampleKey),
                                text: $completionNotes,
                                axis: .vertical
                            )
                            .lineLimit(2...6)
                            .padding()
                            .background(colors.card)
                            .cornerRadius(14)
                            .accessibilityIdentifier("completion.notes")

                            Text(localization.localizedString(for: "appointment.completionNote.hint"))
                                .font(.caption)
                                .foregroundColor(colors.textSecondary)
                        }
                        
                        Button {
                            
                            // Сюди доходимо лише з правильними сумами (кнопка інакше неактивна)
                            let mapped = finalServicePrices.compactMapValues {
                                AppFormatting.parseMoney($0)
                            }
                            
                            let tipToSave = showTipField ? tip : nil

                            if isEditingAmount {
                                AppointmentEngine.editCompleted(
                                    appointment: appt,
                                    finalServicePrices: mapped
                                )
                                AppointmentEngine.setTip(appointment: appt, amount: tipToSave)
                            } else {
                                AppointmentEngine.complete(
                                    appointment: appt,
                                    finalServicePrices: mapped,
                                    addedServices: completionItems.filter(\.isAdded).map {
                                        AppointmentServiceItem(
                                            serviceID: $0.serviceID,
                                            serviceName: $0.serviceName,
                                            plannedPrice: mapped[$0.serviceID] ?? $0.plannedPrice
                                        )
                                    },
                                    tip: tipToSave
                                )
                            }

                            let notes = completionNotes.trimmingCharacters(in: .whitespacesAndNewlines)
                            appt.notes = notes.isEmpty ? nil : notes
                            
                            context.saveReportingErrors()
                            
                            showComplete = false
                            
                        } label: {
                            
                            Text(localization.localizedString(for: "appointment.confirm"))
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(canConfirmCompletion ? colors.buttonPrimary : colors.buttonSecondary)
                                .foregroundColor(canConfirmCompletion ? .white : colors.textSecondary)
                                .cornerRadius(14)
                        }
                        .disabled(!canConfirmCompletion)
                    }
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .keyboardDoneButton()
            }
            .sheet(isPresented: $showAddService, onDismiss: syncAddedServices) {
                ServicePickerView(
                    selectedIDs: $addedServiceIDs,
                    customPrices: .constant([:]),
                    excludedIDs: Set(appt.services.map(\.serviceID))
                )
            }
            // Завантажуємо тут, а не перед показом: стан, змінений в одну мить
            // із відкриттям, вікно не встигає побачити, і список лишається порожнім
            .onAppear {
                loadServices()
            }
            // Одразу на весь екран: ціни, нотатка й «Підтвердити» видно без гортання
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        
        // EDIT
        
        .sheet(isPresented: $showEdit) {
            
            AppointmentFormView(
                mode: .edit(appt)
            )
        }
    }
}

// MARK: - HELPERS


private extension AppointmentRow {

    // Референси, які клієнт надіслав до цього запису
    var references: [ClientPhoto] {
        guard let client = activeClients.first(where: { $0.id == appt.clientID }) else {
            return []
        }
        return ClientPhotoService.references(for: appt.id, in: client.photos)
    }

    // Відновлення скасованого запису: якщо його час уже зайняли — пояснюємо чому ні
    var isClientDeleted: Bool {
        !activeClients.contains { $0.id == appt.clientID }
    }

    func restore() {

        guard !isClientDeleted else {
            return
        }

        let userID = appt.userID
        let descriptor = FetchDescriptor<Appointment>(
            predicate: #Predicate { $0.userID == userID }
        )
        let existing = (try? context.fetch(descriptor)) ?? []

        switch AppointmentEngine.restore(appointment: appt, existingAppointments: existing) {

        case .success:
            context.saveReportingErrors()

        case .failure(.timeConflict):
            showRestoreConflict = true

        case .failure:
            break
        }
    }

    // «Повернути в заплановані»: якщо цей час уже зайняли — пояснюємо, як при відновленні
    func reopen() {

        let userID = appt.userID
        let descriptor = FetchDescriptor<Appointment>(
            predicate: #Predicate { $0.userID == userID }
        )
        let existing = (try? context.fetch(descriptor)) ?? []

        switch AppointmentEngine.reopen(appointment: appt, existingAppointments: existing) {

        case .success:
            context.saveReportingErrors()

        case .failure(.timeConflict):
            showRestoreConflict = true

        case .failure:
            break
        }
    }

    // «Повернено 30 € · скарга на тон»
    func refundLine(_ refund: Decimal) -> String {
        let amount = String(
            format: localization.localizedString(for: "refund.line"),
            currencyManager.format(refund)
        )
        guard let reason = appt.refundReason, !reason.isEmpty else {
            return amount
        }
        return "\(amount) · \(reason)"
    }

    var statusText: String {

        switch appt.status {

        case .active:
            return localization.localizedString(for: "appointment.status.active")

        case .completed:
            return localization.localizedString(for: "appointment.status.completed")

        case .cancelled:
            return localization.localizedString(
                for: appt.rescheduleRequestedAt == nil ? "appointment.status.cancelled" : "appointment.status.awaitingReschedule"
            )

        case .archived:
            return localization.localizedString(for: "appointment.status.archived")
        }
    }
    
    var statusColor: Color {
        
        switch appt.status {
            
        case .active:
            return colors.accent
            
        case .completed:
            return colors.success
            
        case .cancelled:
            return appt.rescheduleRequestedAt == nil ? colors.danger : colors.warning
            
        case .archived:
            return .gray
        }
    }
    
    private func displayPrice(_ appt: Appointment) -> Decimal {
        
        if appt.status == .completed {
            
            return appt.netPrice
            ?? appt.services.reduce(0) {
                $0 + ($1.finalPrice ?? $1.plannedPrice)
            }
        }
        
        return appt.services.reduce(0) {
            $0 + $1.plannedPrice
        }
    }
    
    var hasNotes: Bool {
        
        guard let notes = appt.notes else {
            return false
        }
        
        return !notes
            .trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            .isEmpty
    }
    
    func time(_ date: Date) -> String {
        AppFormatting.clock(date)
    }
    
    // Порожньо або не сума — не можна завершити (раніше ставало 0 €)
    func isPriceInvalid(_ serviceID: UUID) -> Bool {
        AppFormatting.parseMoney(finalServicePrices[serviceID] ?? "") == nil
    }

    // Приводить вікно завершення у відповідність до вибраних додаткових послуг.
    // Фіксована ціна підставляється, змінну майстер вводить сам.
    func syncAddedServices() {

        let removed = completionItems.filter {
            $0.isAdded && !addedServiceIDs.contains($0.serviceID)
        }

        for item in removed {
            finalServicePrices[item.serviceID] = nil
        }

        completionItems.removeAll {
            $0.isAdded && !addedServiceIDs.contains($0.serviceID)
        }

        let shownIDs = Set(completionItems.map(\.serviceID))

        let new = services
            .filter { addedServiceIDs.contains($0.id) && !shownIDs.contains($0.id) }
            .sorted { $0.name < $1.name }

        for service in new {

            let price = service.pricingType == .fixed ? service.price : nil

            completionItems.append(
                CompletionServiceItem(
                    serviceID: service.id,
                    serviceName: service.name,
                    plannedPrice: price ?? 0,
                    isAdded: true
                )
            )

            finalServicePrices[service.id] = price.map { AppFormatting.moneyInput($0) } ?? ""
        }
    }

    var canConfirmCompletion: Bool {
        completionItems.allSatisfy { !isPriceInvalid($0.serviceID) }
            && !(showTipField && isTipInvalid)
    }

    // «+ Чайові» → поле суми; під ним — скільки майстер отримав разом.
    // Чайові окремо від «Усього»: це не оплата послуг
    @ViewBuilder
    var tipSection: some View {

        if showTipField {

            VStack(alignment: .leading, spacing: 8) {

                HStack {
                    Label(
                        localization.localizedString(for: "tips.title"),
                        systemImage: "heart"
                    )
                    .font(.headline)

                    Spacer()

                    Button {
                        tip = nil
                        isTipInvalid = false
                        showTipField = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(colors.textSecondary)
                    }
                    .accessibilityLabel(localization.localizedString(for: "tips.remove"))
                    .accessibilityIdentifier("completion.removeTip")
                }

                MoneyField(
                    placeholder: localization.localizedString(for: "tips.amountPlaceholder"),
                    value: $tip,
                    isInvalid: $isTipInvalid
                )
                .accessibilityIdentifier("completion.tip")

                if isTipInvalid {
                    Text(localization.localizedString(for: "money.invalid"))
                        .font(.caption)
                        .foregroundColor(colors.danger)
                }
            }
            .padding()
            .background(colors.card)
            .cornerRadius(16)

            if let tip, tip > 0 {
                HStack {
                    Text(localization.localizedString(for: "tips.receivedTotal"))
                    Spacer()
                    Text(currencyManager.format(finalTotal + tip))
                        .fontWeight(.semibold)
                }
                .font(.subheadline)
                .foregroundColor(colors.textSecondary)
            }

        } else {

            Button {
                showTipField = true
            } label: {
                Label(
                    localization.localizedString(for: "tips.add"),
                    systemImage: "plus"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundColor(colors.accent)
            }
            .accessibilityIdentifier("completion.addTip")
        }
    }

    var finalTotal: Decimal {
        
        finalServicePrices.values.reduce(Decimal(0)) {
            $0 + (AppFormatting.parseMoney($1) ?? 0)
        }
    }
}
