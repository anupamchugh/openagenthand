import CoreVideo
import Foundation
import ImageIO
import Vision

/// Reads one face's blink amounts and head yaw from a camera frame with Vision.
public enum FaceDetector {
    public static func reading(in frame: CVPixelBuffer, orientation: CGImagePropertyOrientation) throws -> FaceReading? {
        let rectangles = VNDetectFaceRectanglesRequest()
        let landmarks = VNDetectFaceLandmarksRequest()
        try VNImageRequestHandler(cvPixelBuffer: frame, orientation: orientation).perform([rectangles, landmarks])
        guard
            let yaw = rectangles.results?.first?.yaw?.doubleValue,
            let face = landmarks.results?.first?.landmarks,
            let left = face.leftEye?.normalizedPoints, let right = face.rightEye?.normalizedPoints
        else { return nil }
        return FaceReading(leftBlink: blink(left), rightBlink: blink(right), yawDegrees: yaw * 180 / .pi)
    }

    /// 0 for an open eye, 1 for a closed one, from how tall the eye outline is against its width.
    /// An open eye's outline is roughly a quarter as tall as it is wide; a closed one's a tenth.
    static func blink(_ eye: [CGPoint]) -> Double {
        guard let minX = eye.map(\.x).min(), let maxX = eye.map(\.x).max(),
              let minY = eye.map(\.y).min(), let maxY = eye.map(\.y).max(), maxX > minX
        else { return 0 }
        let openness = Double((maxY - minY) / (maxX - minX))
        return min(max((0.25 - openness) / (0.25 - 0.10), 0), 1)
    }
}
