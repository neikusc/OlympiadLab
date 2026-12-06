import Foundation

public struct RationalAnswer: Equatable, Sendable {
    public let numerator: Int128
    public let denominator: Int128

    public init(_ text: String) throws {
        let token = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let components = token.split(separator: "/", omittingEmptySubsequences: false)
        if components.count == 2 {
            let top = try Self.integer(components[0])
            let bottom = try Self.integer(components[1])
            guard bottom != 0 else { throw LearningError.invalidAnswer }
            self.init(top, bottom)
            return
        }
        guard components.count == 1 else { throw LearningError.invalidAnswer }
        let (sign, unsigned) = Self.splitSign(components[0])
        let decimal = unsigned.split(separator: ".", omittingEmptySubsequences: false)
        guard decimal.count <= 2 else { throw LearningError.invalidAnswer }
        let digits = decimal.joined()
        guard Self.isValidDigits(digits), let value = Int128(digits) else {
            throw LearningError.invalidAnswer
        }
        let scale = decimal.count == 2 ? decimal[1].count : 0
        self.init(sign * value, Self.powerOfTen(scale))
    }

    private init(_ numerator: Int128, _ denominator: Int128) {
        let divisor = Self.gcd(abs(numerator), abs(denominator))
        let sign: Int128 = denominator < 0 ? -1 : 1
        self.numerator = sign * numerator / divisor
        self.denominator = abs(denominator) / divisor
    }

    private static func splitSign(_ text: Substring) -> (Int128, Substring) {
        switch text.first {
        case "-": (-1, text.dropFirst())
        case "+": (1, text.dropFirst())
        default: (1, text)
        }
    }

    private static func isValidDigits(_ digits: String) -> Bool {
        !digits.isEmpty && digits.utf8.count <= 12 && digits.utf8.allSatisfy { (48...57).contains($0) }
    }

    private static func integer(_ text: Substring) throws -> Int128 {
        let (sign, digits) = splitSign(text.trimmingCharacters(in: .whitespaces)[...])
        let raw = String(digits)
        guard isValidDigits(raw), let value = Int128(raw) else { throw LearningError.invalidAnswer }
        return sign * value
    }

    private static func gcd(_ left: Int128, _ right: Int128) -> Int128 {
        var a = left
        var b = right
        while b != 0 { (a, b) = (b, a % b) }
        return a
    }

    private static func powerOfTen(_ exponent: Int) -> Int128 {
        (0..<exponent).reduce(1) { result, _ in result * 10 }
    }

    func rounded(at precision: Int) -> Int128 {
        let scaled = abs(numerator) * Self.powerOfTen(precision)
        let whole = scaled / denominator
        let adjusted = whole + (2 * (scaled % denominator) >= denominator ? 1 : 0)
        return numerator < 0 ? -adjusted : adjusted
    }

    func isWithin(_ tolerance: Self, of reference: Self) -> Bool {
        // Each original component is limited to 12 digits. Two cross factors
        // and one tolerance factor fit inside the signed 128-bit range.
        let distance = abs(numerator * reference.denominator - reference.numerator * denominator)
        return distance * tolerance.denominator <= tolerance.numerator * denominator * reference.denominator
    }
}

public enum AnswerKind: String, Codable, Hashable, Sendable {
    case numeric, singleChoice
}

public struct AnswerRule: Codable, Hashable, Sendable {
    public let kind: AnswerKind
    public let accepted: [String]
    public let correctChoiceID: String?
    public let precision: Int?
    public let tolerance: String?

    public init(kind: AnswerKind, accepted: [String] = [], correctChoiceID: String? = nil,
                precision: Int? = nil, tolerance: String? = nil) {
        self.kind = kind
        self.accepted = accepted
        self.correctChoiceID = correctChoiceID
        self.precision = precision
        self.tolerance = tolerance
    }

    public func validate(choiceIDs: [String]) throws {
        switch kind {
        case .numeric:
            guard choiceIDs.isEmpty, correctChoiceID == nil else { throw LearningError.invalidAnswer }
            _ = try numericKeys()
        case .singleChoice:
            guard accepted.isEmpty, precision == nil, tolerance == nil,
                  let correctChoiceID, choiceIDs.count >= 2,
                  Set(choiceIDs).count == choiceIDs.count,
                  !choiceIDs.contains(where: { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
                  choiceIDs.contains(correctChoiceID) else { throw LearningError.invalidAnswer }
        }
    }

    public func grade(_ input: String) throws -> Bool {
        switch kind {
        case .singleChoice:
            guard let correctChoiceID, !input.isEmpty else { throw LearningError.invalidAnswer }
            return input == correctChoiceID
        case .numeric:
            let value = try RationalAnswer(input)
            let (keys, margin) = try numericKeys()
            return keys.contains { key in
                if let precision { return value.rounded(at: precision) == key.rounded(at: precision) }
                if let margin { return value.isWithin(margin, of: key) }
                return value == key
            }
        }
    }

    private func numericKeys() throws -> ([RationalAnswer], RationalAnswer?) {
        guard !accepted.isEmpty, precision == nil || tolerance == nil else { throw LearningError.invalidAnswer }
        if let precision, !(0...12).contains(precision) { throw LearningError.invalidAnswer }
        let margin = try tolerance.map(RationalAnswer.init)
        if let margin, margin.numerator < 0 { throw LearningError.invalidAnswer }
        return (try accepted.map(RationalAnswer.init), margin)
    }
}

extension ProblemRevision {
    public func grade(_ input: String) throws -> Bool {
        if rule.kind == .singleChoice, !options.contains(where: { $0.id == input }) {
            throw LearningError.invalidAnswer
        }
        return try rule.grade(input)
    }
}
