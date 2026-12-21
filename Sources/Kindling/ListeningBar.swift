import SwiftUI
import KindlingCore

/// The small bar at the bottom of the screen while you dictate.
/// Bars follow your voice; dots pulse while the text is being written.
struct ListeningBar: View {
    @ObservedObject var model: PetModel

    var body: some View {
        VStack(spacing: 6) {
            if !model.liveText.isEmpty {
                Text(model.liveText)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(model.state == .transcribing ? 0.6 : 0.95))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.78)))
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                    .frame(maxWidth: 540)
                    .transition(.opacity)
            }
            bar
        }
        .animation(.easeOut(duration: 0.15), value: model.liveText)
        .frame(width: 560, height: 84, alignment: .bottom)
    }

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
