import AppKit
import SwiftUI
import OlympiadCore

struct ArchivedContest: Decodable, Identifiable, Sendable {
    let id: String
    let title: String
    let subject: String
    let year: Int
    let grades: String
    let documentDigest: String?
    let choices: [String]?
    let questions: [ArchivedQuestion]?
    let answerKey: [String]?

    var sheet: (digest: String, choices: [String], questionCount: Int, answerKey: [String]?, numericRules: [Int: AnswerRule])? {
        guard let documentDigest, let choices, let questions,
              (1...200).contains(questions.count), Set(choices).count == choices.count else { return nil }
        var numericRules: [Int: AnswerRule] = [:]
        for (index, question) in questions.enumerated() {
            if let rule = question.numericRule {
                guard rule.kind == .numeric, question.choices.isEmpty, (try? rule.validate(choiceIDs: [])) != nil else { return nil }
                numericRules[index] = rule
            } else if !(2...12).contains(choices.count) || question.choices.map(\.id) != choices {
                return nil
            }
        }
        if let answerKey {
            guard answerKey.count == questions.count, answerKey.enumerated().allSatisfy({ index, answer in
                numericRules[index] != nil ? answer.isEmpty : choices.contains(answer)
            }) else { return nil }
        }
        return (documentDigest, choices, questions.count, answerKey, numericRules)
    }

    static func load(in directory: URL) -> [Self] {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("index.json")),
              let contests = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        return contests.filter { contest in
            !contest.id.isEmpty && contest.id.utf8.allSatisfy { byte in
                (97...122).contains(byte) || (48...57).contains(byte) || byte == 45
            } && contest.sheet != nil
        }
    }

    var displayTitle: String { "\(title) \(String(year))" }
}

struct ArchivedQuestion: Decodable, Sendable {
    struct Figure: Decodable, Sendable {
        let file: String
        let alt: String

        func image(in directory: URL) -> NSImage? {
            guard !file.isEmpty, !file.contains("/"), !file.contains("\\"), file.hasSuffix(".png") else { return nil }
            return NSImage(contentsOf: directory.appendingPathComponent(file))
        }
    }

    struct Choice: Decodable, Identifiable, Sendable {
        let id: String
        let text: String?
        let figure: Figure?
    }

    let statement: String?
    let artwork: Figure?
    let figures: [Figure]?
    let choices: [Choice]
    let numericRule: AnswerRule?
}

