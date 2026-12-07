import SwiftUI
import OlympiadCore

struct ReviewView: View {
    let model: AppModel
    let attempt: OfficialAttempt
    let scale: Double
    @State private var index = 0
    @State private var answer = ""
    @State private var feedback = ""
    @State private var hint: String?
    @State private var rating = 0
    @State private var notes = ""
    @State private var mistakes: Set<MistakeCategory> = []

    private var problem: ProblemRevision { attempt.problems[index] }
    private var question: AttemptQuestion { attempt.questions[index] }
    private var record: ReviewRecord? { model.review(attempt.id, owner: attempt.profileID, index: index) }
    private var hasMistake: Bool { question.submissions.contains { !$0.correct } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                Text("Review · \(attempt.test.title)").font(StudentReadingStyle.font(30, weight: .bold))
                HStack {
                    Button("Previous", systemImage: "chevron.left") { index -= 1 }.disabled(index == 0)
                    Picker("Question", selection: $index) {
                        ForEach(attempt.questions.indices, id: \.self) { item in
                            Text("Question \(item + 1)").tag(item)
                        }
                    }.frame(width: 220)
                    Button("Next", systemImage: "chevron.right") { index += 1 }.disabled(index == attempt.questions.count - 1)
                }
                Text(question.isCorrect ? "Solved in the official test" : question.isAttempted ? "Not solved in the official test" : "Unattempted in the official test")
                    .foregroundStyle(.secondary)
                ProblemContentView(problem: problem, zoom: scale, asset: model.asset)
                AnswerInputView(problem: problem, value: $answer, disabled: model.busy, zoom: scale, asset: model.asset)
                HStack {
                    Button("Check Practice Answer") {
                        Task { await model.perform {
                            let result = try await model.practice(answer, attempt: attempt.id, index: index)
                            feedback = result.correct ? (result.assisted ? "Correct with hint assistance." : "Correct, solved independently.") : "Not quite. Try another approach."
                        } }
                    }.buttonStyle(.borderedProminent).disabled(answer.isEmpty || model.busy)
                    let next = (record?.hintLevels.max() ?? 0) + 1
                    let settings = model.settings(attempt.profileID) ?? attempt.settings
                    if settings.reviewHints && attempt.questions.allSatisfy(\.isAttempted),
                       next <= min(settings.hintLevels, problem.hints.count) {
                        Button("Show Hint \(next)") {
                            Task { await model.perform { hint = try await model.hint(attempt: attempt.id, index: index, level: next) } }
                        }
                    }
                }
                if !feedback.isEmpty { Text(feedback) }
                if let hint { Label(hint, systemImage: "lightbulb").padding(.vertical, 4) }
                Divider()
                Picker("Difficulty", selection: $rating) {
                    ForEach(Array(["Not rated", "Very easy", "Easy", "Medium", "Hard", "Very hard"].enumerated()), id: \.offset) { offset, name in
                        Text(name).tag(offset)
                    }
                }.frame(width: 285)
                if hasMistake {
                    DisclosureGroup("Reflect on mistakes") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(MistakeCategory.allCases) { category in
                                Toggle(category.rawValue, isOn: Binding(get: { mistakes.contains(category) }, set: { value in
                                    if value { mistakes.insert(category) } else { mistakes.remove(category) }
                                }))
                            }
                            TextField("Optional notes", text: $notes, axis: .vertical).lineLimit(2...5)
                        }.padding(.vertical, 8)
                    }
                }
                Button("Save Reflection") {
                    Task { await model.perform {
                        try await model.reflect(attempt: attempt.id, index: index,
                                                rating: rating == 0 ? nil : rating,
                                                mistakes: Array(mistakes), notes: notes)
                        feedback = "Reflection saved."
                    } }
                }.disabled(model.busy)
            }.padding(28).frame(maxWidth: 880, alignment: .leading).frame(maxWidth: .infinity)
        }
        .onAppear(perform: restore)
        .onChange(of: index) { _, _ in restore() }
    }

    private func restore() {
        answer = ""; feedback = ""; hint = nil
        rating = record?.rating ?? 0
        mistakes = Set(record?.mistakes ?? [])
        notes = record?.notes ?? ""
    }
}
