import Foundation

extension ContentImporter {
    /// Validates inert MathML fragments before they are embedded in an app-authored view.
    public static func isSupportedMathML(_ fragment: String) -> Bool {
        guard fragment.utf8.count <= 24_000,
              !fragment.contains("<!"), !fragment.contains("<?") else { return false }
        let parser = XMLParser(data: Data(fragment.utf8))
        let grammar = MathMLGrammar()
        parser.delegate = grammar
        parser.shouldResolveExternalEntities = false
        return parser.parse() && grammar.finished
    }
}

private final class MathMLGrammar: NSObject, XMLParserDelegate {
    private struct Node {
        let name: String
        var children = 0
        var hasText = false
    }

    private var stack: [Node] = []
    private static let textElements: Set<String> = ["mi", "mn", "mo", "mtext"]
    private static let singleOrMore: Set<String> = ["math", "mrow", "msqrt"]
    private static let twoChildren: Set<String> = ["mfrac", "msub", "msup", "mroot"]
    private(set) var finished = false

    func parser(
        _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String]
    ) {
        let validAttributes = attributes.allSatisfy { key, value in
            name == "math" && (key == "xmlns" && value == "http://www.w3.org/1998/Math/MathML"
                || key == "display" && ["inline", "block"].contains(value))
        }
        let validName = Self.textElements.contains(name) || Self.singleOrMore.contains(name)
            || Self.twoChildren.contains(name) || name == "msubsup"
        guard validAttributes, validName, stack.count < 24, !finished else {
            parser.abortParsing()
            return
        }
        if let parent = stack.last {
            guard name != "math", !Self.textElements.contains(parent.name) else {
                parser.abortParsing()
                return
            }
            stack[stack.count - 1].children += 1
        } else if name != "math" {
            parser.abortParsing()
            return
        }
        stack.append(Node(name: name))
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        guard let node = stack.last, Self.textElements.contains(node.name) else {
            parser.abortParsing()
            return
        }
        stack[stack.count - 1].hasText = true
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard let node = stack.popLast(), node.name == name else {
            parser.abortParsing()
            return
        }
        let validChildren: Bool
        if Self.textElements.contains(name) {
            validChildren = node.children == 0 && node.hasText
        } else if Self.singleOrMore.contains(name) {
            validChildren = node.children > 0
        } else {
            validChildren = node.children == (name == "msubsup" ? 3 : 2)
        }
        guard validChildren else { parser.abortParsing(); return }
        if stack.isEmpty { finished = true }
    }
}