struct ContestLibraryView: View {
    let model: AppModel
    var zoom: Double = 1
    @State private var subject: String?
    @State private var selectedID: String?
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
                    Text("Contest Library").font(StudentReadingStyle.font(24, weight: .bold))
                    Picker("Subject", selection: $subject) {
                        Text("All subjects").tag(nil as String?)
                        ForEach(subjects, id: \.self) { Text($0).tag(Optional($0)) }
                    }.accessibilityIdentifier("contest-subject-filter")
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(visibleContests) { contest in
                                Button { selectedID = contest.id } label: {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(contest.displayTitle).font(StudentReadingStyle.font(14.5))
                                        Text("\(model.subject(for: contest)) · Grades \(contest.grades)")
                                            .font(StudentReadingStyle.font(12.5)).foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                                    .contentShape(Rectangle())
                                    .background {
                                        if selectedID == contest.id {
                                            RoundedRectangle(cornerRadius: 11).fill(StudentReadingStyle.accent.opacity(0.14))
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("contest-\(contest.id)")
                                .accessibilityAddTraits(selectedID == contest.id ? .isSelected : [])
                            }
                        }
                    }
                    .accessibilityIdentifier("contest-list")
                }.padding(16).frame(width: 270)
                Divider()
                if let contest = visibleContests.first(where: { $0.id == selectedID }) {
                    let matching = studentAttempts.filter { $0.contestID == contest.id && $0.documentDigest == contest.documentDigest }
                    let displayed = matching.first(where: { $0.id == attemptID })
                    let inProgress = displayed.map { $0.submittedAt == nil } ?? false
                    VStack(alignment: .leading, spacing: 8) {
                        Text(contest.displayTitle).font(StudentReadingStyle.font(20, weight: .bold))
                        if let sheet = contest.sheet {
                            HStack {
                                if !inProgress {
                                    Text("\(sheet.questionCount) questions · \(sheet.answerKey == nil && sheet.numericRules.count < sheet.questionCount ? "Ungraded" : "Automatically scored")")
                                        .foregroundStyle(.secondary)
                                    Button(matching.contains(where: { $0.submittedAt == nil }) ? "Resume Contest" : "Start Contest") {
                                        Task { await model.perform {
                                            attemptID = try await model.startContest(contest)
                                            question = 0
                                        } }
                                    }.buttonStyle(.borderedProminent).disabled(model.busy || model.studentID == nil)
                                    .accessibilityIdentifier("start-bundled-contest")
                                }
                            }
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
                            Text("\(attempt.questionCount - attempt.answeredCount) unanswered").foregroundStyle(.secondary)
                        }
                        if let displayed, inProgress, let directory = model.contestDirectory,
                           let problems = contest.questions, problems.indices.contains(question) {
                            answerSheet(displayed, showLetterChoices: problems[question].artwork != nil)
                            Divider()
                            questionView(problems[question], attempt: displayed,
                                         directory: directory.appendingPathComponent(contest.id, isDirectory: true))
                                .id(question)
                        }
                    }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .confirmationDialog("Submit this contest?", isPresented: $confirmSubmit, titleVisibility: .visible) {
                            if let displayed {
                                Button("Submit Answers") {
                                    Task { await model.perform { try await model.submitContest(displayed.id, contest: contest) } }
                                }
                            }
                        } message: {
                            if displayed != nil {
                                Text("Your answers will be final. Unanswered questions earn zero points.")
                            }
                        }
                } else {
                    ContentUnavailableView("Choose a contest", systemImage: "doc.text")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .onChange(of: subject) { _, _ in
                if !visibleContests.contains(where: { $0.id == selectedID }) { selectedID = nil }
            }
            .onChange(of: selectedID) { _, id in
                attemptID = nil
                question = 0
                editSubject = model.archivedContests.first(where: { $0.id == id }).map(model.subject(for:)) ?? ""
            }
        }
    }

    private func answerSheet(_ attempt: ContestAttempt, showLetterChoices: Bool) -> some View {
        let controlFont = StudentReadingStyle.font(18, weight: .medium)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button { question -= 1 } label: {
                    Label("Previous", systemImage: "chevron.left")
                        .font(controlFont)
                        .frame(minHeight: 30)
                }
                .disabled(question == 0)
                .accessibilityLabel("Previous Question")

                Text("Question").accessibilityHidden(true)
                Picker("Question", selection: $question) {
                    ForEach(0..<attempt.questionCount, id: \.self) { index in
                        Text("\(index + 1) of \(attempt.questionCount)").tag(index)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .scaleEffect(1.2)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .accessibilityIdentifier("contest-question-picker")

                Button { question += 1 } label: {
                    Label("Next", systemImage: "chevron.right")
                        .font(controlFont)
                        .frame(minHeight: 30)
                }
                .disabled(question + 1 == attempt.questionCount)
                .accessibilityLabel("Next Question")
                .accessibilityIdentifier("contest-next-question")

                Spacer(minLength: 8)
                Text("\(attempt.answeredCount) answered").foregroundStyle(.secondary)
                Button { confirmSubmit = true } label: {
                    Text("Submit Contest").font(controlFont).frame(minHeight: 30)
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.busy)
            }
            if attempt.numericRule(at: question) == nil {
                HStack(alignment: .top, spacing: 8) {
                    if showLetterChoices {
                        let columns = [GridItem(.adaptive(minimum: 44, maximum: 44), spacing: 8, alignment: .leading)]
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                            ForEach(attempt.choices, id: \.self) { letter in
                                let selected = attempt.answers[question] == letter
                                Button { changeAnswer(letter, attempt: attempt) } label: {
                                    Text(letter)
                                        .font(StudentReadingStyle.font(20, weight: .semibold))
                                        .frame(minWidth: 24, minHeight: 30)
                                }
                                .tint(selected ? .accentColor : .secondary)
                                .disabled(model.busy)
                                .accessibilityAddTraits(selected ? .isSelected : [])
                                .accessibilityIdentifier("contest-answer-\(letter)")
                            }
                        }
                        .frame(maxWidth: CGFloat(attempt.choices.count) * 52 - 8, alignment: .leading)
                    }
                    Button { changeAnswer(nil, attempt: attempt) } label: {
                        Text("Clear Choice").font(controlFont).frame(minHeight: 30)
                    }
                    .disabled(attempt.answers[question] == nil || model.busy)
                }
            }
        }
        .font(controlFont)
        .controlSize(.large)
        .buttonStyle(.bordered)
    }

    private func questionView(_ problem: ArchivedQuestion, attempt: ContestAttempt, directory: URL) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let statement = problem.statement {
                    Text(verbatim: statement)
                        .font(StudentReadingStyle.font(StudentReadingStyle.problemSize * zoom, weight: .medium))
                        .lineSpacing(8)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("contest-question-statement")
                }
                if let artwork = problem.artwork {
                    ContestQuestionFigure(figure: artwork, directory: directory, artwork: true)
                }
                ForEach(problem.figures ?? [], id: \.file) { figure in
                    ContestQuestionFigure(figure: figure, directory: directory, artwork: false)
                }
                if let rule = attempt.numericRule(at: question) {
                    ContestNumericAnswerInput(model: model, attempt: attempt, question: question, rule: rule, zoom: zoom)
                } else if problem.artwork == nil {
                    let buttons = ForEach(problem.choices) { option in
                        let selected = attempt.answers[question] == option.id
                        Button { changeAnswer(option.id, attempt: attempt) } label: {
                            HStack(alignment: .center, spacing: 14) {
                                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                                    .accessibilityHidden(true)
                                Text(option.id).bold()
                                if let title = option.text, title != option.id {
                                    Text(verbatim: title).fixedSize(horizontal: false, vertical: true)
                                }
                                if let figure = option.figure, let image = figure.image(in: directory) {
                                    ReadableFigureImage(image: image, maxWidth: 190, maxHeight: 135)
                                        .accessibilityLabel(Text(verbatim: figure.alt))
                                }
                            }
                            .font(StudentReadingStyle.font(StudentReadingStyle.answerSize * zoom)).padding(13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(selected ? Color.accentColor.opacity(0.17) : Color.secondary.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 12))
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(model.busy)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityIdentifier("contest-answer-\(option.id)")
                    }
                    if problem.choices.allSatisfy({ $0.figure == nil && $0.text?.contains(where: \.isNewline) != true }) {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) { buttons }
                                .fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: 10) { buttons }
                        }
                    } else if problem.choices.allSatisfy({ $0.figure != nil && $0.text == nil }) {
                        let columns = [GridItem(.adaptive(minimum: 160 * zoom), spacing: 10)]
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 10) { buttons }
                    } else {
                        VStack(alignment: .leading, spacing: 10) { buttons }
                    }
                }
            }.frame(maxWidth: 850, alignment: .leading).padding(20)
                .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func changeAnswer(_ answer: String?, attempt: ContestAttempt) {
        let index = question
        Task { await model.perform { try await model.selectContestAnswer(answer, question: index, attempt: attempt.id) } }
    }
}

