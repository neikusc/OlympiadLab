import AppKit
import SwiftUI
import UniformTypeIdentifiers
import OlympiadCore
import OlympiadContent

struct ParentWorkspace: View {
    let model: AppModel
    @State private var page = Page.students

    private enum Page: String, CaseIterable {
        case students = "Students"
        case questionBank = "Question Bank"
        case contestLibrary = "Contest Library"
        case data = "Data & Access"
    }

    var body: some View {
        VStack(spacing: 14) {
            Picker("Parent workspace section", selection: $page) {
                ForEach(Page.allCases.filter { $0 != .contestLibrary || !model.archivedContests.isEmpty }, id: \.self) { item in
                    Text(item.rawValue).tag(item)
                }
            }.pickerStyle(.segmented).labelsHidden().frame(width: model.archivedContests.isEmpty ? 360 : 490)
            switch page {
            case .students: ParentProfiles(model: model)
            case .questionBank: QuestionBankView(model: model)
            case .contestLibrary: ContestLibraryView(model: model)
            case .data: DataRecoveryView(model: model)
            }
        }.padding(20)
    }
}

private struct ParentProfiles: View {
    let model: AppModel
    @State private var selected: UUID?
    @State private var add = false
    @State private var name = ""
    @State private var credential = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Picker("Student", selection: $selected) {
                    Text("Select a profile").tag(nil as UUID?)
                    ForEach(model.profiles) { profile in Text("\(profile.name) · \(profile.disambiguator)").tag(Optional(profile.id)) }
                }.frame(maxWidth: 365)
                Button("Add Student", systemImage: "person.badge.plus") { name = ""; credential = ""; add = true }
            }
            Divider()
            if let profile = model.profiles.first(where: { $0.id == selected }) {
                TabView {
                    ParentDashboard(model: model, profile: profile).tabItem { Text("Progress") }
                    SettingsView(model: model, initial: profile, initialSettings: model.settings(profile.id) ?? TestSettings())
                        .tabItem { Text("Settings") }
                }.id(profile.id)
            } else {
                ContentUnavailableView("No student selected", systemImage: "person")
            }
        }
        .onAppear { if selected == nil { selected = model.profiles.first?.id } }
        .sheet(isPresented: $add) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Add a student").font(.title2.bold())
                TextField("Name", text: $name)
                SecureField("Student passphrase (optional)", text: $credential)
                Text("Use at least eight characters or leave blank for one-click access.").foregroundStyle(.secondary)
                HStack {
                    Button("Cancel", role: .cancel) { add = false }
                    Spacer()
                    Button("Create") {
                        Task { await model.perform {
                            selected = try await model.createProfile(name: name, password: credential)
                            add = false
                        } }
                    }.keyboardShortcut(.defaultAction)
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  || (!credential.isEmpty && credential.count < 8) || model.busy)
                }
            }.padding(24).frame(width: 435)
        }
    }
}

private struct SettingsView: View {
    let model: AppModel
    @State var initial: StudentProfile
    @State var initialSettings: TestSettings
    @State private var reset = false
    @State private var password = ""

    var body: some View {
        Form {
            Section("Profile") {
                TextField("Name", text: $initial.name)
                Picker("Grade", selection: $initial.grade) {
                    Text("Choose a grade").tag(nil as Int?)
                    ForEach(3...8, id: \.self) { grade in Text("Grade \(grade)").tag(Optional(grade)) }
                }.accessibilityIdentifier("student-grade")
            }
            Section("Test limits") {
                Stepper("Official tests per day: \(initialSettings.dailyLimit)", value: $initialSettings.dailyLimit, in: 1...20)
                TextField("Questions per test", value: $initialSettings.questionCount, format: .number)
                    .accessibilityIdentifier("questions-per-test")
                Stepper("Duration: \(initialSettings.durationMinutes) minutes", value: $initialSettings.durationMinutes, in: 1...180)
                Stepper("Numeric submissions: \(initialSettings.numericLimit)", value: $initialSettings.numericLimit, in: 1...20)
                Toggle("Allow finished tests to repeat", isOn: $initialSettings.allowRepeats)
                Toggle("Allow pausing", isOn: $initialSettings.allowPause)
                Toggle("Allow resuming after interruption", isOn: $initialSettings.allowResume)
                Stepper("Draft autosave: \(initialSettings.draftAutosaveSeconds.formatted()) seconds",
                        value: $initialSettings.draftAutosaveSeconds, in: 0.25...2, step: 0.25)
            }
            Section("Badges and learning") {
                Stepper("Copper: first \(initialSettings.copper) correct", value: $initialSettings.copper, in: 1...100)
                Stepper("Silver: \(initialSettings.silver) correct", value: $initialSettings.silver, in: 1...100)
                Stepper("Gold: \(initialSettings.gold) correct", value: $initialSettings.gold, in: 1...100)
                Toggle("Offer review hints when eligible", isOn: $initialSettings.reviewHints)
                Stepper("Hint levels: \(initialSettings.hintLevels)", value: $initialSettings.hintLevels, in: 0...12)
                Toggle("Show solutions in parent view", isOn: $initialSettings.parentSolutions)
            }
            HStack {
                Button("Save Settings") {
                    Task { await model.perform { try await model.updateProfile(initial, settings: initialSettings) } }
                }.buttonStyle(.borderedProminent).disabled(model.busy)
                Button("Change Student Sign-in") { password = ""; reset = true }
            }
        }.formStyle(.grouped)
            .sheet(isPresented: $reset) {
                VStack(alignment: .leading, spacing: 13) {
                    Text("Change \(initial.name)’s sign-in").font(.headline)
                    SecureField("New passphrase", text: $password)
                    Text("With no passphrase, anyone using this Mac account can open this student’s profile.")
                        .foregroundStyle(.secondary)
                    HStack {
                        Button("Cancel", role: .cancel) { reset = false }
                        Button("Allow One-click Sign-in") {
                            Task { await model.perform { try model.resetStudentCredential(initial.id, password: ""); reset = false } }
                        }.disabled(model.busy)
                        Button("Save Passphrase") {
                            Task { await model.perform { try model.resetStudentCredential(initial.id, password: password); reset = false } }
                        }.disabled(password.count < 8 || model.busy)
                    }
                }.padding(24).frame(width: 390)
            }
    }
}

