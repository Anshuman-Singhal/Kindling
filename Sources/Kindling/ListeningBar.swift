import AppKit
import SwiftUI
import KindlingCore

/// The small pill at the bottom of the screen while you dictate, plus the live
/// text box above it in double-tap mode. Both use the frosted dark glass macOS
/// uses for its own overlays (like the volume and brightness indicators), with
/// a hairline edge and a soft shadow, so they sit naturally over any app.
struct ListeningBar: View {
    @ObservedObject var model: PetModel

    /// Ember's current color (orange unless you changed it in Ember's Room).
    private var accent: Color { Color(hex: EmberColors.ramp(model.settings.palette).b) }

    var body: some View {
        VStack(spacing: 8) {
            if !model.liveText.isEmpty {
                LiveTextBox(text: model.liveText, dimmed: model.state == .transcribing, accent: accent)
                    .transition(.opacity.combined(with: .offset(y: 4)))
            }
            if model.sendCue != .none {
                SendBadge(sent: model.sendCue == .sent, accent: accent)
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
            pill
        }
        .animation(.easeOut(duration: 0.18), value: model.liveText.isEmpty)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: model.sendCue)
        .padding(.bottom, 16) // room for the shadow to fade out
        .frame(width: ListeningBar.panelSize.width, height: ListeningBar.panelSize.height, alignment: .bottom)
    }

    /// Room for the live text box above the pill. The empty part is see-through.
    static let panelSize = CGSize(width: 480, height: 196)

    private var pill: some View {
        HStack(spacing: 8) {
            // A small ember: glows while listening, breathes while writing.
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: model.state != .transcribing)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                let breath = model.state == .transcribing ? 0.55 + 0.45 * (0.5 + 0.5 * sin(t * 4)) : 1
                Circle()
                    .fill(RadialGradient(colors: [Color.white.opacity(0.95), accent], center: .center,
                                         startRadius: 0, endRadius: 3.5))
                    .frame(width: 6, height: 6)
                    .shadow(color: accent.opacity(0.9), radius: 4)
                    .opacity(breath)
            }
            .frame(width: 8)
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
            .frame(width: 60)
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .glass(cornerRadius: nil, accent: accent)
    }
}

/// A small box that fills up with your words as you talk. It grows to about
/// five lines, then keeps the newest line in view and scrolls the older ones
/// up under a soft fade.
struct LiveTextBox: View {
    let text: String
    let dimmed: Bool
    let accent: Color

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
        .glass(cornerRadius: 14, accent: accent)
    }

    /// Rounded, a touch larger and a little heavier than menu text, so spoken
    /// words read easily at a glance and feel as warm as Ember.
    private var words: some View {
        Text(text)
            .font(.system(size: 14, weight: .medium, design: .rounded))
            .lineSpacing(3)
            .kerning(0.1)
            .foregroundStyle(Color.white.opacity(dimmed ? 0.55 : 0.94))
            .frame(maxWidth: .infinity, alignment: .leading)
            .multilineTextAlignment(.leading)
            .animation(.easeOut(duration: 0.2), value: dimmed)
    }
}

/// Shown when you say "send it": a command, not part of your text.
/// "Send" while Kindling finishes, then "Sent" once Return is pressed.
struct SendBadge: View {
    let sent: Bool
    let accent: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: sent ? "checkmark" : "return")
                .font(.system(size: 11, weight: .bold))
                .contentTransition(.symbolEffect(.replace))
            Text(sent ? "Sent" : "Send")
                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 12)
        .frame(height: 26)
        .background(Capsule(style: .continuous).fill(accent.opacity(sent ? 0.55 : 0.35)))
        .glass(cornerRadius: nil, accent: accent)
        .animation(.easeOut(duration: 0.2), value: sent)
    }
}

// MARK: - Glass

/// Frosted dark glass with rounded corners (a capsule when `cornerRadius` is nil),
/// a hairline edge and a soft shadow.
private struct Glass: ViewModifier {
    let cornerRadius: CGFloat?
    /// Ember's color, for a warm glow underneath and an edge that catches the light.
    let accent: Color?

    func body(content: Content) -> some View {
        content
            .background(
                GeometryReader { geo in
                    let r = radius(for: geo.size)
                    let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
                    ZStack {
                        // Soft shadow under the glass, warmed by Ember's color.
                        shape.fill(Color.black.opacity(0.3)).blur(radius: 8).offset(y: 3)
                        if let accent {
                            shape.fill(accent.opacity(0.28)).blur(radius: 12).offset(y: 4)
                        }
                        HUDMaterial(radius: r)
                        // A faint lift at the top edge, like macOS overlays have.
                        shape.fill(LinearGradient(colors: [Color.white.opacity(0.06), .clear],
                                                  startPoint: .top, endPoint: .center))
                        if let accent {
                            // A thin warm edge, brightest along the bottom, like firelight.
                            shape.strokeBorder(
                                LinearGradient(colors: [Color.white.opacity(0.14), accent.opacity(0.75)],
                                               startPoint: .top, endPoint: .bottom),
                                lineWidth: 0.75)
                        } else {
                            shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5)
                        }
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
    func glass(cornerRadius: CGFloat?, accent: Color? = nil) -> some View {
        modifier(Glass(cornerRadius: cornerRadius, accent: accent))
    }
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
