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

struct ServerSettingsSection: View {
    @ObservedObject var model: ServerSettingsViewModel
    @ObservedObject private var state: ServerConnectionState
    @State private var showingEditor = false
    @State private var removing: ServerRecord?
    @State private var rowHeights: [UUID: CGFloat] = [:]
    @ScaledMetric private var initialRowHeight: CGFloat = 120

    init(model: ServerSettingsViewModel) {
        self.model = model
        _state = ObservedObject(wrappedValue: model.connectionState)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Gutter.rail) {
            InkSectionHeader("Your servers", eyebrow: "\(model.records.count) added")
            if !model.records.isEmpty {
                List {
                    ForEach(model.records, id: \.id) { record in
                        row(record)
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Ink.surface)
                            .background(GeometryReader { geometry in
                                Color.clear.preference(key: ServerRowHeightKey.self, value: [record.id: geometry.size.height])
                            })
                            .swipeActions {
                                Button("Remove", role: .destructive) { removing = record }
                            }
                    }
                }
                .listStyle(.plain)
                .scrollDisabled(true)
                .frame(height: model.records.reduce(0) { $0 + (rowHeights[$1.id] ?? initialRowHeight) })
                .onPreferenceChange(ServerRowHeightKey.self) { rowHeights.merge($0) { _, new in new } }
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Ink.hairline, lineWidth: 1))
                .padding(.horizontal, Gutter.page)
            }
            Button(ServerSettingsCopy.addTitle, systemImage: "plus") {
                model.beginAdd(); showingEditor = true
            }
            .frame(minHeight: 44)
            .padding(.horizontal, Gutter.page)
            .accessibilityIdentifier("serverSettings.add")
            if let error = model.errorMessage, !showingEditor {
                Text(error).font(.footnote).foregroundStyle(Ink.secondary).padding(.horizontal, Gutter.page)
                    .accessibilityIdentifier("serverSettings.error")
            }
        }
        .tint(Ink.seal)
        .sheet(isPresented: $showingEditor, onDismiss: { model.cancel() }) {
            ServerEditor(model: model)
        }
        .alert("Remove \(removing?.name ?? "")?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { record in
            Button("Remove", role: .destructive) {
                Task { _ = await model.remove(record) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { record in
            Text(ServerSettingsCopy.removal(record.name))
        }
    }

    private func row(_ record: ServerRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(record.name).font(.headline)
                let status = state.value(for: record)
                if !status.isEmpty { Text(status).font(.subheadline).foregroundStyle(Ink.secondary) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(record.name)
            .accessibilityValue(state.value(for: record))
            .accessibilityIdentifier("serverSettings.row.\(record.name)")
            HStack(spacing: Gutter.rail) {
                Button("Edit") { edit(record) }
                    .accessibilityLabel("Edit \(record.name)")
                    .accessibilityIdentifier("serverSettings.edit.\(record.name)")
                Button("Remove", role: .destructive) { removing = record }
                    .accessibilityLabel("Remove \(record.name)")
                    .accessibilityIdentifier("serverSettings.remove.\(record.name)")
            }
            .buttonStyle(.borderless)
            .frame(minHeight: 44)
        }
        .padding(14)
        .disabled(model.isBusy)
    }

    private func edit(_ record: ServerRecord) {
        Task { await model.beginEdit(record); showingEditor = true }
    }
}

private struct ServerRowHeightKey: PreferenceKey {
    static let defaultValue: [UUID: CGFloat] = [:]
    static func reduce(value: inout [UUID: CGFloat], nextValue: () -> [UUID: CGFloat]) {
        value.merge(nextValue()) { _, new in new }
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
