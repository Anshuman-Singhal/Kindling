import Foundation

/// Spots words you fixed by hand right after Kindling typed them, so it can
/// offer to add them to your personal words. For example, Kindling types
/// "Erjan", you change it to "Arjun", and it offers "Erjan -> Arjun".
public enum CorrectionFinder {
    public struct Correction: Equatable, Sendable {
        public let heard: String
        public let written: String
    }

    /// Words of a text with their surrounding punctuation trimmed.
    static func words(_ text: String) -> [String] {
        text.split(whereSeparator: { $0.isWhitespace })
            .map { $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols)) }
            .filter { !$0.isEmpty }
    }

    /// Compares the field right after pasting (`before`) with the field now (`after`)
    /// and returns one-word fixes made to words that Kindling typed (`pasted`).
    /// Leaves out rewrites (a different word, not a fix), and words already in the list.
    public static func find(pasted: String, before: String, after: String, known: WordList = WordList(text: "")) -> [Correction] {
        let pastedWords = Set(words(pasted).map { $0.lowercased() })
        let a = words(before), b = words(after)
        guard a != b, !pastedWords.isEmpty else { return [] }

        var found: [Correction] = []
        for (old, new) in substitutions(a, b) {
            if old.contains(" ") {
                // A few words fixed into one, like "N slash A" → "N/A" or "cal she" → "Kalshi".
                guard old.split(separator: " ").allSatisfy({ pastedWords.contains($0.lowercased()) }),
                      new.count >= 2, new.count <= 40, new.contains(where: \.isLetter),
                      new.allSatisfy({ $0.isLetter || $0.isNumber || "/.&'-".contains($0) }),
                      looksLikeAPhraseFix(old, new),
                      !known.entries.contains(where: { $0.heard.caseInsensitiveCompare(old) == .orderedSame }),
                      !found.contains(where: { $0.heard == old })
                else { continue }
                found.append(Correction(heard: old, written: new))
                continue
            }
            guard pastedWords.contains(old.lowercased()),
                  old != new,
                  new.count >= 2, new.count <= 40,
                  new.allSatisfy({ $0.isLetter || $0 == "'" || $0 == "-" }),
                  looksLikeAFix(old, new),
                  !known.entries.contains(where: { $0.heard.caseInsensitiveCompare(old) == .orderedSame }),
                  !found.contains(where: { $0.heard == old })
            else { continue }
            found.append(Correction(heard: old, written: new))
        }
        return found
    }

    /// A fix keeps most of the word (a respelling or new capitals); a rewrite doesn't.
    static func looksLikeAFix(_ old: String, _ new: String) -> Bool {
        let a = old.lowercased(), b = new.lowercased()
        if a == b { return true } // capitals only, e.g. kindling -> Kindling
        let distance = editDistance(Array(a), Array(b))
        return Double(distance) / Double(max(a.count, b.count)) <= 0.5
    }

    /// Several heard words fixed into one: the fix's letters appear in order in what
    /// was heard ("N slash A" → "N/A"), or it's spelled close to them joined up.
    static func looksLikeAPhraseFix(_ old: String, _ new: String) -> Bool {
        let heard = Array(old.lowercased().filter { $0.isLetter || $0.isNumber })
        let written = Array(new.lowercased().filter { $0.isLetter || $0.isNumber })
        guard !written.isEmpty else { return false }
        var i = 0
        for ch in heard where i < written.count && ch == written[i] { i += 1 }
        if i == written.count { return true }
        return Double(editDistance(heard, written)) / Double(max(heard.count, written.count)) <= 0.5
    }

    /// Pairs where one word was swapped for exactly one other word, or two to
    /// five words were fixed into one (returned joined with spaces).
    static func substitutions(_ a: [String], _ b: [String]) -> [(String, String)] {
        // Longest common subsequence, then walk the gaps between matches.
        let n = a.count, m = b.count
        var lcs = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }
        var pairs: [(String, String)] = []
        var i = 0, j = 0
        var gapA: [String] = [], gapB: [String] = []
        func flush() {
            if gapB.count == 1 && (1...5).contains(gapA.count) { pairs.append((gapA.joined(separator: " "), gapB[0])) }
            gapA = []; gapB = []
        }
        while i < n || j < m {
            if i < n, j < m, a[i] == b[j] {
                flush(); i += 1; j += 1
            } else if j < m, i == n || lcs[i][j + 1] >= lcs[i + 1][j] {
                gapB.append(b[j]); j += 1
            } else {
                gapA.append(a[i]); i += 1
            }
        }
        flush()
        return pairs
    }

    static func editDistance(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                cur[j] = min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = cur
        }
        return prev[b.count]
    }
}

extension WordList {
    /// The word list text with one more entry added at the end.
    public static func adding(_ correction: CorrectionFinder.Correction, to text: String) -> String {
        let line = correction.heard.caseInsensitiveCompare(correction.written) == .orderedSame
            ? correction.written
            : "\(correction.heard) -> \(correction.written)"
        let trimmed = text.hasSuffix("\n") || text.isEmpty ? text : text + "\n"
        return trimmed + line + "\n"
    }
}
