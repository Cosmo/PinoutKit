import Foundation
import simd

/// Turns the sensor's readings into an orientation. Rotation gives quick movements, gravity keeps up and down correct.
/// Nothing corrects the direction of a flat turn, so it drifts slowly.
struct Attitude {
    /// From the sensor's axes to the table's: x right, y away from you, z up.
    private(set) var orientation = simd_quatd(ix: 0, iy: 0, iz: 0, r: 1)
    private var started = false
    /// What the gyroscope reports while it lies still.
    private var rest = SIMD3<Double>.zero, samples: [SIMD3<Double>] = []
    var isCalibrated: Bool { samples.count == 40 }

    mutating func update(acceleration: SIMD3<Double>, rotation: SIMD3<Double>, seconds: Double) {
        if !isCalibrated {
            // Start again if someone moves it meanwhile.
            if let first = samples.first, simd_distance(first, rotation) > 3 { samples = [] }
            samples.append(rotation)
            if isCalibrated { rest = samples.reduce(.zero, +) / Double(samples.count) }
        }
        let up = SIMD3(0.0, 0, 1), force = simd_length(acceleration)
        guard force > 0.01 else { return }
        if !started || !isCalibrated {
            orientation = Self.turn(from: acceleration / force, to: up)
            started = true
            return
        }
        let speed = (rotation - rest) * .pi / 180, angle = simd_length(speed) * seconds
        if angle > 1e-9 { orientation *= simd_quatd(angle: angle, axis: simd_normalize(speed)) }
        // While the hand speeds up or slows down, the acceleration is not only gravity.
        if abs(force - 1) < 0.15 {
            let correction = Self.turn(from: orientation.act(acceleration / force), to: up)
            orientation = simd_slerp(simd_quatd(ix: 0, iy: 0, iz: 0, r: 1), correction, min(1, seconds * 2)) * orientation
        }
        orientation = orientation.normalized
    }

    /// How far the right side and the far side are up, in degrees.
    var right: Double { asin(max(-1, min(1, orientation.act(SIMD3(1, 0, 0)).z))) * 180 / .pi }
    var front: Double { asin(max(-1, min(1, orientation.act(SIMD3(0, 1, 0)).z))) * 180 / .pi }

    /// Makes the current direction the new straight ahead.
    mutating func straighten() {
        let ahead = orientation.act(SIMD3(0, 1, 0))
        guard hypot(ahead.x, ahead.y) > 0.1 else { return }
        orientation = simd_quatd(angle: atan2(ahead.x, ahead.y), axis: SIMD3(0, 0, 1)) * orientation
    }

    private static func turn(from: SIMD3<Double>, to: SIMD3<Double>) -> simd_quatd {
        simd_dot(from, to) < -0.9999 ? simd_quatd(angle: .pi, axis: SIMD3(1, 0, 0)) : simd_quatd(from: from, to: to)
    }
}
