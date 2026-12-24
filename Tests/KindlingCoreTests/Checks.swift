import XCTest

/// Runs a table of cases and reports every miss at once with a count,
/// so a change shows how much of the table it fixes or breaks.
func checkAll(_ name: String, _ cases: [(said: String, expected: String)], _ transform: (String) -> String,
              file: StaticString = #filePath, line: UInt = #line) {
    let misses = cases.compactMap { c -> String? in
        let got = transform(c.said)
        return got == c.expected ? nil : "said:     \(c.said)\nexpected: \(c.expected)\ngot:      \(got)"
    }
    print("TALLY \(name): \(cases.count - misses.count) of \(cases.count)")
    if !misses.isEmpty {
        XCTFail("\(name): \(misses.count) of \(cases.count) wrong\n" + misses.joined(separator: "\n\n"), file: file, line: line)
    }
}
