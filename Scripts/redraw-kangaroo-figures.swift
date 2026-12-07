import AppKit
import CoreText
import Foundation

private enum DrawingError: Error { case wrongDirectory, couldNotRender }

private let ink = CGColor(red: 0.10, green: 0.15, blue: 0.23, alpha: 1)

private func drawLine(_ context: CGContext, _ start: CGPoint, _ end: CGPoint) {
    context.move(to: start)
    context.addLine(to: end)
    context.strokePath()
}

private func drawLabel(_ text: String, at point: CGPoint, size: CGFloat, centered: Bool = false, on context: CGContext) {
    let font = NSFont.systemFont(ofSize: size, weight: .semibold)
    let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: NSColor(cgColor: ink) ?? .black])
    let line = CTLineCreateWithAttributedString(string)
    let offset = centered ? CTLineGetTypographicBounds(line, nil, nil, nil) / 2 : 0
    context.textPosition = CGPoint(x: point.x - offset, y: point.y)
    CTLineDraw(line, context)
}

private func tower(_ context: CGContext) {
    let front: CGFloat = 51
    let back: CGFloat = 22
    let right: CGFloat = 126
    let base: CGFloat = 18
    let depth: CGFloat = 19
    let block: CGFloat = 68
    let top = base + 6 * block

    context.setLineWidth(2.5)
    context.stroke(CGRect(x: front, y: base, width: right - front, height: top - base))
    for index in 0...6 {
        let y = base + CGFloat(index) * block
        drawLine(context, CGPoint(x: back, y: y + depth), CGPoint(x: front, y: y))
        if (1...5).contains(index) {
            drawLine(context, CGPoint(x: front, y: y), CGPoint(x: right, y: y))
        }
    }
    drawLine(context, CGPoint(x: back, y: base + depth), CGPoint(x: back, y: top + depth))
    let rearRight = CGPoint(x: right + back - front, y: top + depth)
    drawLine(context, CGPoint(x: back, y: top + depth), rearRight)
    drawLine(context, rearRight, CGPoint(x: right, y: top))

    for (index, value) in ["1", "4", "6", "?", "?", "14"].enumerated() {
        drawLabel(value, at: CGPoint(x: (front + right) / 2, y: base + CGFloat(index) * block + 22),
                  size: 32, centered: true, on: context)
    }
}

private func divisionGrid(_ context: CGContext) {
    let origin = CGPoint(x: 30, y: 36)
    let cell: CGFloat = 47
    context.setLineWidth(1.8)
    for column in 0..<4 {
        let rows = column < 2 ? 5 : 1
        for row in 0..<rows {
            let x = origin.x + CGFloat(column) * cell
            let y = origin.y + CGFloat(row) * cell
            context.stroke(CGRect(x: x, y: y, width: cell, height: cell))
        }
    }

    let right = origin.x + 2 * cell
    for (name, position) in [("A", 2.0), ("B", 2.5), ("C", 3.0), ("D", 3.5), ("E", 4.0)] {
        let point = CGPoint(x: right, y: origin.y + cell * position)
        context.fillEllipse(in: CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5))
        drawLabel(name, at: CGPoint(x: point.x + 8, y: point.y - 5), size: 15, on: context)
    }
    context.fillEllipse(in: CGRect(x: origin.x - 3, y: origin.y - 3, width: 6, height: 6))
    drawLabel("S", at: CGPoint(x: origin.x - 15, y: origin.y - 20), size: 17, on: context)
}

private func png(size: CGSize, draw: (CGContext) -> Void) throws -> Data {
    let scale = 4
    let width = Int(size.width) * scale
    let height = Int(size.height) * scale
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
        throw DrawingError.couldNotRender
    }
    context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(origin: .zero, size: size))
    context.setFillColor(ink)
    context.setStrokeColor(ink)
    context.setLineJoin(.round)
    context.setLineCap(.round)
    draw(context)
    guard let image = context.makeImage(),
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        throw DrawingError.couldNotRender
    }
    return data
}

guard CommandLine.arguments.count == 2 else { throw DrawingError.wrongDirectory }
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
guard folder.lastPathComponent == "figures",
      FileManager.default.fileExists(atPath: folder.appendingPathComponent("q12-01.png").path),
      FileManager.default.fileExists(atPath: folder.appendingPathComponent("q18-01.png").path) else {
    throw DrawingError.wrongDirectory
}
let figures = try [("q12-01.png", png(size: CGSize(width: 146, height: 458), draw: tower)),
                   ("q18-01.png", png(size: CGSize(width: 230, height: 284), draw: divisionGrid))]
for (name, data) in figures {
    try data.write(to: folder.appendingPathComponent(name), options: .atomic)
}
