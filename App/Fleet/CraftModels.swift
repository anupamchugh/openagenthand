import OpenAgentHandCore
import RealityKit
import SwiftUI

/// Original craft built from RealityKit primitives in code: no model files, no outside assets.
@MainActor
enum CraftModels {
    static func entity(for kind: CraftKind) -> Entity {
        let root = Entity()
        root.name = kind.rawValue
        let body = material(kind.color)
        let trim = material(.white.opacity(0.9))
        switch kind {
        case .saucer:
            root.addChild(part(.generateSphere(radius: 0.2), body, scale: [1, 0.22, 1]))
            root.addChild(part(.generateSphere(radius: 0.08), trim, at: [0, 0.04, 0]))
        case .frisbee:
            root.addChild(part(.generateCylinder(height: 0.03, radius: 0.18), body))
            root.addChild(part(.generateCylinder(height: 0.035, radius: 0.06), trim))
        case .spaceship:
            root.addChild(part(.generateBox(size: [0.11, 0.08, 0.36], cornerRadius: 0.03), body))
            root.addChild(part(.generateCone(height: 0.14, radius: 0.055), trim, at: [0, 0, -0.25],
                               turn: simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])))
            root.addChild(part(.generateBox(size: [0.42, 0.018, 0.12], cornerRadius: 0.008), body, at: [0, -0.01, 0.06]))
            root.addChild(part(.generateBox(size: [0.018, 0.1, 0.08], cornerRadius: 0.008), trim, at: [0, 0.06, 0.14]))
        case .quadcopter:
            root.addChild(part(.generateBox(size: [0.14, 0.05, 0.14], cornerRadius: 0.02), body))
            for angle in [Float.pi / 4, -.pi / 4] {
                root.addChild(part(.generateBox(size: [0.46, 0.02, 0.03]), trim, turn: simd_quatf(angle: angle, axis: [0, 1, 0])))
            }
            for x in [Float(-0.16), 0.16] {
                for z in [Float(-0.16), 0.16] {
                    root.addChild(part(.generateCylinder(height: 0.01, radius: 0.07), body, at: [x, 0.025, z]))
                }
            }
        case .lantern:
            root.addChild(part(.generateCylinder(height: 0.16, radius: 0.08), body))
            root.addChild(part(.generateCone(height: 0.09, radius: 0.1), trim, at: [0, 0.125, 0]))
            root.addChild(part(.generateCone(height: 0.06, radius: 0.06), trim, at: [0, -0.11, 0],
                               turn: simd_quatf(angle: .pi, axis: [1, 0, 0])))
        }
        return root
    }

    /// A launch pad, drawn flat on the ground under each craft's home.
    static func pad(for kind: CraftKind) -> Entity {
        part(.generateCylinder(height: 0.01, radius: 0.24), material(kind.color.opacity(0.35)))
    }

    /// A steady ring that marks the selected craft. It never pulses or blinks.
    static func selectionRing() -> Entity {
        let ring = Entity()
        ring.addChild(part(.generateCylinder(height: 0.012, radius: 0.32), material(.white)))
        ring.addChild(part(.generateCylinder(height: 0.016, radius: 0.27), material(Color(white: 0.16)), at: [0, 0.001, 0]))
        return ring
    }

    static func ground() -> Entity {
        part(.generateBox(size: [4.6, 0.02, 1.8], cornerRadius: 0.01), material(Color(white: 0.16)), at: [0, -0.015, -0.4])
    }

    private static func part(_ mesh: MeshResource, _ material: SimpleMaterial, at position: SIMD3<Float> = .zero,
                             scale: SIMD3<Float> = .one, turn: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])) -> ModelEntity {
        let entity = ModelEntity(mesh: mesh, materials: [material])
        entity.position = position
        entity.scale = scale
        entity.orientation = turn
        return entity
    }

    private static func material(_ color: Color) -> SimpleMaterial {
        #if os(macOS)
        SimpleMaterial(color: NSColor(color), roughness: 0.6, isMetallic: false)
        #else
        SimpleMaterial(color: UIColor(color), roughness: 0.6, isMetallic: false)
        #endif
    }
}

extension CraftKind {
    var color: Color {
        switch self {
        case .saucer: Color(red: 0.55, green: 0.78, blue: 0.86)
        case .frisbee: Color(red: 0.95, green: 0.62, blue: 0.35)
        case .spaceship: Color(red: 0.62, green: 0.64, blue: 0.92)
        case .quadcopter: Color(red: 0.52, green: 0.80, blue: 0.56)
        case .lantern: Color(red: 0.96, green: 0.80, blue: 0.42)
        }
    }
}
