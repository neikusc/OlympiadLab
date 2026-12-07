import AppKit
import Foundation
import OlympiadCore
import SwiftUI

struct ProblemContentView: View {
    let problem: ProblemRevision
    let zoom: Double
    let asset: (AssetReference) -> Data?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if !problem.statement.isEmpty {
                Text(verbatim: problem.statement)
                    .font(StudentReadingStyle.font(StudentReadingStyle.problemSize * zoom, weight: .medium))
                    .lineSpacing(8)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ContentBlocksView(blocks: problem.blocks ?? [], zoom: zoom, asset: asset)
            ForEach(Array(problem.figures.enumerated()), id: \.offset) { _, reference in
                ReusableFigureView(reference: reference, asset: asset)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ContentBlocksView: View {
    let blocks: [ContentBlock]
    let zoom: Double
    let asset: (AssetReference) -> Data?

    var body: some View {
        if !blocks.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    switch block.kind {
                    case .text:
                        if let text = block.text {
                            Text(verbatim: text)
                                .font(StudentReadingStyle.font(StudentReadingStyle.problemSize * zoom))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    case .math:
                        if let markup = block.text, let alternative = block.accessibilityLabel {
                            MathContentView(markup: markup, accessibilityText: alternative, zoom: zoom)
                        }
                    case .figure:
                        if let reference = block.figure {
                            ReusableFigureView(reference: reference, asset: asset)
                        }
                    case .list:
                        if let entries = block.items {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(Array(entries.enumerated()), id: \.offset) { _, entry in
                                    Label {
                                        Text(verbatim: entry).fixedSize(horizontal: false, vertical: true)
                                    } icon: {
                                        Image(systemName: "circle.fill")
                                            .font(.system(size: 6 * zoom))
                                            .accessibilityHidden(true)
                                    }
                                }
                            }
                            .font(StudentReadingStyle.font(StudentReadingStyle.problemSize * zoom))
                        }
                    case .table:
                        if let rows = block.rows {
                            table(rows)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func table(_ rows: [[String]]) -> some View {
        ScrollView(.horizontal) {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, value in
                            Text(verbatim: value)
                                .font(StudentReadingStyle.font(StudentReadingStyle.answerSize * zoom,
                                                              weight: rowIndex == 0 ? .semibold : .regular))
                                .fixedSize()
                                .padding(.vertical, 6)
                                .accessibilityAddTraits(rowIndex == 0 ? .isHeader : [])
                        }
                    }
                    if rowIndex < rows.count - 1 {
                        Divider().gridCellUnsizedAxes(.horizontal)
                    }
                }
            }
            .padding(.horizontal, 3)
        }
    }
}

struct ReusableFigureView: View {
    let reference: AssetReference
    let asset: (AssetReference) -> Data?

    @State private var showEnlarged = false
    @State private var enlargement = 1.0

    var body: some View {
        if let data = asset(reference), let image = NSImage(data: data),
           image.size.width > 0, image.size.height > 0 {
            Button {
                enlargement = 1
                showEnlarged = true
            } label: {
                ReadableFigureImage(image: image, maxWidth: 480, maxHeight: 310)
                    .accessibilityHidden(true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: reference.alt))
            .accessibilityHint("Opens a larger, zoomable view of this figure.")
            .sheet(isPresented: $showEnlarged) {
                enlargedFigure(image)
            }
        } else {
            Label("Figure unavailable", systemImage: "exclamationmark.triangle")
                .accessibilityHint(Text(verbatim: reference.alt))
        }
    }

    private func enlargedFigure(_ image: NSImage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Slider(value: $enlargement, in: 1...3) {
                    Text("Figure zoom")
                }
                Text(enlargement, format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                Button("Done") { showEnlarged = false }
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView([.horizontal, .vertical]) {
                ReadableFigureImage(image: image, maxWidth: 500 * enlargement, maxHeight: 420 * enlargement)
                    .accessibilityLabel(Text(verbatim: reference.alt))
                    .padding(4)
            }
            Text(verbatim: reference.alt)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(minWidth: 640, idealWidth: 740, minHeight: 500, idealHeight: 620)
    }
}
