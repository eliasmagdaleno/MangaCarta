import SwiftUI

private struct ServerSettingsEnvironmentKey: EnvironmentKey {
    static let defaultValue: ServerSettingsViewModel? = nil
}
extension EnvironmentValues {
    var serverSettings: ServerSettingsViewModel? {
        get { self[ServerSettingsEnvironmentKey.self] }
        set { self[ServerSettingsEnvironmentKey.self] = newValue }
    }
}

/// Settings > Sources > Your servers. Absent when the app has no server store.
struct ServerSettingsLink: View {
    @ObservedObject var model: ServerSettingsViewModel

    var body: some View {
        SettingsLink(title: "Your servers", value: model.records.isEmpty ? "None" : "\(model.records.count)",
                     destination: .servers, identifier: "settings.servers")
    }
}

struct ServerSettingsPage: View {
    @Environment(\.serverSettings) private var model

    var body: some View {
        if let model { ServerListPage(model: model) }
    }
}

struct ServerPage: View {
    let serverID: UUID
    @Environment(\.serverSettings) private var model

    var body: some View {
        if let model { ServerDetailPage(serverID: serverID, model: model) }
    }
}

private struct ServerListPage: View {
    @ObservedObject var model: ServerSettingsViewModel
    @ObservedObject private var state: ServerConnectionState
    @EnvironmentObject private var registry: SourceRegistry
    @State private var showingEditor = false

    init(model: ServerSettingsViewModel) {
        self.model = model
        _state = ObservedObject(wrappedValue: model.connectionState)
    }

    var body: some View {
        SettingsList {
            Section {
                ForEach(model.records, id: \.id) { record in
                    let status = state.value(for: record)
                    SettingsLink(title: record.name, subtitle: status.isEmpty ? nil : status,
                                 value: registry.activeSourceID == record.sourceID ? "Browsing" : nil,
                                 destination: .server(record.id),
                                 identifier: "serverSettings.row.\(record.name)")
                }
                SettingsActionRow(title: ServerSettingsCopy.addTitle) {
                    model.beginAdd()
                    showingEditor = true
                }
                .accessibilityIdentifier("serverSettings.add")
            } footer: {
                SettingsFooter("Read from a server you run, such as Komga or Kavita.")
            }
            if !showingEditor { ServerErrorSection(message: model.errorMessage) }
        }
        .navigationTitle("Your servers")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingEditor, onDismiss: model.cancel) {
            ServerEditor(model: model)
        }
    }
}

private struct ServerDetailPage: View {
    let serverID: UUID
    @ObservedObject var model: ServerSettingsViewModel
    @ObservedObject private var state: ServerConnectionState
    @Environment(\.dismiss) private var dismiss
    @State private var showingEditor = false
    @State private var confirmingRemoval = false

    init(serverID: UUID, model: ServerSettingsViewModel) {
        self.serverID = serverID
        self.model = model
        _state = ObservedObject(wrappedValue: model.connectionState)
    }

    private var record: ServerRecord? { model.records.first { $0.id == serverID } }

    var body: some View {
        SettingsList {
            if let record {
                Section {
                    BrowseSourceRow(sourceID: record.sourceID, name: record.name)
                    let status = state.value(for: record)
                    if !status.isEmpty { SettingsRow(title: "Status", value: status) }
                }
                Section {
                    SettingsActionRow(title: ServerSettingsCopy.editTitle) {
                        Task { await model.beginEdit(record); showingEditor = true }
                    }
                    .accessibilityLabel("Edit \(record.name)")
                    .accessibilityIdentifier("serverSettings.edit.\(record.name)")
                    SettingsActionRow(title: "Remove server", role: .destructive) { confirmingRemoval = true }
                        .accessibilityLabel("Remove \(record.name)")
                        .accessibilityIdentifier("serverSettings.remove.\(record.name)")
                }
                .disabled(model.isBusy)
            }
            if !showingEditor { ServerErrorSection(message: model.errorMessage) }
        }
        .navigationTitle(record?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingEditor, onDismiss: model.cancel) {
            ServerEditor(model: model)
        }
        .alert("Remove \(record?.name ?? "")?", isPresented: $confirmingRemoval, presenting: record) { record in
            Button("Remove", role: .destructive) {
                Task { if await model.remove(record) { dismiss() } }
            }
            Button("Cancel", role: .cancel) {}
        } message: { record in
            Text(ServerSettingsCopy.removal(record.name))
        }
    }
}

