import OpenAgentHandCore
import SwiftUI

/// JARVIS-style 60fps Metal-backed (`Canvas` + `.drawingGroup()`) sparkle, confetti,
/// arc-pulse, and offline 3D robot replay overlay for Open Agent Hand (iOS & macOS).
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
                TimelineView(.animation(paused: reduceMotion)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, size in
                        let center = anchorPoint(for: effect.anchor, in: size)
                        drawArcRing(in: &context, center: center, time: t, color: accentColor)

                        guard !reduceMotion, effect.particleCount > 0 else { return }
                        for i in 0..<effect.particleCount {
                            let seed = Double(i) * 1.6180339
                            let angle = (seed.truncatingRemainder(dividingBy: 1.0)) * .pi * 2
                            let phase = (t * 0.9 + seed).truncatingRemainder(dividingBy: 1.0)
                            let radius = phase * min(size.width, size.height) * (effect.kind == .confettiWave ? 0.45 : 0.24)
                            let px = center.x + cos(angle) * radius
                            let py = center.y + sin(angle) * radius + (effect.kind == .confettiWave ? phase * 40 : 0)
                            let particleSize: CGFloat = effect.kind == .confettiWave ? 5 : 3.5
                            let rect = CGRect(x: px - particleSize / 2, y: py - particleSize / 2, width: particleSize, height: particleSize)
                            let alpha = max(0, 1.0 - phase)
                            context.fill(Path(ellipseIn: rect), with: .color(accentColor.opacity(alpha)))
                        }
                    }
                    .drawingGroup()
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

    private func drawArcRing(in context: inout GraphicsContext, center: CGPoint, time: TimeInterval, color: Color) {
        let pulse = reduceMotion ? 1.0 : (0.92 + 0.08 * sin(time * 4.0))
        let radius = 34.0 * pulse
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.stroke(Path(ellipseIn: rect), with: .color(color.opacity(0.65)), lineWidth: 2)
    }
}

#Preview("JARVIS Tool Sparkles + Replay") {
    let hud = JarvisHUDController()
    ZStack {
        Color.black.ignoresSafeArea()
        JarvisHUDView(
            effect: hud.effect(for: .toolRunning, fingerSlot: 1),
            replayFrame: JarvisHUDController.jarvisDemoReplay()[1]
        )
    }
}
