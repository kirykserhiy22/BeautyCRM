//
//  Untitled.swift
//  BeautyCRM
//
//  Created by Serhii Kiryk on 03.05.26.
//
import SwiftUI
import SwiftData
import PhotosUI

struct AppointmentFormView: View {
    @EnvironmentObject var currency: CurrencyManager
    @EnvironmentObject var localization: LocalizationManager
    @FocusState private var isClientFieldFocused: Bool

    let mode: AppointmentFormMode

    // Клієнт, з картки якого відкрили форму
    private let preselectedClientID: UUID?

    // «Записати так само»: візит, з якого беремо послуги, ціни й тривалість
    private let repeating: Appointment?

    // Запис зі списку «Чекають перенесення»: після збереження нового запису він зі списку зникає
    private let rescheduling: Appointment?

    init(
        mode: AppointmentFormMode = .create,
        initialDate: Date = Date(),
        initialDuration: Int = 60,
        preselectedClientID: UUID? = nil,
        repeating: Appointment? = nil,
        rescheduling: Appointment? = nil
    ) {
        self.mode = mode
        self.preselectedClientID = preselectedClientID
        self.repeating = repeating ?? rescheduling
        self.rescheduling = rescheduling

        _date = State(initialValue: initialDate)
        _duration = State(initialValue: initialDuration)

        _serviceState = State(
            initialValue: AppointmentCreateState(
                client: nil,
                selectedServices: [],
                customPrices: [:],
                startDate: initialDate,
                duration: initialDuration,
                notes: ""
            )
        )
    }

    // MARK: - ENV

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @EnvironmentObject var appState: AppState
    @EnvironmentObject var theme: ThemeManager

    // MARK: - DATA

