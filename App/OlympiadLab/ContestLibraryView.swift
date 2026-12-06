import PDFKit
import SwiftUI

struct ArchivedContest: Decodable, Identifiable {
    let id: String
    let title: String
    let subject: String
    let year: Int
    let grades: String
    let hasSolutions: Bool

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

    private var subjects: [String] {
        Set(model.archivedContests.map(model.subject(for:))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    private var visibleContests: [ArchivedContest] {
        model.archivedContests.filter { subject == nil || model.subject(for: $0) == subject }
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
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("\(contest.title) \(contest.year)").font(.headline)
                            Spacer()
                            if contest.hasSolutions {
                                Picker("Document", selection: $solutions) {
                                    Text("Problems").tag(false)
                                    Text("Solutions").tag(true)
                                }.pickerStyle(.segmented).labelsHidden().frame(width: 200)
                            }
                        }
                        Text("Practice booklet · Ungraded").foregroundStyle(.secondary)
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
                        if let directory = model.contestDirectory {
                            let url = contest.document(in: directory, solutions: solutions && contest.hasSolutions)
                            ContestPDFView(url: url).id(url)
                        }
                    }.padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
                editSubject = model.archivedContests.first(where: { $0.id == id }).map(model.subject(for:)) ?? ""
            }
        }
    }
}

private struct ContestPDFView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePageContinuous
        view.document = PDFDocument(url: url)
        view.autoScales = true
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {}
}
