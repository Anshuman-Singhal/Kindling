import SwiftUI
import KindlingCore

/// Edit your personal word list.
struct WordsView: View {
    @AppStorage("wordList") private var text = "# One per line. Examples:\n# Anshuman\n# cooper net -> Kubernetes\n"

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Personal Words").font(.title3.weight(.semibold))
            Text("Names and terms spelled your way. Write a word on its own line to always spell it like that, or write what Kindling hears, then -> and what you want instead.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextEditor(text: $text)
                .font(.system(.body, design: .monospaced))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.15)))
            Text("\(WordList(text: text).entries.count) words. Changes apply to your next dictation.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(22)
        .frame(width: 420, height: 400)
    }
}
