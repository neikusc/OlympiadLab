import Charts
import SwiftUI
import OlympiadCore

struct StudentDashboard: View {
    let model: AppModel
    let owner: UUID
    let open: (UUID, Bool) -> Void
    let start: () -> Void
    let openContests: () -> Void

    private var history: [OfficialAttempt] { model.attempts(owner) }
    private var unfinished: OfficialAttempt? { history.first(where: { $0.phase.isUnfinished }) }
    private var finalized: [OfficialAttempt] { history.filter { $0.result != nil } }
    private var profile: StudentProfile? { model.profiles.first { $0.id == owner } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 27) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Hello, \(profile?.name ?? "student")")
                        .font(StudentReadingStyle.font(40, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    if let grade = profile?.grade {
                        Text("Grade \(grade)").font(StudentReadingStyle.font(18, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    if !model.archivedContests.isEmpty {
                        Button("Choose a Bundled Contest", systemImage: "books.vertical", action: openContests)
                            .buttonStyle(.borderedProminent)
                    }
                    if let unfinished {
                        Button(unfinished.phase == .paused ? "Open Paused Test" : "Continue Test", systemImage: "play.fill") {
                            open(unfinished.id, false)
                        }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Start Official Test", systemImage: "play.fill", action: start).buttonStyle(.bordered)
                            .disabled(profile?.grade == nil || model.eligibleCount(for: owner) == 0 || model.busy)
                        if profile?.grade == nil {
                            Text("Ask a parent to choose your grade.").foregroundStyle(.secondary)
                        } else if model.eligibleCount(for: owner) == 0 {
                            Text("No approved test is available at this grade and question count. Ask a parent to check the question bank.").foregroundStyle(.secondary)
                        }
                    }
                }.controlSize(.large)
                    .padding(26).frame(maxWidth: .infinity, alignment: .leading)
                    .background(StudentReadingStyle.accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 22))
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Latest score").font(StudentReadingStyle.font(18, weight: .bold))
                        if let result = finalized.first?.result {
                            Text("\(result.correctCount) / \(result.questionCount)").font(StudentReadingStyle.font(30, weight: .bold))
                        } else { Text("No graded test yet").foregroundStyle(.secondary) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Completed tests").font(StudentReadingStyle.font(18, weight: .bold))
                        Text(finalized.count.formatted()).font(StudentReadingStyle.font(30, weight: .bold))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Badges").font(StudentReadingStyle.font(18, weight: .bold))
                        let badges = finalized.flatMap { $0.result?.badges ?? [] }
                        if badges.isEmpty { Text("No badges yet").foregroundStyle(.secondary) }
                        else {
                            ForEach(BadgeKind.allCases) { badge in
                                let count = badges.count { $0 == badge }
                                if count > 0 { Label("\(badge.rawValue.capitalized) · \(count)", systemImage: "seal.fill") }
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(18)
                    .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                Divider()
                Text("Recent tests").font(StudentReadingStyle.font(24, weight: .bold))
                let contestHistory = model.contestAttempts(for: owner).prefix(6)
                if history.isEmpty && contestHistory.isEmpty { Text("Your tests will appear here.").foregroundStyle(.secondary) }
                ForEach(contestHistory) { contest in
                    VStack(alignment: .leading) {
                        Text(contest.title).font(StudentReadingStyle.font(18, weight: .semibold))
                        Text(contest.correctCount.map { "\($0) of \(contest.questionCount) correct" }
                             ?? (contest.submittedAt == nil ? "In progress · \(contest.answeredCount) answered" : "Submitted · Ungraded"))
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(history.filter { !$0.phase.isUnfinished }.prefix(12)) { attempt in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(attempt.test.title).font(StudentReadingStyle.font(18, weight: .semibold))
                            if let result = attempt.result {
                                Text("\(result.correctCount) of \(result.questionCount) · \(result.gradedAt.formatted(date: .abbreviated, time: .omitted))")
                                    .foregroundStyle(.secondary)
                                if !result.badges.isEmpty {
                                    Text(result.badges.map { $0.rawValue.capitalized }.joined(separator: " · "))
                                        .foregroundStyle(.secondary)
                                }
                            } else { Text("Closed without grading").foregroundStyle(.secondary) }
                        }
                        Spacer()
                        if attempt.result != nil {
                            let unfinishedCount = attempt.questions.count { !$0.isCorrect }
                            Button(unfinishedCount > 0 ? "Review \(unfinishedCount) unfinished" : "Review") { open(attempt.id, true) }
                        }
                    }.padding(.vertical, 4)
                }
                Divider()
                MasteryPanel(model: model, owner: owner)
            }.font(StudentReadingStyle.font(16)).frame(maxWidth: 900, alignment: .leading)
                .padding(32).frame(maxWidth: .infinity)
        }
    }
}

struct ParentDashboard: View {
    let model: AppModel
    let profile: StudentProfile
    @State private var period: Calendar.Component = .weekOfYear
    @State private var day = Date.now
    @State private var grade: Int?
    @State private var difficulty: Int?
    @State private var topicID: String?
    @State private var selected: OfficialAttempt?

    private var interval: DateInterval? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = model.timeZone
        return calendar.dateInterval(of: period, for: day)
    }
    private var attempts: [OfficialAttempt] {
        model.attempts(profile.id).filter { attempt in
            guard grade == nil || grade == attempt.grade else { return false }
            guard attempt.problems.contains(where: { problem in
                (topicID.map(problem.topics.contains) ?? true) && (difficulty.map { $0 == problem.difficulty } ?? true)
            }) else { return false }
            guard let interval else { return true }
            let date = attempt.result?.gradedAt ?? attempt.startedAt
            return date >= interval.start && date < interval.end
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Picker("Period", selection: $period) {
                        Text("Daily").tag(Calendar.Component.day)
                        Text("Weekly").tag(Calendar.Component.weekOfYear)
                        Text("Monthly").tag(Calendar.Component.month)
                    }.frame(maxWidth: 180)
                    DatePicker("Date", selection: $day, displayedComponents: [.date])
                    Picker("Grade", selection: $grade) {
                        Text("All").tag(nil as Int?)
                        ForEach(3...8, id: \.self) { Text(String($0)).tag(Optional($0)) }
                    }.frame(maxWidth: 105)
                    Picker("Difficulty", selection: $difficulty) {
                        Text("All").tag(nil as Int?)
                        ForEach(1...5, id: \.self) { Text(String($0)).tag(Optional($0)) }
                    }.frame(maxWidth: 145)
                }
                Picker("Topic", selection: $topicID) {
                    Text("All topics").tag(nil as String?)
                    ForEach(model.topics) { Text($0.label).tag(Optional($0.id)) }
                }.frame(maxWidth: 330)
                if let summary = model.metrics(profile.id, period: interval, grade: grade, topic: topicID, difficulty: difficulty) {
                    Grid(alignment: .leading, horizontalSpacing: 30, verticalSpacing: 10) {
                        GridRow {
                            stat("Accuracy", percent(summary.accuracy))
                            stat("First-attempt accuracy", percent(summary.firstAttemptAccuracy))
                            stat("Completion", percent(summary.completionRate))
                        }
                        GridRow {
                            stat("Test score", percent(summary.testScore))
                            stat("Submissions / attempted problem", summary.averageSubmissions?.formatted(.number.precision(.fractionLength(1))) ?? "Not Available")
                            stat("Solving time", summary.assigned == 0 ? "Not Available" : "\(Int(summary.activeSeconds / 60)) min")
                        }
                        GridRow {
                            stat("Review hint levels used", summary.hintsUsed.formatted())
                            stat("Official starts", summary.started.formatted())
                            stat("Finalized starts", summary.finalized.formatted())
                        }
                    }
                }
                let graded = attempts.compactMap { attempt in attempt.result.map { (attempt.id, $0) } }.reversed()
                if !graded.isEmpty {
                    Chart(Array(graded), id: \.0) { point in
                        LineMark(x: .value("Graded", point.1.gradedAt), y: .value("Score", point.1.score))
                        PointMark(x: .value("Graded", point.1.gradedAt), y: .value("Score", point.1.score))
                            .accessibilityLabel(point.1.gradedAt.formatted())
                            .accessibilityValue(percent(point.1.score))
                    }.chartYScale(domain: 0...1).frame(height: 160)
                }
                Divider()
                Text("Test history").font(.headline)
                if attempts.isEmpty { Text("No tests match these filters.").foregroundStyle(.secondary) }
                ForEach(attempts) { attempt in
                    Button {
                        selected = attempt
                    } label: {
                        HStack {
                            Text(attempt.test.title)
                            Spacer()
                            Text(attempt.result.map { "\($0.correctCount)/\($0.questionCount)" } ?? attempt.phase.rawValue)
                            Text(attempt.startedAt.formatted(date: .abbreviated, time: .omitted))
                        }
                    }.buttonStyle(.borderless)
                }
                let reflect = model.reviewRecords(profile.id).filter { record in attempts.contains(where: { $0.id == record.attemptID }) }
                let categories = Dictionary(grouping: reflect.flatMap(\.mistakes), by: { $0 }).sorted { $0.key.rawValue < $1.key.rawValue }
                if !categories.isEmpty {
                    Text("Mistake patterns").font(.headline)
                    ForEach(categories, id: \.key) { category, records in Text("\(category.rawValue): \(records.count)") }
                }
                Divider()
                MasteryPanel(model: model, owner: profile.id)
            }.frame(maxWidth: 930, alignment: .leading).padding(24).frame(maxWidth: .infinity)
        }
        .sheet(item: $selected) { attempt in
            AttemptInspection(model: model, attempt: attempt)
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.bold())
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct AttemptInspection: View {
    let model: AppModel
    let attempt: OfficialAttempt
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(attempt.test.title).font(.title2.bold())
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            Picker("Question", selection: $index) {
                ForEach(attempt.questions.indices, id: \.self) { Text("Question \($0 + 1)").tag($0) }
            }.frame(maxWidth: 225)
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    if let result = attempt.result {
                        Text("Score: \(result.correctCount)/\(result.questionCount)")
                        if !result.badges.isEmpty { Text("Badges: " + result.badges.map { $0.rawValue.capitalized }.joined(separator: ", ")) }
                    }
                    let problem = attempt.problems[index]
                    ProblemContentView(problem: problem, zoom: 1, asset: model.asset)
                    ForEach(attempt.questions[index].submissions) { submission in
                        Text("\(submission.ordinal). \(submission.answer) — \(submission.correct ? "Correct" : "Incorrect")")
                    }
                    if let record = model.review(attempt.id, owner: attempt.profileID, index: index) {
                        if let rating = record.rating { Text("Personal difficulty: \(rating) of 5") }
                        if !record.mistakes.isEmpty { Text(record.mistakes.map(\.rawValue).joined(separator: ", ")) }
                        if !record.notes.isEmpty { Text(record.notes) }
                    }
                    if let solution = model.solution(attempt: attempt.id, index: index) {
                        DisclosureGroup("Worked solution") {
                            Text(solution)
                            ContentBlocksView(blocks: problem.solutionBlocks ?? [], zoom: 1, asset: model.asset)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom)
            }
        }.padding(24).frame(width: 750, height: 620)
    }
}

