import AppKit
import Foundation
import PDFKit

struct Source: Decodable {
    let pdf: String
    let destination: String
    let pages: [Int]
}

enum ExtractionError: Error { case invalidBooklet, invalidPage, invalidImage }

func render(_ page: PDFPage) throws -> Data {
    let bounds = page.bounds(for: .cropBox)
    let size = CGSize(width: bounds.width * 2, height: bounds.height * 2)
    let thumbnail = page.thumbnail(of: size, for: .cropBox)
    guard let tiff = thumbnail.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff), let source = bitmap.cgImage else { throw ExtractionError.invalidImage }
    let width = source.width, height = source.height
    guard let pixels = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                 bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                 bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
          let buffer = pixels.data?.assumingMemoryBound(to: UInt8.self) else { throw ExtractionError.invalidImage }
    let canvas = CGRect(x: 0, y: 0, width: width, height: height)
    pixels.setFillColor(gray: 1, alpha: 1)
    pixels.fill(canvas)
    pixels.draw(source, in: canvas)

    // Trim blank outer margins while retaining diagrams, option art, and printed labels.
    let rawText = (page.string ?? "") as NSString
    let footerPattern = try NSRegularExpression(pattern: "(?:^|\\n)([0-9]+)[ \\t\\r\\n]*$")
    let footer = footerPattern.firstMatch(in: rawText as String, range: NSRange(location: 0, length: rawText.length))
        .flatMap { page.selection(for: $0.range(at: 1))?.bounds(for: page) }
        .flatMap { rect -> CGRect? in
            guard rect.maxY < bounds.minY + 52 else { return nil }
            return CGRect(x: (rect.minX - bounds.minX) * 2, y: (bounds.maxY - rect.maxY) * 2,
                          width: rect.width * 2, height: rect.height * 2).insetBy(dx: -4, dy: -4)
        }
    var left = width
    var right = 0
    var top = height
    var bottom = 0
    for y in 0..<height {
        for x in 0..<width {
            let offset = (y * width + x) * 4
            if min(buffer[offset], buffer[offset + 1], buffer[offset + 2]) < 224 {
                if footer?.contains(CGPoint(x: x, y: y)) == true { continue }
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
            }
        }
    }
    guard left < right, top < bottom else { throw ExtractionError.invalidImage }
    let crop = CGRect(x: max(0, left - 16), y: max(0, top - 16),
                      width: right - left + 33, height: bottom - top + 33).intersection(canvas)
    guard let rendered = pixels.makeImage()?.cropping(to: crop),
          let data = NSBitmapImageRep(cgImage: rendered).representation(using: .png, properties: [:]) else {
        throw ExtractionError.invalidImage
    }
    return data
}

let plan = try JSONDecoder().decode([Source].self, from: FileHandle.standardInput.readDataToEndOfFile())
for source in plan {
    guard let pdf = PDFDocument(url: URL(fileURLWithPath: source.pdf)) else { throw ExtractionError.invalidBooklet }
    let directory = URL(fileURLWithPath: source.destination, isDirectory: true)
    for (index, position) in source.pages.enumerated() {
        guard let page = pdf.page(at: position), let text = page.string, !text.isEmpty else { throw ExtractionError.invalidPage }
        let name = "question-\(index + 1)"
        try render(page).write(to: directory.appending(path: "\(name).png"))
        try text.write(to: directory.appending(path: "\(name).txt"), atomically: true, encoding: .utf8)
    }
}
