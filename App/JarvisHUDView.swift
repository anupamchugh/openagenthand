import OpenAgentHandCore
import SwiftUI

/// HUD overlay for Open Agent Hand (iOS and macOS): a steady ring for each state, opt-in
/// sparkles or confetti drawn with `Canvas`, and the offline robot replay caption.
/// Nothing pulses, blinks or fades in and out.
struct JarvisHUDView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let effect: JarvisEffectEvent?
    let replayFrame: RobotReplayPoseFrame?

    private var accentColor: Color {
        switch effect?.color ?? .cyan {
        case .cyan: .cyan
        case .gold: .yellow
        case .emerald: .green
        case .amber: .orange
        }
    }

    var body: some View {
        ZStack {
            if let effect {
                Canvas { context, size in
                    drawSteadyRing(in: &context, center: anchorPoint(for: effect.anchor, in: size))
                }
                .allowsHitTesting(false)

                if effect.particleCount > 0, !reduceMotion {
                    TimelineView(.animation) { timeline in
                        let t = timeline.date.timeIntervalSinceReferenceDate
                        Canvas { context, size in
                            drawParticles(effect, in: &context, size: size, time: t)
                        }
                        .drawingGroup()
                    }
                    .allowsHitTesting(false)
                }
            }

            if let frame = replayFrame {
                VStack {
                    Spacer()
                    HStack(spacing: 10) {
                        Circle()
                            .fill(accentColor)
                            .frame(width: 8, height: 8)
                        Text(frame.caption)
                            .font(.caption.monospaced())
                            .foregroundStyle(.primary)
                        if let label = effect?.label {
                            Text("· \(label)")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                }
                .padding(.bottom, 18)
            }
        }
    }

    private func anchorPoint(for anchor: JarvisAnchor, in size: CGSize) -> CGPoint {
        switch anchor {
        case .finger(let slot):
            let frac = CGFloat(min(max(slot, 0), 4) + 1) / 6.0
            return CGPoint(x: size.width * frac, y: size.height * 0.42)
        case .chestCore:
            return CGPoint(x: size.width * 0.5, y: size.height * 0.55)
        case .visor:
            return CGPoint(x: size.width * 0.5, y: size.height * 0.22)
        case .fullStage:
            return CGPoint(x: size.width * 0.5, y: size.height * 0.50)
        }
    }

    private func drawSteadyRing(in context: inout GraphicsContext, center: CGPoint) {
        let radius = 34.0
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.stroke(Path(ellipseIn: rect), with: .color(accentColor.opacity(0.65)), lineWidth: 2)
    }

    /// Particles drift slowly outward at a constant, low opacity so nothing flickers.
    private func drawParticles(_ effect: JarvisEffectEvent, in context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let center = anchorPoint(for: effect.anchor, in: size)
        let isConfetti = effect.kind == .confettiWave
        let reach = min(size.width, size.height) * (isConfetti ? 0.45 : 0.24)
        let particleSize: CGFloat = isConfetti ? 5 : 3.5
        for i in 0..<effect.particleCount {
            let seed = Double(i) * 1.6180339
            let angle = seed.truncatingRemainder(dividingBy: 1.0) * .pi * 2
            let travel = 0.35 + 0.65 * (0.5 + 0.5 * sin(time * 0.6 + seed * 3))
            let px = center.x + cos(angle) * reach * travel
            let py = center.y + sin(angle) * reach * travel
            let rect = CGRect(x: px - particleSize / 2, y: py - particleSize / 2, width: particleSize, height: particleSize)
            context.fill(Path(ellipseIn: rect), with: .color(accentColor.opacity(0.5)))
        }
    }
}

#Preview("Steady ring + replay") {
    let hud = JarvisHUDController()
    ZStack {
        Color.black.ignoresSafeArea()
        JarvisHUDView(
            effect: hud.effect(for: .toolRunning, fingerSlot: 1),
            replayFrame: JarvisHUDController.jarvisDemoReplay()[1]
        )
    }
}

#Preview("Opt-in celebration") {
    ZStack {
        Color.black.ignoresSafeArea()
        JarvisHUDView(
            effect: JarvisHUDController(celebrations: true).effect(for: .finished, fingerSlot: 1),
            replayFrame: JarvisHUDController.jarvisDemoReplay()[3]
        )
    }
}