struct QuestionBankView: View {
    let model: AppModel
    @State private var selected: ContentReview?
    @State private var reviewed = false
    @State private var filter: CatalogReviewState = .pendingReview

    private var records: [ContentReview] { model.catalog.reviews.filter { $0.state == filter } }

    var body: some View {
        Group {
            if let selected {
                review(selected)
            } else {
                revisionList
            }
        }.padding(15)
    }

    private var revisionList: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Question bank").font(.title2.bold())
                Spacer()
                Picker("Show", selection: $filter) {
                    Text("Pending").tag(CatalogReviewState.pendingReview)
                    Text("Approved").tag(CatalogReviewState.approved)
                    Text("Rejected").tag(CatalogReviewState.rejected)
                }.frame(width: 170)
                if model.role == .parent {
                    Button("Import Folder", systemImage: "folder.badge.plus") { importFolder() }
                    Menu("Stage Sample", systemImage: "square.and.arrow.down") {
                        ForEach(model.sampleFolders, id: \.self) { url in
                            Button(url.lastPathComponent.replacingOccurrences(of: "-", with: " ").capitalized) {
                                Task { await model.perform { try await model.importFolder(url) } }
                            }
                        }
                    }.accessibilityIdentifier("stage-sample").disabled(model.sampleFolders.isEmpty)
                }
            }
            Text("\(model.catalog.approvedTests.count) tests available for official selection.")
                .foregroundStyle(.secondary)
            if records.isEmpty {
                ContentUnavailableView("No \(filter == .pendingReview ? "pending" : filter.rawValue) revisions", systemImage: "books.vertical",
                                       description: Text("Imported content becomes available after structural validation and mathematical approval."))
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(records) { record in
                            HStack {
                                Image(systemName: record.kind == .test ? "list.number" : "function")
                                Text(record.revision.id)
                                Text("Revision \(record.revision.revision)").foregroundStyle(.secondary)
                                Spacer()
                                Button("Review") {
                                    reviewed = false
                                    selected = record
                                }.accessibilityIdentifier(record.revision.id)
                                .accessibilityLabel("Review \(record.revision.id), revision \(record.revision.revision)")
                            }
                            Divider()
                        }
                    }.padding(4)
                }
            }
        }
    }

    private func review(_ record: ContentReview) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(record.revision.id).font(.title2.bold())
                    Text("Revision \(record.revision.revision) · \(record.state.rawValue)")
                        .foregroundStyle(.secondary)
                    if let reviewer = record.reviewer, let date = record.reviewedAt {
                        Text("Reviewed by \(reviewer.role.rawValue) on \(date.formatted())")
                    }
                    if record.kind == .problem,
                       let problem = model.catalog.problems.first(where: { $0.reference == record.revision }) {
                        ProblemContentView(problem: problem, zoom: 1, asset: model.asset)
                        Text("Grades: " + problem.grades.map(String.init).joined(separator: ", "))
                        Text("Accepted: " + ([problem.rule.correctChoiceID].compactMap { $0 } + problem.rule.accepted).joined(separator: ", "))
                        Text("Solution").font(.headline)
                        Text(problem.solution)
                        ContentBlocksView(blocks: problem.solutionBlocks ?? [], zoom: 1, asset: model.asset)
                        Text("Hints").font(.headline)
                        ForEach(Array(problem.hints.enumerated()), id: \.offset) { _, hint in Text(hint) }
                        Text(problem.provenance).foregroundStyle(.secondary)
                    } else if let test = model.catalog.tests.first(where: { $0.reference == record.revision }) {
                        Text(test.title).font(.headline)
                        Text("Grades: " + test.grades.map(String.init).joined(separator: ", "))
                        if let provenance = test.provenance { Text(provenance) }
                        ForEach(Array(test.problems.enumerated()), id: \.offset) { index, reference in
                            Text("\(index + 1). \(reference.id) · revision \(reference.revision)")
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            if record.state == .pendingReview {
                Toggle("I reviewed this exact revision for accuracy, grade fit, and usage rights.", isOn: $reviewed)
                    .toggleStyle(.checkbox)
                    .accessibilityIdentifier("review-attestation")
                HStack {
                    Button("Reject Revision", role: .destructive) { decide(record, .reject) }
                    Button("Approve Revision") { decide(record, .approve) }.buttonStyle(.borderedProminent)
                        .disabled(!reviewed || model.busy)
                }
            }
            Button("Close", role: .cancel) { selected = nil }
        }
    }

    private func importFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Validate Folder"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task { await model.perform { try await model.importFolder(url) } }
    }

    private func decide(_ record: ContentReview, _ decision: CatalogReviewDecision) {
        Task { await model.perform { try await model.recordReview(record, decision: decision); selected = nil } }
    }
}

