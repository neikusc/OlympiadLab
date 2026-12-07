import AppKit
import SwiftUI

enum StudentReadingStyle {
    static let accent = Color.indigo
    static let problemSize: Double = 30
    static let answerSize: Double = 24

    static func font(_ size: Double, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Fit the image in the available space and keep each source pixel at most one display pixel.
struct ReadableFigureImage: View {
    let image: NSImage
    let maxWidth: CGFloat
    let maxHeight: CGFloat
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        let pixels = image.representations.max {
            $0.pixelsWide * $0.pixelsHigh < $1.pixelsWide * $1.pixelsHigh
        }
        let scale = max(displayScale, 1)
        let width = CGFloat(pixels?.pixelsWide ?? 0)
        let height = CGFloat(pixels?.pixelsHigh ?? 0)
        let nativeWidth = width > 0 ? width / scale : image.size.width
        let nativeHeight = height > 0 ? height / scale : image.size.height

        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(maxWidth: min(maxWidth, nativeWidth), maxHeight: min(maxHeight, nativeHeight), alignment: .leading)
    }
}