private struct ServerErrorSection: View {
    let message: String?

    var body: some View {
        if let message {
            Section {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Ink.secondary)
                    .accessibilityIdentifier("serverSettings.error")
            }
        }
    }
}

private struct ServerEditor: View {
    @ObservedObject var model: ServerSettingsViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @FocusState private var usernameFocused: Bool
    @State private var probeTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            Form {
                Section("Address") {
                    TextField("Address", text: $model.address)
                        .keyboardType(.URL).textContentType(.URL)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("serverSettings.address")
                    if let url = URL(string: model.resolvedAddress), !model.resolvedAddress.isEmpty {
                        ForEach(ServerAddress.candidates(url), id: \.self) { candidate in
                            Text(candidate.absoluteString).font(.footnote).foregroundStyle(Ink.secondary)
                                .accessibilityIdentifier("serverSettings.resolvedAddress")
                        }
                    }
                    if model.showsCleartextWarning {
                        Text(ServerSettingsCopy.cleartextWarning).font(.footnote)
                            .accessibilityIdentifier("serverSettings.cleartextWarning")
                    }
                }
                Section("Sign-in") {
                    Picker("Sign-in", selection: $model.authMode) {
                        Text("Username & password").tag(ServerAuthMode.basic)
                        Text("None").tag(ServerAuthMode.none)
                    }.pickerStyle(.segmented)
                    if model.authMode == .basic {
                        TextField("Username", text: $model.username)
                            .textContentType(.username).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .focused($usernameFocused)
                            .accessibilityIdentifier("serverSettings.username")
                        SecureField("Password", text: $model.password).textContentType(.password)
                            .accessibilityIdentifier("serverSettings.password")
                    }
                }
                Section("Name") {
                    TextField("Name", text: $model.name).accessibilityIdentifier("serverSettings.name")
                }
                Section {
                    Button("Test and save") { save(anyway: false) }
                        .accessibilityIdentifier("serverSettings.testAndSave")
                    if let result = model.resultMessage { Text(result).font(.footnote) }
                    if let error = model.errorMessage {
                        Text(error).font(.footnote).accessibilityIdentifier("serverSettings.probeError")
                        if model.connectionState.value(for: model.draftID) == "Sign in again" {
                            Button("Edit sign-in") { usernameFocused = true }
                        }
                    }
                    if model.showsLocalNetworkHint {
                        Text(ServerSettingsCopy.localNetworkHint).font(.footnote)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                    if model.canSaveAnyway {
                        Button("Save anyway") { save(anyway: true) }
                            .accessibilityIdentifier("serverSettings.saveAnyway")
                    }
                    if model.isBusy { ProgressView() }
                }
            }
            .disabled(model.isBusy)
            .navigationTitle(model.isEditing ? ServerSettingsCopy.editTitle : ServerSettingsCopy.addTitle)
            .navigationBarTitleDisplayMode(.inline)
            .tint(Ink.seal)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { cancelProbe(); dismiss() }
                }
            }
            .onChange(of: model.errorMessage) { _, message in
                if let message { AccessibilityNotification.Announcement(message).post() }
            }
            .onChange(of: model.resultMessage) { _, message in
                if let message { AccessibilityNotification.Announcement(message).post() }
            }
        }
        .onDisappear { cancelProbe() }
    }

    private func save(anyway: Bool) {
        probeTask = Task {
            let saved = anyway ? await model.saveAnyway() : await model.testAndSave()
            if saved, !Task.isCancelled { dismiss() }
        }
    }

    private func cancelProbe() {
        model.cancel()
        probeTask?.cancel()
        probeTask = nil
    }
}
