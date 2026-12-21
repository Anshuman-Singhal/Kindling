import SwiftUI
import KindlingCore

/// The small bar at the bottom of the screen while you dictate.
/// Bars follow your voice; dots pulse while the text is being written.
struct ListeningBar: View {
    @ObservedObject var model: PetModel

    var body: some View {
        VStack(spacing: 6) {
            if !model.liveText.isEmpty {
                LiveTextBox(text: model.liveText, dimmed: model.state == .transcribing)
                    .transition(.opacity)
            }
            bar
        }
        .animation(.easeOut(duration: 0.15), value: model.liveText.isEmpty)
        .frame(width: ListeningBar.panelSize.width, height: ListeningBar.panelSize.height, alignment: .bottom)
    }

    /// Room for the live text box above the bar. The empty part is see-through.
    static let panelSize = CGSize(width: 480, height: 170)

    private var bar: some View {
        let ramp = EmberColors.ramp(model.settings.palette)
        let inner = Color(hex: ramp.c), outer = Color(hex: ramp.b)
        return HStack(spacing: 3) {
            if model.state == .transcribing {
                TimelineView(.animation(minimumInterval: 1.0 / 20)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    HStack(spacing: 5) {
                        ForEach(0..<3, id: \.self) { i in
                            Circle().fill(inner)
                                .frame(width: 5, height: 5)
                                .opacity(0.35 + 0.65 * (0.5 + 0.5 * sin(t * 6 - Double(i) * 0.8)))
                        }
                    }
                }
            } else {
                ForEach(Array(model.levels.enumerated()), id: \.offset) { _, level in
                    Capsule().fill(LinearGradient(colors: [inner, outer], startPoint: .bottom, endPoint: .top))
                        .frame(width: 3, height: 4 + CGFloat(level) * 14)
                }
            }
        }
        .frame(width: 84, height: 26)
        .background(Capsule().fill(Color.black.opacity(0.78)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
        .animation(.easeOut(duration: 0.08), value: model.levels)
        .frame(width: 100, height: 40)
    }
}

/// A small box that fills up with your words as you talk. It grows to about
/// five lines, then keeps the newest line in view and scrolls the older ones
/// up under a soft fade.
struct LiveTextBox: View {
    let text: String
    let dimmed: Bool

    private static let width: CGFloat = 400
    private static let maxHeight: CGFloat = 104
    private static let padding = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)

    var body: some View {
        ViewThatFits(in: .vertical) {
            words
                .fixedSize(horizontal: false, vertical: true)
                .padding(Self.padding)
            ScrollViewReader { reader in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        words.fixedSize(horizontal: false, vertical: true)
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(Self.padding)
                }
                .onAppear { reader.scrollTo("end", anchor: .bottom) }
                .onChange(of: text) { _ in
                    withAnimation(.easeOut(duration: 0.2)) { reader.scrollTo("end", anchor: .bottom) }
                }
                .mask(
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 18)
                        Color.black
                    }
                )
            }
            .frame(height: Self.maxHeight)
        }
        .frame(width: Self.width)
        .frame(maxHeight: Self.maxHeight)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.8)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }

    private var words: some View {
        Text(text)
            .font(.system(size: 13, weight: .medium, design: .rounded))
            .lineSpacing(2)
            .foregroundStyle(.white.opacity(dimmed ? 0.6 : 0.95))
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
    }
}
