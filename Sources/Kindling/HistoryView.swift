import SwiftUI
import KindlingCore

/// Saves your dictations and numbers in Application Support, on this Mac only.
@MainActor
final class HistoryStore: ObservableObject {
    @Published private(set) var log = DictationLog()
    @Published var keepHistory: Bool {
        didSet { UserDefaults.standard.set(keepHistory, forKey: "keepHistory"); if !keepHistory { clear() } }
    }

    private let file: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Kindling", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }()

    init() {
        keepHistory = UserDefaults.standard.object(forKey: "keepHistory") as? Bool ?? true
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode(DictationLog.self, from: data) {
            log = saved
        }
    }

    func add(_ text: String, seconds: Double, date: Date = Date()) {
        log.add(.init(date: date, text: text, seconds: seconds), keepText: keepHistory)
        save()
    }

    func clear() {
        log.clearHistory()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(log) {
            try? data.write(to: file, options: [.atomic, .completeFileProtection])
        }
    }
}

struct HistoryView: View {
    @ObservedObject var history: HistoryStore
    @State private var copied: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("History").font(.title3.weight(.semibold))
                Spacer()
                Toggle("Keep history", isOn: $history.keepHistory).toggleStyle(.switch).controlSize(.small)
            }
            Text("Your recent dictations, kept only on this Mac. Click one to copy it.")
                .font(.callout).foregroundStyle(.secondary)
            if history.log.entries.isEmpty {
                Spacer()
                Text(history.keepHistory ? "Nothing yet. Your dictations will show up here." : "History is off.")
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
            } else {
                List(history.log.entries, id: \.date) { entry in
                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(entry.text, forType: .string)
                        copied = entry.date
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.text).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
                            Text(copied == entry.date ? "Copied" : entry.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.inset)
                HStack {
                    Spacer()
                    Button("Clear History") { history.clear() }
                }
            }
        }
        .padding(20)
        .frame(width: 440, height: 480)
    }
}
