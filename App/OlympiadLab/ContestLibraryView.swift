import PDFKit
import SwiftUI
import OlympiadCore

struct ArchivedContest: Decodable, Identifiable, Sendable {
    let id: String
    let title: String
    let subject: String
    let year: Int
    let grades: String
    let hasSolutions: Bool
    let documentDigest: String?
    let choices: [String]?
    let questionPages: [Int]?
    let answerKey: [String]?

    var sheet: (digest: String, choices: [String], pages: [Int], answerKey: [String]?)? {
        guard let documentDigest, let choices, let questionPages,
              (1...200).contains(questionPages.count), questionPages.allSatisfy({ $0 >= 0 }),
              (2...12).contains(choices.count), Set(choices).count == choices.count,
              answerKey.map({ $0.count == questionPages.count && $0.allSatisfy(choices.contains) }) ?? true else { return nil }
        return (documentDigest, choices, questionPages, answerKey)
    }

    static func load(in directory: URL) -> [Self] {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("index.json")),
              let contests = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        return contests.filter { contest in
            !contest.id.isEmpty && contest.id.utf8.allSatisfy { byte in
                (97...122).contains(byte) || (48...57).contains(byte) || byte == 45
            } && FileManager.default.isReadableFile(atPath: contest.document(in: directory).path)
        }
    }

    func document(in directory: URL, solutions: Bool = false) -> URL {
        directory.appendingPathComponent(id, isDirectory: true)
            .appendingPathComponent(solutions ? "solutions.pdf" : "problems.pdf")
    }
}

struct ContestLibraryView: View {
    let model: AppModel
    @State private var subject: String?
    @State private var selectedID: String?
    @State private var solutions = false
    @State private var editSubject = ""
    @State private var attemptID: UUID?
    @State private var question = 0
    @State private var confirmSubmit = false

    private var subjects: [String] {
        Set(model.archivedContests.map(model.subject(for:))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var visibleContests: [ArchivedContest] {
        model.archivedContests.filter { subject == nil || model.subject(for: $0) == subject }
    }

    private var studentAttempts: [ContestAttempt] {
        model.studentID.map(model.contestAttempts(for:)) ?? []
    }

    var body: some View {
        if model.archivedContests.isEmpty {
            ContentUnavailableView("No bundled contests", systemImage: "books.vertical")
        } else {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Contest Library").font(.title2.bold())
                    Picker("Subject", selection: $subject) {
                        Text("All subjects").tag(nil as String?)
                        ForEach(subjects, id: \.self) { Text($0).tag(Optional($0)) }
                    }.accessibilityIdentifier("contest-subject-filter")
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(visibleContests) { contest in
                                Button { selectedID = contest.id } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("\(contest.title) \(contest.year)")
                                        Text("\(model.subject(for: contest)) · Grades \(contest.grades)")
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                                    .contentShape(Rectangle())
                                    .background {
                                        if selectedID == contest.id { RoundedRectangle(cornerRadius: 7).fill(.selection) }
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("contest-\(contest.id)")
                                .accessibilityAddTraits(selectedID == contest.id ? .isSelected : [])
                            }
                        }
                    }
                }.padding(16).frame(width: 295)
                Divider()
                if let contest = visibleContests.first(where: { $0.id == selectedID }) {
                    let matching = studentAttempts.filter { $0.contestID == contest.id && $0.documentDigest == contest.documentDigest }
                    let displayed = matching.first(where: { $0.id == attemptID })
                    let inProgress = displayed.map { $0.submittedAt == nil } ?? false
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("\(contest.title) \(contest.year)").font(.headline)
                            Spacer()
                            if contest.hasSolutions && !inProgress {
                                Picker("Document", selection: $solutions) {
                                    Text("Problems").tag(false)
                                    Text("Solutions").tag(true)
                                }.pickerStyle(.segmented).labelsHidden().frame(width: 200)
                            }
                        }
                        if let sheet = contest.sheet {
                            HStack {
                                Text(sheet.answerKey == nil ? "Available · Ungraded" : "Available · Automatically scored")
                                    .foregroundStyle(.secondary)
                                if displayed == nil || !inProgress {
                                    Button(matching.contains(where: { $0.submittedAt == nil }) ? "Resume Contest" : "Start Contest") {
                                        Task { await model.perform {
                                            attemptID = try await model.startContest(contest)
                                            solutions = false
                                            question = 0
                                        } }
                                    }.buttonStyle(.borderedProminent).disabled(model.busy || model.studentID == nil)
                                    .accessibilityIdentifier("start-bundled-contest")
                                }
                            }
                        } else {
                            Text("Practice booklet · Ungraded").foregroundStyle(.secondary)
                        }
                        if model.role == .parent {
                            HStack {
                                TextField("Subject", text: $editSubject)
                                Button("Save Subject") {
                                    Task { await model.perform {
                                        try await model.setSubject(editSubject, for: contest)
                                        subject = nil
                                        editSubject = model.subject(for: contest)
                                    } }
                                }.disabled(model.busy || editSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            }
                        }
                        if let attempt = displayed ?? matching.first, let submitted = attempt.submittedAt {
                            let label = attempt.correctCount.map { "\($0) of \(attempt.questionCount) correct" } ?? "Submitted · No answer key"
                            Text(label + " · " + submitted.formatted(date: .abbreviated, time: .omitted)).font(.headline)
                        }
                        if let displayed, inProgress {
                            answerSheet(displayed)
                        }
                        if let directory = model.contestDirectory {
                            let url = contest.document(in: directory, solutions: solutions && contest.hasSolutions && !inProgress)
                            let page = inProgress ? contest.sheet?.pages[question] : nil
                            ContestPDFView(url: url, page: page).id(url)
                        }
                    }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .confirmationDialog("Submit this contest?", isPresented: $confirmSubmit, titleVisibility: .visible) {
                            if let displayed {
                                Button("Submit Answers") {
                                    Task { await model.perform { try await model.submitContest(displayed.id, contest: contest) } }
                                }
                            }
                        } message: { Text("Your answers will be saved as final.") }
                } else {
                    ContentUnavailableView("Choose a contest", systemImage: "doc.text")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onChange(of: subject) { _, _ in
                if !visibleContests.contains(where: { $0.id == selectedID }) { selectedID = nil }
            }
            .onChange(of: selectedID) { _, id in
                solutions = false
                attemptID = nil
                question = 0
                editSubject = model.archivedContests.first(where: { $0.id == id }).map(model.subject(for:)) ?? ""
            }
        }
    }