private struct ContestNumericAnswerInput: View {
    let model: AppModel
    let attempt: ContestAttempt
    let question: Int
    let rule: AnswerRule
    let zoom: Double
    @State private var answer = ""
    @State private var formatMessage: String?

    private var previous: [ContestAttempt.NumericSubmission] { attempt.submissions(at: question) }
    private var remaining: Int { ContestAttempt.numericSubmissionLimit - previous.count }
    private var canSubmit: Bool { previous.last?.correct != true && remaining > 0 && !model.busy }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let precision = rule.precision {
                Text("Round to \(precision) decimal places.")
            } else if let tolerance = rule.tolerance {
                Text("An absolute difference of up to \(tolerance) is accepted.")
            }
            if previous.last?.correct != true {
                HStack {
                    TextField("Your answer", text: $answer).textFieldStyle(.roundedBorder)
                        .font(StudentReadingStyle.font(StudentReadingStyle.answerSize * zoom)).frame(maxWidth: 300)
                        .disabled(!canSubmit).onSubmit { submit() }
                        .accessibilityIdentifier("contest-written-answer")
                    Button("Submit Answer", action: submit).buttonStyle(.borderedProminent)
                        .disabled(!canSubmit || answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Text(remaining == 1 ? "1 submission left" : "\(remaining) submissions left").foregroundStyle(.secondary)
            }
            if let formatMessage {
                Text(formatMessage).accessibilityAddTraits(.updatesFrequently)
            } else if let last = previous.last {
                let feedback = last.correct ? "Correct. Well done!" : remaining > 0 ? "Incorrect. Try again." : "Incorrect. You’ve used all three submissions."
                Text(feedback).accessibilityAddTraits(.updatesFrequently)
            }
        }
    }

    private func submit() {
        guard canSubmit, !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let value = answer
        Task { await model.perform {
            do {
                try await model.submitContestNumericAnswer(value, question: question, attempt: attempt.id)
                formatMessage = nil
                answer = ""
            } catch LearningError.invalidAnswer {
                formatMessage = "Enter a number, decimal, or fraction such as 3/4. Your submission was not counted."
            }
        } }
    }
}

private struct ContestQuestionFigure: View {
    let figure: ArchivedQuestion.Figure
    let directory: URL
    let artwork: Bool
    @State private var enlarged = false

    var body: some View {
        if let image = figure.image(in: directory) {
            Button { enlarged = true } label: {
                ReadableFigureImage(image: image, maxWidth: artwork ? 760 : 480, maxHeight: artwork ? 900 : 310)
            }.buttonStyle(.plain)
                .accessibilityIdentifier("contest-figure-\(figure.file)")
                .accessibilityLabel(Text(verbatim: figure.alt))
                .accessibilityHint("Opens an enlarged view")
                .sheet(isPresented: $enlarged) {
                    VStack(alignment: .trailing) {
                        Button("Done") { enlarged = false }.keyboardShortcut(.cancelAction)
                        ScrollView([.vertical, .horizontal]) {
                            ReadableFigureImage(image: image, maxWidth: 1000, maxHeight: 1000)
                                .accessibilityLabel(Text(verbatim: figure.alt))
                        }
                    }.padding(16).frame(idealWidth: 850, idealHeight: 690)
                }
        } else {
            Label("Figure unavailable", systemImage: "exclamationmark.triangle")
        }
    }
}
