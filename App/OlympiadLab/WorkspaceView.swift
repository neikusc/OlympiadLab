import SwiftUI
import OlympiadCore

struct WorkspaceView: View {
    @Bindable var model: AppModel
    @State private var page: WorkspacePage = .home
    @State private var attemptID: UUID?
    @State private var textScale = 1.0

    var body: some View {
        Group {
            if let role = model.role {
                workspace(role)
            } else {
                AccessView(model: model)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .alert("OlympiadLab", isPresented: Binding(get: { model.error != nil }, set: { if !$0 { model.error = nil } })) {
            Button("OK", role: .cancel) { model.error = nil }
        } message: { Text(model.error ?? "") }
        .sheet(isPresented: Binding(get: { model.recoveryCode != nil }, set: { if !$0 { model.recoveryCode = nil } })) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Parent recovery code").font(.title2.bold())
                Text("Keep this code privately. Parent recovery on a shared Mac requires both this code and system authentication.")
                    .foregroundStyle(.secondary)
                Text(model.recoveryCode ?? "").font(.system(.body, design: .monospaced)).textSelection(.enabled)
                Button("Done") { model.recoveryCode = nil }.keyboardShortcut(.defaultAction)
            }.padding(28).frame(width: 540)
        }
        .onChange(of: model.role) { _, _ in page = .home; attemptID = nil }
        .task(id: model.ready) {
            guard model.ready else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled else { break }
                await model.checkClock()
            }
        }
    }

    private func workspace(_ role: LearningRole) -> some View {
        VStack(spacing: 0) {
            HStack {
                Label("OlympiadLab", systemImage: "function")
                    .font(model.studentID == nil ? .headline : StudentReadingStyle.font(17, weight: .bold))
                Spacer()
                if case let .student(id) = role {
                    if let profile = model.profiles.first(where: { $0.id == id }) {
                        Text(profile.name).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Button("Dashboard", systemImage: "house") { page = .home }
                    if !model.archivedContests.isEmpty {
                        Button("Contest Library", systemImage: "books.vertical") { page = .contests }
                    }
                    Menu("Text size", systemImage: "textformat.size") {
                        ForEach([1.0, 1.25, 1.5, 1.75, 2.0], id: \.self) { value in
                            Button("\(Int(value * 100))%") { textScale = value }
                        }
                    }
                } else {
                    Text(role == .parent ? "Parent workspace" : "Developer workspace")
                        .foregroundStyle(.secondary)
                }
                Button("Lock", systemImage: "lock") { Task { await model.lock() } }
                    .disabled(model.busy)
            }
            .controlSize(model.studentID == nil ? .regular : .large)
            .padding(.horizontal, 24).padding(.vertical, 14)
            Divider()
            if let notice = model.notice {
                HStack {
                    Label(notice, systemImage: "info.circle").foregroundStyle(.secondary)
                    Spacer()
                    Button("Dismiss", systemImage: "xmark") { model.notice = nil }
                        .labelStyle(.iconOnly).buttonStyle(.borderless)
                }
                .padding(.horizontal, 24).padding(.vertical, 8)
            }
            switch role {
            case let .student(id):
                switch page {
                case .home:
                    StudentDashboard(model: model, owner: id, open: { id, review in
                        attemptID = id
                        page = review ? .review : .test
                    }, start: {
                        Task { await model.perform { attemptID = try await model.start(); page = .test } }
                    }, openContests: { page = .contests })
                case .contests:
                    ContestLibraryView(model: model, zoom: textScale)
                case .test:
                    if let attemptID, let attempt = model.attempt(attemptID, owner: id) {
                        OfficialTestView(model: model, attempt: attempt, scale: textScale) {
                            page = .review
                        }.id(attemptID)
                    }
                case .review:
                    if let attemptID, let attempt = model.attempt(attemptID, owner: id) {
                        ReviewView(model: model, attempt: attempt, scale: textScale).id(attemptID)
                    }
                }
            case .parent:
                ParentWorkspace(model: model)
            case .developer:
                DeveloperWorkspace(model: model)
            }
        }.tint(model.studentID == nil ? .accentColor : StudentReadingStyle.accent)
    }
}

private enum WorkspacePage { case home, contests, test, review }

private struct AccessView: View {
    let model: AppModel
    @State private var mode: Mode?
    @State private var passphrase = ""
    @State private var name = ""
    @State private var code = ""
    @State private var retryDate: Date?
    @State private var recoveryError: String?