    private func answerSheet(_ attempt: ContestAttempt) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Previous Question", systemImage: "chevron.left") { question -= 1 }.disabled(question == 0)
                    .labelStyle(.iconOnly)
                Picker("Question", selection: $question) {
                    ForEach(0..<attempt.questionCount, id: \.self) { index in
                        Text("\(index + 1) of \(attempt.questionCount)").tag(index)
                    }
                }.fixedSize()
                Button("Next Question", systemImage: "chevron.right") { question += 1 }.disabled(question + 1 == attempt.questionCount)
                    .labelStyle(.iconOnly)
                ForEach(attempt.choices, id: \.self) { answer in
                    Button(answer) { changeAnswer(answer, attempt: attempt) }
                        .buttonStyle(.borderedProminent)
                        .tint(attempt.answers[question] == answer ? .accentColor : .gray)
                        .accessibilityAddTraits(attempt.answers[question] == answer ? .isSelected : [])
                        .accessibilityIdentifier("contest-answer-\(answer)")
                }
                Button("Clear") { changeAnswer(nil, attempt: attempt) }.disabled(attempt.answers[question] == nil)
                Spacer()
                Text("\(attempt.answers.count) answered").foregroundStyle(.secondary)
                Button("Submit Contest") { confirmSubmit = true }.disabled(model.busy)
            }
        }
    }

    private func changeAnswer(_ answer: String?, attempt: ContestAttempt) {
        let index = question
        Task { await model.perform { try await model.selectContestAnswer(answer, question: index, attempt: attempt.id) } }
    }
}

private struct ContestPDFView: NSViewRepresentable {
    let url: URL
    let page: Int?

    final class Coordinator {
        var lastRequestedPage: Int?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.document = PDFDocument(url: url)
        view.autoScales = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        guard page != context.coordinator.lastRequestedPage else { return }
        context.coordinator.lastRequestedPage = page
        if let page, let destination = view.document?.page(at: page) { view.go(to: destination) }
    }
}
