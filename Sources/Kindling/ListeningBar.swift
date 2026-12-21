import AppKit
import SwiftUI
import KindlingCore

/// The small pill at the bottom of the screen while you dictate, plus the live
/// text box above it in double-tap mode. Both use the frosted dark glass macOS
/// uses for its own overlays (like the volume and brightness indicators), with
/// a hairline edge and a soft shadow, so they sit naturally over any app.
struct ListeningBar: View {
    @ObservedObject var model: PetModel

    var body: some View {
        VStack(spacing: 8) {
            if !model.liveText.isEmpty {
                LiveTextBox(text: model.liveText, dimmed: model.state == .transcribing)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }
            pill
        }
        .animation(.easeOut(duration: 0.18), value: model.liveText.isEmpty)
        .padding(.bottom, 16) // room for the shadow to fade out
        .frame(width: ListeningBar.panelSize.width, height: ListeningBar.panelSize.height, alignment: .bottom)
    }

    /// Room for the live text box above the pill. The empty part is see-through.
    static let panelSize = CGSize(width: 480, height: 196)

    private var pill: some View {
        ZStack {
            if model.state == .transcribing {
                TimelineView(.animation(minimumInterval: 1.0 / 24)) { ctx in
                    let t = ctx.date.timeIntervalSinceReferenceDate
                    HStack(spacing: 5) {
                        ForEach(0..<3, id: \.self) { i in
                            Circle()
                                .fill(Color.white)
                                .frame(width: 4.5, height: 4.5)
                                .opacity(0.3 + 0.6 * (0.5 + 0.5 * sin(t * 5.5 - Double(i) * 0.9)))
                        }
                    }
                }
            } else {
                HStack(spacing: 3) {
                    ForEach(Array(model.levels.enumerated()), id: \.offset) { _, level in
                        Capsule()
                            .fill(Color.white.opacity(0.92))
                            .frame(width: 2.5, height: 3 + CGFloat(level) * 14)
                    }
                }
                .animation(.easeOut(duration: 0.09), value: model.levels)
            }
        }
        .frame(width: 88, height: 30)
        .glass(cornerRadius: nil)
    }
}

/// A small box that fills up with your words as you talk. It grows to about
/// five lines, then keeps the newest line in view and scrolls the older ones
/// up under a soft fade.
struct LiveTextBox: View {
    let text: String
    let dimmed: Bool

    private static let width: CGFloat = 380
    private static let maxHeight: CGFloat = 112
    private static let padding = EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14)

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
                    withAnimation(.easeOut(duration: 0.22)) { reader.scrollTo("end", anchor: .bottom) }
                }
                .mask(
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 22)
                        Color.black
                    }
                )
            }
            .frame(height: Self.maxHeight)
        }
        .frame(width: Self.width)
        .frame(maxHeight: Self.maxHeight)
        .glass(cornerRadius: 14)
    }

    private var words: some View {
        Text(text)
            .font(.system(size: 13.5, weight: .regular))
            .lineSpacing(3)
            .foregroundStyle(Color.white.opacity(dimmed ? 0.55 : 0.92))
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .animation(.easeOut(duration: 0.2), value: dimmed)
    }
}

// MARK: - Glass

/// Frosted dark glass with rounded corners (a capsule when `cornerRadius` is nil),
/// a hairline edge and a soft shadow.
private struct Glass: ViewModifier {
    let cornerRadius: CGFloat?

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geo in
                    let r = radius(for: geo.size)
                    let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
                    ZStack {
                        // Soft shadow under the glass.
                        shape.fill(Color.black.opacity(0.3)).blur(radius: 8).offset(y: 3)
                        HUDMaterial(radius: r)
                        // A faint lift at the top edge, like macOS overlays have.
                        shape.fill(LinearGradient(colors: [Color.white.opacity(0.06), .clear],
                                                  startPoint: .top, endPoint: .center))
                        shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                    }
                }
            )
            .environment(\.colorScheme, .dark)
    }

    private func radius(for size: CGSize) -> CGFloat {
        cornerRadius ?? min(size.width, size.height) / 2
    }
}

extension View {
    /// Rounded glass; pass nil for a capsule.
    func glass(cornerRadius: CGFloat?) -> some View { modifier(Glass(cornerRadius: cornerRadius)) }
}

/// The system's dark frosted HUD material, blurring whatever is behind the window,
/// cut to rounded corners with a mask (SwiftUI clipping doesn't reach into an NSView).
private struct HUDMaterial: NSViewRepresentable {
    let radius: CGFloat

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        view.maskImage = Self.mask(radius)
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {
        view.maskImage = Self.mask(radius)
    }

    private static func mask(_ radius: CGFloat) -> NSImage {
        let r = max(1, radius)
        let edge = r * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        image.resizingMode = .stretch
        return image
    }
}