    private enum Mode: Identifiable {
        case student(StudentProfile), parent, developer, create, setup, recover
        var id: String {
            switch self {
            case let .student(profile): profile.id.uuidString
            case .parent: "parent"
            case .developer: "developer"
            case .create: "create"
            case .setup: "setup"
            case .recover: "recover"
            }
        }
        var title: String {
            switch self {
            case let .student(profile): "Open \(profile.name)’s workspace"
            case .parent: "Parent access"
            case .developer: "Developer access"
            case .create: "Create a student profile"
            case .setup: "Set up parent access"
            case .recover: "Recover parent access"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Label("OlympiadLab", systemImage: "function")
                    .font(.system(size: 42, weight: .semibold, design: .serif))
                    .foregroundStyle(.tint)
                Text("Choose a workspace").font(.title2)
                if !model.ready {
                    ProgressView("Opening local workspace")
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(model.profiles) { profile in
                            Button { chooseStudent(profile) } label: {
                                HStack {
                                    Image(systemName: "person.crop.circle")
                                    Text(profile.name)
                                    Text(profile.disambiguator).foregroundStyle(.secondary).font(.caption.monospaced())
                                    Spacer()
                                    if let grade = profile.grade { Text("Grade \(grade)").foregroundStyle(.secondary) }
                                    Image(systemName: "chevron.right").foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(10)
                            }.buttonStyle(.bordered).disabled(model.busy)
                                .accessibilityLabel("\(profile.name), profile \(profile.disambiguator)")
                        }
                        Button("Create student profile", systemImage: "person.badge.plus") { begin(.create) }
                    }
                    Divider()
                    HStack {
                        if model.configuredParent {
                            Button("Parent access", systemImage: "lock") { begin(.parent) }
                        } else if !model.recoveryRequired {
                            Button("Set up parent access", systemImage: "lock.open") { begin(.setup) }
                        }
                        if model.configuredParent || model.recoveryRequired {
                            Button("Recover parent access") { begin(.recover) }
                        }
                        if model.configuredDeveloper {
                            Button("Developer access") { begin(.developer) }
                        }
                    }
                }
            }
            .frame(maxWidth: 560, alignment: .leading)
            .padding(46).frame(maxWidth: .infinity)
        }
        .sheet(item: $mode) { mode in
            VStack(alignment: .leading, spacing: 15) {
                Text(mode.title).font(.title2.bold())
                if case .create = mode { TextField("Name", text: $name) }
                if case .recover = mode {
                    SecureField("Recovery code", text: $code)
                }
                SecureField(mode.id == "create" ? "Passphrase (optional)" :
                            mode.id == "recover" ? "New parent passphrase" : "Passphrase", text: $passphrase)
                if mode.id == "create" {
                    Text("Use at least eight characters or leave blank for one-click access.").foregroundStyle(.secondary)
                } else if mode.id == "setup" || mode.id == "recover" {
                    Text("Use at least eight characters.").foregroundStyle(.secondary)
                }
                if let error = recoveryError ?? model.error { Text(error).foregroundStyle(.red) }
                if let retryDate {
                    Text("Too many attempts. Try again in \(retryDate, style: .timer).")
                        .monospacedDigit()
                        .task(id: retryDate) {
                            while retryDate > .now {
                                do { try await Task.sleep(for: .seconds(retryDate.timeIntervalSinceNow)) }
                                catch { return }
                            }
                            self.retryDate = nil
                        }
                }
                HStack {
                    Button("Cancel", role: .cancel) { model.error = nil; self.mode = nil }
                    Spacer()
                    Button("Continue") {
                        Task {
                            await model.perform {
                                switch mode {
                                case let .student(p): try await model.login(.student(p.id), password: passphrase)
                                case .parent: try await model.login(.parent, password: passphrase)
                                case .developer: try await model.login(.developer, password: passphrase)
                                case .create: _ = try await model.createProfile(name: name, password: passphrase)
                                case .setup: try await model.setupParent(passphrase)
                                case .recover:
                                    recoveryError = nil
                                    do {
                                        try await model.recoverParent(code: code, password: passphrase)
                                    } catch {
                                        retryDate = model.recoveryRetryDate()
                                        if retryDate == nil || (error as? AppAccessError) != .locked {
                                            recoveryError = error.localizedDescription
                                        }
                                        return
                                    }
                                }
                                self.mode = nil
                            }
                        }
                    }.keyboardShortcut(.defaultAction)
                        .disabled(model.busy || retryDate != nil || (mode.id == "create"
                            ? name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (!passphrase.isEmpty && passphrase.count < 8)
                            : passphrase.isEmpty))
                }
            }.padding(25).frame(width: 420)
        }
    }

    private func begin(_ mode: Mode) {
        name = ""; passphrase = ""; code = ""; model.error = nil
        recoveryError = nil
        retryDate = mode.id == "recover" ? model.recoveryRetryDate() : nil
        self.mode = mode
    }

    private func chooseStudent(_ profile: StudentProfile) {
        model.error = nil
        Task { await model.perform {
            if try model.allowsPasswordlessAccess(for: profile.id) {
                try await model.login(.student(profile.id), password: "")
            } else {
                begin(.student(profile))
            }
        } }
    }
}
