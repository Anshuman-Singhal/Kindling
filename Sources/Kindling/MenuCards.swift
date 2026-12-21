import AppKit
import SwiftUI
import KindlingCore

// MARK: - Stats in the menu

/// The card at the top of the menu: Ember's level and your numbers.
struct StatsMenuView: View {
    @ObservedObject var pet: PetModel
    @ObservedObject var history: HistoryStore

    var body: some View {
        let words = pet.settings.wordsDictated
        let level = PetGrowth.level(forWords: words)
        let toNext = PetGrowth.wordsToNextLevel(from: words)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Ember · Level \(level)").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(words.formatted()) words").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            ProgressView(value: ProgressMoments.levelProgress(words: words))
                .progressViewStyle(.linear)
                .controlSize(.small)
                .tint(Color(hex: EmberColors.ramp(pet.settings.palette).c))
            Text(toNext.map { "\($0.formatted()) words to level \(level + 1)" } ?? "Top level reached")
                .font(.system(size: 11)).foregroundStyle(.secondary)
            HStack(spacing: 0) {
                cell("\(history.log.streak())", "day streak")
                cell("\(history.log.wordsPerMinute)", "words / min")
                cell(ProgressMoments.duration(minutes: history.log.minutesSaved), "saved vs typing")
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(width: 280, alignment: .leading)
    }

    private func cell(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: 15, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(label).font(.system(size: 10.5)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Updates

/// Words and icon for each update step, shared by the menu row and the card.
struct UpdateText {
    let icon: String
    let title: String
    let detail: String?
    let progress: Double?       // nil: no bar; -1: moving bar with no amount
    let action: String?

    @MainActor init(_ updater: Updater) {
        let mb = { (b: Int64) in String(format: "%.1f", Double(b) / 1_048_576) }
        switch updater.phase {
        case .idle:
            icon = "arrow.triangle.2.circlepath"; title = "Check for Updates"; detail = nil; progress = nil; action = "Check"
        case .checking:
            icon = "arrow.triangle.2.circlepath"; title = "Checking for updates…"; detail = nil; progress = -1; action = nil
        case .upToDate:
            icon = "checkmark.circle.fill"; title = "Kindling \(AppInfo.version) is up to date"; detail = nil; progress = nil; action = "Check"
        case .available(let v):
            icon = "arrow.down.circle.fill"; title = "Kindling \(v) is available"; detail = "You're on \(AppInfo.version)"; progress = nil; action = "Update"
        case .downloading(let f):
            icon = "arrow.down.circle"; title = "Downloading update… \(Int(f * 100))%"
            detail = updater.total > 0 ? "\(mb(updater.received)) of \(mb(updater.total)) MB" : "Starting…"
            progress = f; action = nil
        case .verifying:
            icon = "checkmark.shield"; title = "Checking the download…"; detail = nil; progress = -1; action = nil
        case .installing:
            icon = "shippingbox"; title = "Installing…"; detail = nil; progress = -1; action = nil
        case .restarting:
            icon = "checkmark.circle.fill"; title = "Done. Restarting Kindling…"; detail = nil; progress = 1; action = nil
        case .failed(let why):
            icon = "exclamationmark.triangle.fill"; title = "Update didn't finish"; detail = why; progress = nil; action = "Try Again"
        }
    }
}

/// The update row in the menu. Its button works without closing the menu, so
/// you can watch the download, the check and the restart happen.
struct UpdateMenuRow: View {
    @ObservedObject var updater: Updater

    var body: some View {
        let t = UpdateText(updater)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(systemName: t.icon)
                    .foregroundStyle(t.icon.hasSuffix("triangle.fill") ? Color.orange : Color.accentColor)
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.title).font(.system(size: 13))
                    if let d = t.detail { Text(d).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 6)
                if let a = t.action {
                    Button(a) { act() }.controlSize(.small)
                }
            }
            if let p = t.progress {
                if p < 0 { ProgressView().progressViewStyle(.linear).controlSize(.small) }
                else { ProgressView(value: p).progressViewStyle(.linear).controlSize(.small) }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .frame(width: 280, height: 54, alignment: .leading)
    }

    private func act() {
        if case .available = updater.phase { updater.install() } else { updater.check(quietly: false) }
    }
}

// MARK: - Floating cards

/// What a floating card shows: a line, an optional second line, and an optional bar.
@MainActor
final class CardModel: ObservableObject {
    @Published var icon = "flame"
    @Published var title = ""
    @Published var detail: String?
    @Published var progress: Double?   // nil: none; -1: moving
    @Published var tint: Color = .white
}

struct CardView: View {
    @ObservedObject var model: CardModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: model.icon).foregroundStyle(model.tint).font(.system(size: 13, weight: .semibold))
                Text(model.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.95))
                    .lineLimit(1)
            }
            if let p = model.progress {
                Group {
                    if p < 0 { ProgressView().progressViewStyle(.linear) }
                    else { ProgressView(value: p).progressViewStyle(.linear) }
                }
                .controlSize(.small)
                .tint(model.tint)
            }
            if let d = model.detail {
                Text(d).font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.65)).lineLimit(2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(width: 280, alignment: .leading)
        .glass(cornerRadius: 14)
        .frame(width: CardController.size.width, height: CardController.size.height, alignment: .center)
    }
}

/// A small glass card that floats on screen for a moment.
@MainActor
final class CardController {
    // Wider and taller than the card itself, so its soft shadow fades out
    // before the edge of the window instead of being cut off.
    static let size = CGSize(width: 330, height: 140)
    let model = CardModel()
    private let panel: FloatingPanel
    private var hideWork: DispatchWorkItem?

    init() {
        panel = FloatingPanel(size: Self.size, clickThrough: true)
        let view = NSHostingView(rootView: CardView(model: model))
        view.frame = NSRect(origin: .zero, size: Self.size)
        panel.contentView = view
    }

    /// Shows the card with its center-top at `anchor` (screen coordinates).
    func show(below anchor: NSPoint? = nil, above base: NSPoint? = nil, for seconds: Double? = nil) {
        let screen = NSScreen.main?.visibleFrame ?? .zero
        var origin = NSPoint(x: screen.midX - Self.size.width / 2, y: screen.minY + 60)
        if let a = anchor { origin = NSPoint(x: a.x - Self.size.width / 2, y: a.y - Self.size.height) }
        if let b = base { origin = NSPoint(x: b.x - Self.size.width / 2, y: b.y) }
        origin.x = min(max(origin.x, screen.minX + 6), screen.maxX - Self.size.width - 6)
        origin.y = min(max(origin.y, screen.minY), screen.maxY - Self.size.height)
        if !panel.isVisible { panel.setFrameOrigin(origin) }
        PanelMotion.show(panel, rise: 6)
        hideWork?.cancel()
        if let seconds {
            let work = DispatchWorkItem { [weak self] in self?.hide() }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
        }
    }

    func hide() {
        hideWork?.cancel()
        PanelMotion.hide(panel, dip: 6)
    }
}
