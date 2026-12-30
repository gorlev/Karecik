import CoreGraphics

/// Sizing rules for pinned pictures.
nonisolated enum PinGeometry {
    static let opacities = 0.2...1.0

    static func fade(_ opacity: Double, by delta: Double) -> Double {
        min(max(opacity + delta, opacities.lowerBound), opacities.upperBound)
    }

    /// The picture at its on-screen size, shrunk to fit most of the screen. With `rect` it
    /// appears where it was captured.
    static func initialFrame(image: CGSize, scale: CGFloat, at rect: CGRect?, screen: CGRect) -> CGRect {
        var size = CGSize(width: image.width / max(scale, 1), height: image.height / max(scale, 1))
        let fit = min(1, screen.width * 0.9 / size.width, screen.height * 0.9 / size.height)
        size = CGSize(width: (size.width * fit).rounded(), height: (size.height * fit).rounded())
        let center = rect.map { CGPoint(x: $0.midX, y: $0.midY) } ?? CGPoint(x: screen.midX, y: screen.midY)
        return CGRect(x: (center.x - size.width / 2).rounded(), y: (center.y - size.height / 2).rounded(),
                      width: size.width, height: size.height)
    }

    /// Scales `frame` so the point under the cursor stays put. `natural` is the 100% size.
    static func resized(_ frame: CGRect, by factor: CGFloat, around point: CGPoint, natural: CGSize) -> CGRect {
        guard frame.width > 0, frame.height > 0 else { return frame }
        // Never smaller than a grabbable 40 points, never past 4x.
        let smallest = min(40 / min(natural.width, natural.height), 1)
        let width = min(max(frame.width * factor, natural.width * smallest), natural.width * 4)
        let ratio = width / frame.width
        return CGRect(x: point.x - (point.x - frame.minX) * ratio, y: point.y - (point.y - frame.minY) * ratio,
                      width: width, height: frame.height * ratio)
    }
}