private struct MasteryPanel: View {
    let model: AppModel
    let owner: UUID
    @State private var topicID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Topic mastery").font(StudentReadingStyle.font(24, weight: .bold))
            Picker("Topic", selection: $topicID) {
                Text("Choose a topic").tag(nil as String?)
                ForEach(model.topics) { topic in Text(topic.label).tag(Optional(topic.id)) }
            }.frame(maxWidth: 305)
            if let topicID {
                let history = model.mastery(owner, topic: topicID)
                if let last = history.last {
                    Text(last.level.rawValue).font(.headline)
                    Text("\(last.problemCount) distinct problems across \(last.testCount) tests · Success \(percent(last.successRate))")
                        .foregroundStyle(.secondary)
                    Text("Past 90 days · \(last.firstSubmissionSolves) first-try solves · \(last.laterSolves) later solves")
                        .foregroundStyle(.secondary)
                    if last.share == nil {
                        Text("At least 10 problems across 3 official tests are needed.")
                    } else {
                        Text("Evidence score: \(percent(last.share))")
                    }
                }
                if history.contains(where: { $0.share != nil }) {
                    Chart(history, id: \.evaluatedAt) { assessment in
                        if let value = assessment.share {
                            LineMark(x: .value("Date", assessment.evaluatedAt), y: .value("Mastery", value))
                            PointMark(x: .value("Date", assessment.evaluatedAt), y: .value("Mastery", value))
                                .accessibilityLabel(assessment.evaluatedAt.formatted())
                                .accessibilityValue(percent(value))
                        }
                    }.chartYScale(domain: 0...1).frame(height: 140)
                }
            }
        }
    }
}

private func percent(_ value: Double?) -> String {
    value?.formatted(.percent.precision(.fractionLength(0...1))) ?? "Not Available"
}
