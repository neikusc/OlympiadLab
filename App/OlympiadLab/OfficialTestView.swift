import AppKit
import SwiftUI
import OlympiadCore

struct OfficialTestView: View {
    let model: AppModel
    let attempt: OfficialAttempt
    let scale: Double
    let openReview: () -> Void
    @State private var draft = ""
    @State private var pendingSave: Task<Void, Never>?
    @State private var feedback = ""
    @State private var askFinish = false

    private var index: Int { attempt.cursor }
    private var problem: ProblemRevision { attempt.problems[index] }
    private var question: AttemptQuestion { attempt.questions[index] }
    private var canEditDraft: Bool {
        attempt.phase == .active && !attempt.submissionsBlocked && !question.isCorrect
            && attempt.allowance(at: index) > 0
    }

    private var canAnswer: Bool { canEditDraft && !model.busy }

    var body: some View {
        if attempt.phase == .finalized {
            resultView
        } else if attempt.phase == .closedUngraded {
            ContentUnavailableView("Test closed without grading", systemImage: "pause.circle",
                                   description: Text("Your saved answers were kept. An eligible new test is available from the dashboard."))
        } else {
            HStack(alignment: .top, spacing: 0) {
                navigation
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("Question \(index + 1) of \(attempt.problems.count)")
                                .font(StudentReadingStyle.font(24, weight: .bold)).accessibilityAddTraits(.isHeader)
                            Spacer()
                            TimelineView(.periodic(from: .now, by: 1)) { context in
                                let seconds = max(0, Int(ceil(attempt.remaining(at: context.date))))
                                Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                                    .foregroundStyle(.secondary).monospacedDigit()
                                    .accessibilityLabel("Time remaining")
                                    .accessibilityValue("\(seconds / 60) minutes, \(seconds % 60) seconds")
                            }
                        }
                        if attempt.phase == .paused {
                            Label("Test paused", systemImage: "pause.circle").font(.headline)
                        } else if attempt.submissionsBlocked {
                            Text("This test cannot accept more answers after interruption. It will finish at its deadline.")
                                .foregroundStyle(.secondary)
                        }
                        ProblemContentView(problem: problem, zoom: scale, asset: model.asset)
                        if let precision = problem.rule.precision {
                            Text("Round to \(precision) decimal places.").foregroundStyle(.secondary)
                        } else if let tolerance = problem.rule.tolerance {
                            Text("An absolute difference of up to \(tolerance) is accepted.").foregroundStyle(.secondary)
                        }
                        AnswerInputView(problem: problem, value: $draft, disabled: !canAnswer, zoom: scale, asset: model.asset)
                        HStack {
                            Button("Submit Answer") { submit() }
                                .buttonStyle(.borderedProminent).keyboardShortcut(.return, modifiers: [.command])
                                .disabled(!canAnswer || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            Text("\(attempt.allowance(at: index)) submissions left").foregroundStyle(.secondary)
                        }
                        if !feedback.isEmpty { Text(feedback).font(.callout).accessibilityAddTraits(.updatesFrequently) }
                        else if let previous = question.submissions.last {
                            Text(previous.correct ? "Correct. Well done." : "That answer was not correct. Check your reasoning or move on.")
                                .foregroundStyle(.secondary)
                        }
                        HStack {
                            Button("Previous", systemImage: "chevron.left") { navigate(index - 1) }
                                .disabled(index == 0 || model.busy)
                            Button("Next", systemImage: "chevron.right") { navigate(index + 1) }
                                .disabled(index + 1 == attempt.problems.count || model.busy)
                            Spacer()
                            Button(attempt.phase == .paused ? "Resume" : "Pause") {
                                Task { await model.perform {
                                    if attempt.phase == .paused { try await model.resume(attempt.id) }
                                    else { try await model.pause(attempt.id, draft: draft, index: index) }
                                } }
                            }.disabled(model.busy || (attempt.phase == .active && (!attempt.settings.allowPause || attempt.submissionsBlocked)))
                            Button("Finish Test") { askFinish = true }.disabled(model.busy || attempt.submissionsBlocked)
                        }
                    }.frame(maxWidth: 880, alignment: .leading)
                        .padding(30).frame(maxWidth: .infinity)
                }
            }
            .onAppear { draft = attempt.questions[index].draft }
            .onChange(of: index) { _, _ in
                pendingSave?.cancel()
                pendingSave = nil
                draft = attempt.questions[index].draft
                feedback = ""
                announce("Question \(index + 1) of \(attempt.problems.count)")
            }
            .onChange(of: draft) { _, _ in scheduleSave() }
            .confirmationDialog("Finish this official test?", isPresented: $askFinish, titleVisibility: .visible) {
                Button("Finish and grade") {
                    Task { await model.perform {
                        try await model.finish(attempt.id, draft: draft, index: index)
                    } }
                }
            } message: { Text("Unsubmitted choices will remain unanswered.") }
        }
    }

    private var navigation: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                Text("Questions").font(.headline).accessibilityAddTraits(.isHeader)
                Text("\(attempt.answeredCount) answered")
                Text("\(attempt.problems.count - attempt.answeredCount) unanswered")
                Text("\(attempt.correctCount) correct")
                Text("\(attempt.answeredCount - attempt.correctCount) incorrect")
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(35), spacing: 3), count: 4), spacing: 7) {
                    ForEach(attempt.questions.indices, id: \.self) { item in
                        Button("\(item + 1)") { navigate(item) }
                            .buttonStyle(.bordered).tint(item == index ? .accentColor : .secondary)
                            .accessibilityLabel("Question \(item + 1), \(attempt.questions[item].isAttempted ? "answered" : "unanswered")")
                            .accessibilityAddTraits(item == index ? .isSelected : [])
                    }
                }
                Divider()
                Text("Badge progress").font(.headline)
                ForEach(BadgeKind.allCases) { badge in
                    let available = attempt.achievableBadges.contains(badge)
                    Label(badge.rawValue.capitalized + (available ? "" : " unavailable"),
                          systemImage: attempt.earnedBadges.contains(badge) ? "checkmark.seal.fill" : "seal")
                        .foregroundStyle(.secondary)
                }
            }.font(.callout).padding(18)
        }.frame(width: 205)
    }

    private var resultView: some View {
        VStack(spacing: 20) {
            Text("Test complete").font(.largeTitle.bold()).accessibilityAddTraits(.isHeader)
            if let result = attempt.result {
                Text("\(result.correctCount) of \(result.questionCount) correct").font(.title2)
                if !result.badges.isEmpty {
                    Text(result.badges.map { $0.rawValue.capitalized }.joined(separator: " · "))
                }
            }
            Button("Review Test", action: openReview).buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { announce("Test complete") }
    }

    private func navigate(_ to: Int) {
        guard to != index else { return }
        let current = index, value = draft
        Task { await model.perform { try await model.navigate(to, from: current, draft: value, attempt: attempt.id) } }
    }

    private func submit() {
        let current = index, value = draft
        Task { await model.perform {
            guard let submission = try await model.submit(value, attempt: attempt.id, index: current) else { return }
            feedback = submission.correct ? "Correct. Well done." : "Not quite. Check your reasoning or try the next question."
            announce(feedback)
        } }
    }

    private func scheduleSave() {
        guard pendingSave == nil, canEditDraft, draft != question.draft else { return }
        let questionIndex = index
        pendingSave = Task { @MainActor in
            try? await Task.sleep(for: .seconds(attempt.settings.draftAutosaveSeconds))
            guard !Task.isCancelled else { return }
            pendingSave = nil
            guard questionIndex == index, canEditDraft else { return }
            let value = draft
            do { try await model.saveDraft(value, attempt: attempt.id, index: questionIndex) }
            catch { model.error = error.localizedDescription }
        }
    }

    private func announce(_ text: String) {
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
}

struct AnswerInputView: View {
    let problem: ProblemRevision
    @Binding var value: String
    let disabled: Bool
    let zoom: Double
    let asset: (AssetReference) -> Data?

    var body: some View {
        if problem.rule.kind == .singleChoice {
            VStack(alignment: .leading, spacing: 9) {
                ForEach(problem.options) { choice in
                    HStack {
                        Button { value = choice.id } label: {
                            Label(choice.text.isEmpty ? "Option \(choice.id)" : choice.text,
                                  systemImage: value == choice.id ? "largecircle.fill.circle" : "circle")
                                .font(StudentReadingStyle.font(StudentReadingStyle.answerSize * zoom))
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(7)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityAddTraits(value == choice.id ? .isSelected : [])
                        .disabled(disabled)
                        if let figure = choice.figure {
                            ReusableFigureView(reference: figure, asset: asset)
                        }
                    }
                }
            }
        } else {
            TextField("Your answer", text: $value).textFieldStyle(.roundedBorder)
                .font(StudentReadingStyle.font(StudentReadingStyle.answerSize * zoom))
                .frame(maxWidth: 400).disabled(disabled)
        }
    }
}
