import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var cards: [LearningCard]
    @Query private var reflections: [DailyReflection]
    @Query private var articleNotes: [ArticleNote]
    @Query private var readingSaves: [ReadingSave]
    @Query private var reviewedArticles: [ReviewedArticle]
    private var mentor = MentorSettings()

    @State private var apiKey = ""
    @State private var keyStatus = ""
    @State private var hasSavedKey = false
    @State private var connectionStatus = ""
    @State private var isTesting = false
    @State private var exportURL: URL?
    @State private var exportError: String?
    @State private var showingDeleteConfirmation = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Mentor") {
                    Picker("Mode", selection: mentor.choiceBinding) {
                        ForEach(ProviderChoice.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .disabled(isTesting)
                    if mentor.usesRemoteProvider {
                        TextField("Model", text: mentor.model)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .disabled(isTesting)
                        Toggle("Allow sharing with \(mentor.choice.rawValue)", isOn: mentor.consent)
                        Text(mentor.choice == .anthropic
                             ? "Claude can receive your typed learning text. In Read, Ask Claude also sends the passage you select."
                             : "OpenAI can receive your typed learning text.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let account = mentor.choice.keychainAccount {
                    Section("\(mentor.choice.rawValue) API key") {
                        SecureField("API key", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button("Save to Keychain") { saveKey(account: account) }
                            .disabled(isTesting || apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        Button("Remove saved key", role: .destructive) { removeKey(account: account) }
                            .disabled(isTesting || !hasSavedKey)
                        if !keyStatus.isEmpty { Text(keyStatus).font(.caption).foregroundStyle(.secondary) }
                    }
                }

                if mentor.choice != .manual {
                    Section("Connection") {
                        Button {
                            Task { await testConnection() }
                        } label: {
                            if isTesting { ProgressView() } else { Text("Test connection") }
                        }
                        .disabled(isTesting || (mentor.usesRemoteProvider && !mentor.canSendRemoteRequests))
                        if !connectionStatus.isEmpty { Text(connectionStatus).font(.caption).foregroundStyle(.secondary) }
                    }
                }

                Section("Learning data") {
                    Button("Prepare JSON export") { prepareExport() }
                    if let exportURL {
                        ShareLink(item: exportURL) { Label("Share export", systemImage: "square.and.arrow.up") }
                    }
                    if let exportError { Text(exportError).font(.caption).foregroundStyle(.red) }
                    Button("Delete all learning data", role: .destructive) { showingDeleteConfirmation = true }
                }

                Section("Privacy and safety") {
                    Label("No analytics or tracking", systemImage: "eye.slash")
                    Label("Publisher content is not captured automatically", systemImage: "doc.badge.ellipsis")
                    Label("AI responses are untrusted feedback—not investment advice", systemImage: "exclamationmark.shield")
                }

                Section("About") {
                    LabeledContent("Version", value: appVersion)
                    Link("OpenAI API documentation", destination: URL(string: "https://developers.openai.com/api/docs")!)
                    Link("Anthropic API documentation", destination: URL(string: "https://platform.claude.com/docs/en/api/overview")!)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .confirmationDialog("Delete all learning data?", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
                Button("Delete permanently", role: .destructive) { deleteAllData() }
            } message: {
                Text("This permanently deletes cards, reflections, and article activity, including saved passages and Claude answers.")
            }
            .onAppear { loadKeyStatus() }
            .onChange(of: mentor.choice) {
                apiKey = ""
                connectionStatus = ""
                loadKeyStatus()
            }
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }

    private func saveKey(account: String) {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try KeychainStore.save(trimmed, account: account)
            apiKey = ""
            loadKeyStatus()
            connectionStatus = ""
        } catch { keyStatus = error.localizedDescription }
    }

    private func removeKey(account: String) {
        do {
            try KeychainStore.delete(account: account)
            apiKey = ""
            hasSavedKey = false
            keyStatus = "API key removed."
            connectionStatus = ""
        } catch { keyStatus = error.localizedDescription }
    }

    private func loadKeyStatus() {
        guard let account = mentor.choice.keychainAccount else {
            keyStatus = ""
            hasSavedKey = false
            return
        }
        do {
            hasSavedKey = try KeychainStore.read(account: account) != nil
            keyStatus = hasSavedKey ? "API key saved on this device. Enter a new key to replace it." : "No API key saved."
        } catch { keyStatus = error.localizedDescription }
    }

    @MainActor
    private func testConnection() async {
        guard !isTesting, mentor.choice != .manual else { return }
        isTesting = true
        connectionStatus = ""
        defer { isTesting = false }
        do {
            let provider = try ProviderFactory.make(
                choice: mentor.choice,
                model: mentor.model.wrappedValue,
                sharingConsent: mentor.canSendRemoteRequests
            )
            connectionStatus = try await provider.connectionTest()
        } catch { connectionStatus = error.localizedDescription }
    }

    private func prepareExport() {
        do {
            exportURL = try ExportService.writeTemporaryFile(cards: cards, reflections: reflections)
            exportError = nil
        } catch { exportError = "Export failed: \(error.localizedDescription)" }
    }

    private func deleteAllData() {
        cards.forEach(modelContext.delete)
        reflections.forEach(modelContext.delete)
        articleNotes.forEach(modelContext.delete)
        readingSaves.forEach(modelContext.delete)
        reviewedArticles.forEach(modelContext.delete)
        try? modelContext.save()
        exportURL = nil
    }
}