private struct DataRecoveryView: View {
    let model: AppModel
    @State private var password = ""
    @State private var developerPassword = ""
    @State private var zone = ""
    @State private var incoming: URL?
    @State private var confirmRestore = false

    var body: some View {
        Form {
            Section("Encrypted backups") {
                SecureField("Backup password", text: $password)
                HStack {
                    Button("Export Backup", systemImage: "arrow.down.to.line") { export() }
                    Button("Restore Backup", systemImage: "arrow.up.to.line") { chooseRestore() }
                }.disabled(password.isEmpty || model.busy)
                Text("The password is required to restore the backup. Device-local passphrases are excluded.").foregroundStyle(.secondary)
            }
            Section("Application calendar") {
                Picker("Time zone", selection: $zone) {
                    ForEach(Set(TimeZone.knownTimeZoneIdentifiers + [model.timeZone.identifier]).sorted(), id: \.self) { Text($0).tag($0) }
                }
                Button("Apply at Next Midnight") { Task { await model.perform { try await model.setTimeZone(zone) } } }
                    .disabled(zone == model.timeZone.identifier || model.busy)
            }
            Section("Developer access") {
                SecureField("Separate developer passphrase", text: $developerPassword)
                Button("Set Developer Passphrase") {
                    Task { await model.perform { try model.setDeveloperCredential(developerPassword); developerPassword = "" } }
                }.disabled(developerPassword.count < 8 || model.busy)
            }
        }.formStyle(.grouped)
        .onAppear { zone = model.timeZone.identifier }
        .confirmationDialog("Replace the active learning data?", isPresented: $confirmRestore, titleVisibility: .visible) {
            Button("Verify and Restore", role: .destructive) {
                guard let incoming else { return }
                let secret = password
                password = ""
                Task { await model.perform { try await model.restoreBackup(password: secret, from: incoming) } }
            }
        } message: {
            Text("Current records will be replaced only after verification and a recoverable copy of the current data is saved.")
        }
    }

    private func export() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Save Backup Here"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let secret = password
        password = ""
        Task { await model.perform { try await model.exportBackup(password: secret, in: url) } }
    }

    private func chooseRestore() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        incoming = url
        confirmRestore = true
    }
}

struct DeveloperWorkspace: View {
    let model: AppModel
    @State private var index = 0
    @State private var minutes = 5

    var body: some View {
        TabView {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Scratch validation").font(.title2.bold())
                    HStack {
                        Button("Validate Folder") {
                            let panel = NSOpenPanel()
                            panel.canChooseDirectories = true
                            panel.canChooseFiles = false
                            if panel.runModal() == .OK, let url = panel.url {
                                Task { await model.perform { try await model.importFolder(url); index = 0 } }
                            }
                        }
                        Menu("Preview Sample") {
                            ForEach(model.sampleFolders, id: \.self) { url in
                                Button(url.lastPathComponent) {
                                    Task { await model.perform { try await model.importFolder(url); index = 0 } }
                                }
                            }
                        }
                        Stepper("Duration: \(minutes) min", value: $minutes, in: 1...180)
                        Button("Run Scratch Test") { Task { await model.perform { try await model.runDeveloperChecks(minutes: minutes) } } }
                            .disabled(model.developerPreview == nil || model.busy)
                    }
                    Text(model.developerReport).foregroundStyle(.secondary)
                    if let preview = model.developerPreview, preview.problems.indices.contains(index) {
                        Picker("Problem", selection: $index) {
                            ForEach(preview.problems.indices, id: \.self) { idx in Text("\(idx + 1)").tag(idx) }
                        }.frame(width: 220)
                        ProblemContentView(problem: preview.problems[index], zoom: 1, asset: model.asset)
                    }
                }.frame(maxWidth: 850, alignment: .leading).padding(24)
            }.tabItem { Label("Scratch", systemImage: "hammer") }
            QuestionBankView(model: model).tabItem { Label("Publication Review", systemImage: "checkmark.seal") }
        }.padding(20)
    }
}
