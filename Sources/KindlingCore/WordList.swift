import Foundation

/// Your personal word list: names and terms spelled your way.
///
/// One entry per line:
///   Anshuman              → always written exactly like this (fixes capitals)
///   cooper net -> Kubernetes   → what the speech model hears → what you want
/// Arrows can be ->, → or =. Lines starting with # are notes.
public struct WordList: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public let heard: String
        public let written: String
    }

    public let entries: [Entry]

    public init(text: String) {
        var result: [Entry] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if let arrow = ["->", "→", "="].compactMap({ line.range(of: $0) }).first {
                let heard = line[..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)
                let written = line[arrow.upperBound...].trimmingCharacters(in: .whitespaces)
                if !heard.isEmpty && !written.isEmpty { result.append(Entry(heard: heard, written: written)) }
            } else {
                result.append(Entry(heard: line, written: line))
            }
        }
        // Longer phrases first, so "new york times" wins over "new york".
        entries = result.sorted { $0.heard.count > $1.heard.count }
    }

    public func apply(to text: String) -> String {
        var out = text
        for entry in entries {
            let pattern = "(?<![\\p{L}\\p{N}])" + NSRegularExpression.escapedPattern(for: entry.heard) + "(?![\\p{L}\\p{N}])"
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            out = regex.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out),
                                                 withTemplate: NSRegularExpression.escapedTemplate(for: entry.written))
        }
        return out
    }
}
