import SwiftUI
import KindlingCore

/// Edit your personal word list.
struct WordsView: View {
    @AppStorage("wordList") private var text = "# One per line. Examples:\n# Anshuman\n# cooper net -> Kubernetes\n"
    @AppStorage("writingStyle") private var style = ""
    @AppStorage(CleanupLevel.key) private var cleanupLevel = CleanupLevel.newInstallDefault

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
            Divider().padding(.vertical, 4)
            HStack {
                Text("Cleanup").font(.title3.weight(.semibold))
                Spacer()
                Picker("", selection: $cleanupLevel) {
                    Text("Light").tag("light")
                    Text("Thorough").tag("thorough")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 180)
            }
            Text(cleanupLevel == "thorough"
                 ? "Edits like a careful editor: fixes slips, false starts and quick corrections like “decided, or proposed actually”, and trims filler like “yeah” and “you know”. Your meaning and ideas stay."
                 : "Removes ums and repeats and fixes punctuation, but keeps your phrasing, “yeah” and “kind of” included.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Divider().padding(.vertical, 4)
            Text("Writing Style").font(.title3.weight(.semibold))
            Text("A short note Smart Cleanup always follows, like “casual, no exclamation marks” or “British spelling”.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            TextField("Optional", text: $style, axis: .vertical)
                .lineLimit(2...4)
                .textFieldStyle(.roundedBorder)
        }
        .padding(22)
        .frame(width: 440, height: 660)
    }
}