    @Query(filter: #Predicate<Client> { $0.deletedAt == nil })
    private var clients: [Client]
    @Query(filter: #Predicate<Service> { $0.deletedAt == nil })
    private var services: [Service]
    @Query private var appointments: [Appointment]
    @Query(filter: #Predicate<DayOff> { $0.deletedAt == nil })
    private var dayOffs: [DayOff]
    @Query(filter: #Predicate<MyTimeBlock> { $0.deletedAt == nil })
    private var myTimeBlocks: [MyTimeBlock]
    @Query private var profiles: [UserProfile]

    // MARK: - CLIENT

    @State private var selectedClient: Client?
    @State private var clientSearch = ""
    @State private var showClientCreate = false
    @State private var showSuggestions = false

    // MARK: - SERVICES

    @State private var serviceState: AppointmentCreateState
    @State private var showServicePicker = false

    // MARK: - APPOINTMENT

    @State private var date: Date
    @State private var duration = 60
    @State private var notes = ""

    // Референси від клієнта: нові фото (ще не збережені) і вже додані, які майстер прибрав
    @State private var newReferences: [UIImage] = []
    @State private var removedReferenceIDs: Set<UUID> = []
    @State private var referenceItems: [PhotosPickerItem] = []

    // MARK: - UI

    @State private var errorMessage = ""
    // Запис щойно збережено, вікно закривається: щойно створений запис
    // не повинен на мить показатися «зайнятим часом» сам для себе
    @State private var didSave = false
    @State private var showDayOffWarning = false
    @State private var myTimeWarning: MyTimeBlock?
    @State private var showHoursWarning = false

    // Як виглядала форма відразу після відкриття — щоб знати, чи щось змінили
    @State private var initialSnapshot: String?

    private var colors: ThemeColors {
        theme.colors(for: theme.currentTheme)
    }
    
    
    
    
    private var userClients: [Client] {

        guard let userID = appState.session.userID else {
            return []
        }

        return clients.filter {
            $0.userID == userID
        }
    }


    private var userServices: [Service] {

        guard let userID = appState.session.userID else {
            return []
        }

        return services.filter {
            $0.userID == userID
        }
    }


    private var userAppointments: [Appointment] {

        guard let userID = appState.session.userID else {
            return []
        }

        return appointments.filter {
            $0.userID == userID
        }
    }


    // MARK: - BODY

    var body: some View {

        NavigationStack {

            ScrollView {

                VStack(spacing: 24) {

                    clientSection

                    servicesSection

                    totalSection

                    dateTimeSection

                    notesSection

                    referencesSection

                    if !errorMessage.isEmpty {
                        errorSection
                    }

                    actionButton
                }
                .padding()
            }
            .background(colors.background)
            .tint(colors.accent)
            // Гортання ховає клавіатуру
            .scrollDismissesKeyboard(.interactively)
            .keyboardDoneButton()
            .navigationTitle(modeTitle)
            .unsavedChangesGuard(hasChanges) {
                dismiss()
            }
            .onAppear {
                loadAppointmentIfNeeded()
                preselectClientIfNeeded()
                if initialSnapshot == nil {
                    initialSnapshot = snapshot
                }
            }
            .alert(
                localization.localizedString(for: "appointment.dayOff.title"),
                isPresented: $showDayOffWarning
            ) {
                Button(localization.localizedString(for: "common.cancel"), role: .cancel) {}
                Button(localization.localizedString(for: "appointment.dayOff.confirm")) {
                    saveCheckingMyTime()
                }
            } message: {
                Text(localization.localizedString(for: "appointment.dayOff.message"))
            }
            // «Мій час» майстра — можна, але питаємо з нотаткою
            .alert(
                localization.localizedString(for: "myTime.warning.title"),
                isPresented: Binding(
                    get: { myTimeWarning != nil },
                    set: { if !$0 { myTimeWarning = nil } }
                ),
                presenting: myTimeWarning
            ) { _ in
                Button(localization.localizedString(for: "common.cancel"), role: .cancel) {}
                Button(localization.localizedString(for: "myTime.warning.confirm")) {
                    saveCheckingHours()
                }
            } message: { block in
                Text(String(
                    format: localization.localizedString(for: "myTime.warning.message"),
                    block.note.isEmpty ? localization.localizedString(for: "myTime.title") : block.note,
                    "\(AppFormatting.clock(block.start))–\(AppFormatting.clock(block.end))"
                ))
            }
            // Поза робочими годинами — можна, але питаємо
            .alert(
                localization.localizedString(for: "appointment.outsideHours.title"),
                isPresented: $showHoursWarning
            ) {
                Button(localization.localizedString(for: "common.cancel"), role: .cancel) {}
                Button(localization.localizedString(for: "appointment.outsideHours.confirm")) {
                    saveAppointment()
                }
            } message: {
                Text(String(
                    format: localization.localizedString(for: "appointment.outsideHours.message"),
                    ownWorkingHours.rangeText
                ))
            }
            .sheet(isPresented: $showServicePicker) {

                ServicePickerView(
                    selectedIDs: Binding(
                        get: {
                            Set(serviceState.selectedServices.map { $0.id })
                        },
                        set: { newIDs in
                            serviceState.selectedServices = userServices.filter {
                                newIDs.contains($0.id)
                            }
                        }
                    ),
                    customPrices: $serviceState.customPrices
                )
                .environmentObject(appState)
                .environmentObject(theme)
            }
        }
    }
}

// MARK: - CLIENT SECTION

private extension AppointmentFormView {

    var clientSection: some View {

        VStack(alignment: .leading, spacing: 10) {

            FormSectionTitle(
                text: localization.localizedString(for: "appointment.client"),
                colors: colors
            )

            
            TextField(
                localization.localizedString(for: "appointment.clientNamePlaceholder"),
                text: $clientSearch
            )
            .focused($isClientFieldFocused)
            .onChange(of: clientSearch) { oldValue, newValue in

                guard oldValue != newValue else {
                    return
                }

                switch mode {

                case .create:

                    // Ім'я щойно вибраного клієнта — не привід знову показувати підказки
                    if ClientSearch.normalized(newValue) == selectedClient?.name {
                        return
                    }

                    showSuggestions = true

                case .edit(let appointment):

                    if newValue == appointment.clientName {
                        return
                    }

                    showSuggestions = true
                }
            }
            .textFieldStyle(.plain)
            .padding()
            .background(colors.card)
            .cornerRadius(14)


            if showSuggestions && !ClientSearch.normalized(clientSearch).isEmpty {

                VStack(spacing: 6) {

                    // Усі збіги; більше п'яти — гортаються в межах списку
                    ScrollView {
                    VStack(spacing: 6) {
                    ForEach(filteredClients, id: \.id) { client in

                        Button {
                            pickClient(client)
                        } label: {

                            HStack {

                                VStack(
                                    alignment: .leading,
                                    spacing: 4
                                ) {

                                    Text(client.name)
                                        .foregroundColor(colors.textPrimary)

                                    if let phone = client.phone {

                                        Text(phone)
                                            .font(.caption)
                                            .foregroundColor(colors.textSecondary)
                                    }
                                }

                                Spacer()
                            }
                            .padding()
                            .background(colors.card)
                            .cornerRadius(12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    }
                    }
                    .frame(maxHeight: filteredClients.count > 5 ? 300 : nil)
                    .scrollBounceBehavior(.basedOnSize)

                    // «Створити» є завжди: може бути тезка з іншими контактами
                    Button {
                            showClientCreate = true
                        } label: {

                            HStack {

                                Image(systemName: "plus.circle.fill")

                                Text(
                                    String(
                                        format: localization.localizedString(for: "appointment.createClient"),
                                        locale: localization.locale,
                                        ClientSearch.normalized(clientSearch)
                                    )
                                )

                                Spacer()
                            }
                            .padding()
                            .background(colors.cardSecondary)
                            .cornerRadius(12)
                        }
                        .buttonStyle(.plain)
                }
            }
        }
        .sheet(isPresented: $showClientCreate, onDismiss: selectCreatedClient) {

            ClientFormView(
                mode: .create,
                prefilledName: ClientSearch.normalized(clientSearch)
            )
        }
    }
}

// MARK: - SERVICES SECTION

private extension AppointmentFormView {

    var servicesSection: some View {

        VStack(alignment: .leading, spacing: 12) {

            FormSectionTitle(
                text: localization.localizedString(for: "appointment.services"),
                colors: colors
            )

            Button {
                showServicePicker = true
            } label: {

                HStack {
                    Image(systemName: "plus")
                    Text(localization.localizedString(for: "appointment.addServices"))
                    Spacer()
                }
                .foregroundColor(colors.accent)
                .padding()
                .background(colors.card)
                .cornerRadius(14)
            }

            if !serviceState.selectedServices.isEmpty || !serviceState.retainedItems.isEmpty {

                VStack(spacing: 10) {

                    // Послуги, видалені з прайсу: лишаються з погодженою ціною,
                    // прибрати можна лише вручну
                    ForEach(serviceState.retainedItems, id: \.id) { item in

                        HStack {

                            Text(item.serviceName)
                                .font(.subheadline.weight(.medium))

                            Spacer()

                            Text(currency.format(item.plannedPrice))
                                .foregroundColor(colors.textSecondary)

                            Button {
                                serviceState.retainedItems.removeAll { $0.id == item.id }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(colors.textSecondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding()
                        .background(colors.card)
                        .cornerRadius(12)
                    }

                    ForEach(serviceState.selectedServices, id: \.id) { service in

                        VStack(spacing: 8) {

                            HStack {

                                Text(service.name)
                                    .font(.subheadline.weight(.medium))

                                Spacer()

                                if service.pricingType == .fixed {

                                    Text(
                                     currency.format(serviceState.price(for: service))
                                    )
                                    .foregroundColor(colors.textSecondary)
                                    

                                } else {

                                    // Порожньо або не сума — ключ зникає, і запис не збережеться
                                    MoneyField(
                                        placeholder: localization.localizedString(for: "appointment.price"),
                                        value: Binding(
                                            get: {
                                                serviceState.customPrices[service.id]
                                            },
                                            set: {
                                                serviceState.customPrices[service.id] = $0
                                            }
                                        )
                                    )
                                    .frame(width: 100)
                                }
                            }
                        }
                        .padding()
                        .background(colors.card)
                        .cornerRadius(12)
                    }
                }

                if hasMissingPrice {
                    Text(localization.localizedString(for: "appointment.error.missingPrice"))
                        .font(.caption)
                        .foregroundColor(colors.danger)
                }
            }
        }
    }
}

// MARK: - TOTAL SECTION

private extension AppointmentFormView {

    var totalSection: some View {

        VStack(spacing: 6) {

            Text(localization.localizedString(for: "appointment.total"))
                .font(.subheadline)
                .foregroundColor(colors.textSecondary)

            Text(
             currency.format(
                serviceState.computedPlannedTotal
             )
            )
            .font(.system(size: 34, weight: .bold))
            .foregroundColor(colors.textPrimary)
        }
        .padding(.top, 8)
    }
}

// MARK: - DATE SECTION

private extension AppointmentFormView {

    var dateTimeSection: some View {

        VStack(alignment: .leading, spacing: 12) {

            FormSectionTitle(
                text: localization.localizedString(for: "appointment.dateTime"),
                colors: colors
            )

            VStack(spacing: 12) {

                DatePicker(
                    localization.localizedString(for: "appointment.start"),
                    selection: $date
                )

                Divider()
                    .overlay(colors.divider)

                Stepper(
                    String(
                        format: localization.localizedString(for: "appointment.duration"),
                        locale: localization.locale,
                        DurationText.text(duration, locale: localization.locale, localized: localization.localizedString(for:))
                    ),
                    value: $duration,
                    in: 15...600,
                    step: 15
                )
            }
            .foregroundColor(colors.textPrimary)
            .formCard(colors)
            if hasVisibleConflict {

                VStack(alignment: .leading, spacing: 6) {

                    Label(
                        localization.localizedString(for: "appointment.timeOccupied"),
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundColor(colors.danger)

                    if let start = conflictInfo.suggestedStart,
                       let end = conflictInfo.suggestedEnd {

                        Text(
                            String(
                                format: localization.localizedString(for: "appointment.nearestFreeSlot"),
                                locale: localization.locale,
                                time(start),
                                time(end)
                            )
                        )
                        .font(.caption)
                        .foregroundColor(colors.textSecondary)
                    }
                }
            }
        }
    }
}

// MARK: - NOTES SECTION

private extension AppointmentFormView {

    var notesSection: some View {

        VStack(alignment: .leading, spacing: 8) {

            FormSectionTitle(
                text: localization.localizedString(for: "appointment.notes"),
                colors: colors
            )

            TextField(
                localization.localizedString(for: "appointment.notesPlaceholder"),
                text: $notes,
                axis: .vertical
            )
            .lineLimit(4)
            .padding()
            .background(colors.card)
            .cornerRadius(14)
        }
    }
}

// MARK: - REFERENCES SECTION

private extension AppointmentFormView {

    // Уже збережені референси цього запису (під час редагування), без прибраних майстром
    var existingReferences: [ClientPhoto] {
        guard case .edit(let appointment) = mode, let client = selectedClient else {
            return []
        }
        return ClientPhotoService.references(for: appointment.id, in: client.photos)
            .filter { !removedReferenceIDs.contains($0.id) }
    }

    var referencesSection: some View {

        VStack(alignment: .leading, spacing: 8) {

            FormSectionTitle(
                text: localization.localizedString(for: "appointment.references"),
                colors: colors
            )

            ScrollView(.horizontal, showsIndicators: false) {

                HStack(spacing: 8) {

                    ForEach(existingReferences) { photo in
                        referenceTile(ClientPhotoStorage.loadThumbnail(from: photo.fileName)) {
                            removedReferenceIDs.insert(photo.id)
                        }
                    }

                    ForEach(Array(newReferences.enumerated()), id: \.offset) { index, image in
                        referenceTile(image) {
                            newReferences.remove(at: index)
                        }
                    }

                    PhotosPicker(selection: $referenceItems, matching: .images) {
                        Image(systemName: "plus")
                            .font(.title3)
                            .foregroundColor(colors.accent)
                            .frame(width: 64, height: 80)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(colors.accent, style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                            )
                    }
                    .accessibilityIdentifier("appointment.references.add")
                    .onChange(of: referenceItems) { _, items in
                        loadReferences(items)
                    }
                }
                .padding(.vertical, 2)
            }

            Text(localization.localizedString(for: "appointment.references.hint"))
                .font(.caption)
                .foregroundColor(colors.textSecondary)
        }
    }

    func referenceTile(_ image: UIImage?, onRemove: @escaping () -> Void) -> some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                colors.card
            }
        }
        .frame(width: 64, height: 80)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(alignment: .topTrailing) {
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill")
                    .font(.body)
                    .foregroundStyle(.white, .black.opacity(0.6))
            }
            .padding(3)
            .accessibilityLabel(Text(localization.localizedString(for: "common.delete")))
        }
    }

    func loadReferences(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        Task {
            for item in items {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let image = await Task.detached(priority: .userInitiated, operation: { UIImage(data: data) }).value
                else {
                    continue
                }
                newReferences.append(image)
            }
            referenceItems = []
        }
    }

    // Після збереження запису: прибрані — видалити, нові — у профіль клієнта (вкладка «Референси»)
    func saveReferences(appointmentID: UUID, client: Client) {

        if case .edit = mode {
            for photo in ClientPhotoService.references(for: appointmentID, in: client.photos)
            where removedReferenceIDs.contains(photo.id) {
                ClientPhotoService.deletePhoto(photo: photo, client: client, context: context)
            }
        }

        let images = newReferences
        guard !images.isEmpty else { return }

        Task {
            for image in images {
                let fileName = await Task.detached(priority: .userInitiated) {
                    ClientPhotoService.storeFiles(for: image)
                }.value
                if let fileName {
                    ClientPhotoService.addPhoto(
                        fileName: fileName,
                        kind: .reference,
                        appointmentID: appointmentID,
                        client: client,
                        context: context
                    )
                }
            }
        }
    }
}

// MARK: - ERROR SECTION

private extension AppointmentFormView {

    var errorSection: some View {

        Text(errorMessage)
            .foregroundColor(colors.danger)
            .font(.subheadline)
    }
}

// MARK: - ACTION BUTTON

private extension AppointmentFormView {

    var actionButton: some View {

        Button {
            if needsDayOffWarning {
                showDayOffWarning = true
            } else {
                saveCheckingMyTime()
            }
        } label: {

            Text(buttonTitle)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
                .background(
                    isValid
                    ? colors.buttonPrimary
                    : colors.buttonSecondary
                )
                .foregroundColor(isValid ? .white : colors.textSecondary)
                .cornerRadius(16)
        }
        .disabled(!isValid)
    }

    var buttonTitle: String {

        switch mode {

        case .create:
            return localization.localizedString(for: "appointment.createButton")

        case .edit:
            return localization.localizedString(for: "appointment.saveChanges")
        }
    }
}

// MARK: - HELPERS


private extension AppointmentFormView {

    // Збіг за початком імені чи прізвища: «Яна» знайде Яну, але не Тетяну
    var filteredClients: [Client] {
        ClientSearch.matches(userClients, query: clientSearch, name: \.name)
    }

    func pickClient(_ client: Client) {
        selectedClient = client
        clientSearch = client.name
        showSuggestions = false
        isClientFieldFocused = false
    }

    // Щойно створений у вікні клієнт — одразу вибраний у записі
    func selectCreatedClient() {
        let name = ClientSearch.normalized(clientSearch)
        guard !name.isEmpty,
              let created = userClients
                .filter({ $0.name == name && $0.createdAt > Date().addingTimeInterval(-600) })
                .max(by: { $0.createdAt < $1.createdAt })
        else { return }
        pickClient(created)
    }

    var totalPrice: Decimal {
        serviceState.computedPlannedTotal
    }

    private var conflictInfo: ConflictResult {

        AppointmentEngine.conflictResult(
            newStart: date,
            duration: duration,
            existing: userAppointments,
            ignoring: editingAppointmentID,
            workingHours: .workingHours(
                profiles.first { $0.authUserID == appState.session.userID }
            )
        )
    }

    // Новий запис на вихідний або перенесення на нього.
    // Якщо запис уже на цей день і дату не міняли, питати вдруге не треба.
    private var needsDayOffWarning: Bool {

        let own = dayOffs.filter { $0.userID == appState.session.userID }

        guard AppointmentEngine.isDayOff(date, dayOffs: own) else {
            return false
        }

        if case .edit(let appointment) = mode {
            return !Calendar.current.isDate(appointment.startDate, inSameDayAs: date)
        }

        return true
    }

    private var ownWorkingHours: DayTimeScale {
        .workingHours(profiles.first { $0.authUserID == appState.session.userID })
    }

    // Новий запис (або змінений час) поза робочими годинами з налаштувань
    private var needsHoursWarning: Bool {
        guard AppointmentEngine.isOutsideWorkingHours(start: date, duration: duration, workingHours: ownWorkingHours) else {
            return false
        }
        if case .edit(let appointment) = mode {
            return appointment.startDate != date || appointment.duration != duration
        }
        return true
    }

    // Запис на «Мій час» (новий або змінений час) — спершу питаємо
    private func saveCheckingMyTime() {
        if let block = conflictingMyTime {
            myTimeWarning = block
        } else {
            saveCheckingHours()
        }
    }

    private var conflictingMyTime: MyTimeBlock? {
        if case .edit(let appointment) = mode,
           appointment.startDate == date, appointment.duration == duration {
            return nil
        }
        let own = myTimeBlocks.filter { $0.userID == appState.session.userID }
        return AppointmentEngine.myTimeConflict(start: date, duration: duration, blocks: own)
    }

    private func saveCheckingHours() {
        if needsHoursWarning {
            showHoursWarning = true
        } else {
            saveAppointment()
        }
    }

    private var editingAppointmentID: UUID? {

        switch mode {

        case .create:
            return nil

        case .edit(let appointment):
            return appointment.id
        }
    }

    var isValid: Bool {

        guard selectedClient != nil else {
            return false
        }

        guard !serviceState.selectedServiceIDs.isEmpty else {
            return false
        }

        guard !hasMissingPrice else {
            return false
        }

        return !hasVisibleConflict
    }

    // Конфлікт показуємо, лише поки запис не збережено
    var hasVisibleConflict: Bool {
        !didSave && conflictInfo.hasConflict
    }

    // Є послуга зі змінною ціною без введеної суми
    var hasMissingPrice: Bool {
        AppointmentEngine.hasMissingPrice(
            services: serviceState.selectedServices,
            selectedServiceIDs: serviceState.selectedServiceIDs,
            customPrices: serviceState.customPrices
        )
    }

    func saveAppointment() {

        guard let userID = appState.session.userID,
              let client = selectedClient
        else {
            return
        }

        switch mode {

        case .create:

            let result = AppointmentEngine.createAppointment(
                context: context,
                userID: userID,
                client: client,
                services: userServices,
                selectedServiceIDs: serviceState.selectedServiceIDs,
                customPrices: serviceState.customPrices,
                startDate: date,
                duration: duration,
                notes: notes,
                existingAppointments: userAppointments
            )

            switch result {

            case .success(let created):
                saveReferences(appointmentID: created.id, client: client)
                if let rescheduling {
                    AppointmentEngine.finishReschedule(appointment: rescheduling)
                }
                // Зберігаємо одразу, а не «колись автоматично»
                if context.saveReportingErrors() {
                    didSave = true
                    dismiss()
                }

            case .failure(let error):
                errorMessage = localization.localizedString(for: error.localizationKey)
            }

        case .edit(let appointment):

            let result = AppointmentEngine.updateAppointment(
                appointment: appointment,
                client: client,
                services: userServices,
                selectedServiceIDs: serviceState.selectedServiceIDs,
                customPrices: serviceState.customPrices,
                startDate: date,
                duration: duration,
                notes: notes,
                existingAppointments: userAppointments
            )

            switch result {

            case .success:
                saveReferences(appointmentID: appointment.id, client: client)
                // Зберігаємо одразу, а не «колись автоматично»
                if context.saveReportingErrors() {
                    didSave = true
                    dismiss()
                }

            case .failure(let error):
                errorMessage = localization.localizedString(for: error.localizationKey)
            }
        }
    }

    var modeTitle: String {
        switch mode {
        case .create:
            return localization.localizedString(for: "appointment.createTitle")

        case .edit:
            return localization.localizedString(for: "appointment.editTitle")
        }
    }

    func preselectClientIfNeeded() {

        guard
            case .create = mode,
            selectedClient == nil,
            let preselectedClientID,
            let client = userClients.first(where: { $0.id == preselectedClientID })
        else {
            return
        }

        selectedClient = client
        clientSearch = client.name
        showSuggestions = false

        // Ті самі послуги й тривалість, що минулого разу; дату й час майстер вибирає сам
        if let repeating {
            let plan = ClientVisitHistory.repeatPlan(of: repeating, services: userServices)
            serviceState.selectedServices = plan.services
            serviceState.customPrices = plan.customPrices
            duration = repeating.duration
        }
    }

    func loadAppointmentIfNeeded() {

        guard case .edit(let appointment) = mode else {
            return
        }

        clientSearch = appointment.clientName
        showSuggestions = false

        selectedClient = userClients.first {
            $0.id == appointment.clientID
        }

        serviceState.selectedServices = appointment.services.compactMap { item in
            userServices.first { $0.id == item.serviceID }
        }

        // Послуги, яких уже немає в прайсі, не губляться
        serviceState.retainedItems = appointment.services.filter { item in
            !userServices.contains { $0.id == item.serviceID }
        }

        // Погоджені ціни запису — і для фіксованих, і для змінних послуг
        let prices = Dictionary(
            appointment.services.map { ($0.serviceID, $0.plannedPrice) },
            uniquingKeysWith: { first, _ in first }
        )
        serviceState.agreedPrices = prices
        serviceState.customPrices = prices

        date = appointment.startDate
        duration = appointment.duration
        notes = appointment.notes ?? ""
    }

    func time(_ date: Date) -> String {
        AppFormatting.clock(date)
    }

    // Усе, що майстер може змінити у формі
    var snapshot: String {
        let services = serviceState.selectedServices.map(\.id.uuidString).sorted().joined(separator: ",")
        let prices = serviceState.customPrices
            .map { "\($0.key.uuidString)=\($0.value)" }
            .sorted()
            .joined(separator: ",")
        let retained = serviceState.retainedItems.map(\.id.uuidString).sorted().joined(separator: ",")
        let references = "\(newReferences.count)-\(removedReferenceIDs.count)"
        return [clientSearch, services, prices, retained, "\(date.timeIntervalSince1970)", "\(duration)", notes, references]
            .joined(separator: "|")
    }

    var hasChanges: Bool {
        guard let initialSnapshot else { return false }
        return snapshot != initialSnapshot
    }
}
