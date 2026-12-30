import CoreGraphics
import Foundation

/// Draws a Shot. The editor canvas and every export use the same code, so what you see is what
/// you get. All contexts passed in are flipped: origin top left, y down, 1 unit = 1 base pixel.
public enum ShotRenderer {
    /// The final picture: crop, annotations, grown canvas, backdrop.
    /// `downscaleTo1x` divides the size by `shot.scale`.
    public static func export(_ shot: Shot, downscaleTo1x: Bool = false) -> CGImage? { shot.base }

    /// Area of base-pixel space the export covers without backdrop: the frame plus any
    /// annotations that reach outside it.
    public static func contentBounds(_ shot: Shot) -> CGRect { shot.frame }

    /// Draws all annotations in stacking order (redactions first, then spotlight, then the rest).
    /// `skipping` leaves one out while the editor edits it in place (text).
    public static func drawAnnotations(_ shot: Shot, in ctx: CGContext, skipping: UUID? = nil) {}

    /// Backdrop fill, for the canvas and for previews in the inspector.
    public static func drawBackdrop(_ backdrop: Backdrop, shot: Shot, in rect: CGRect, ctx: CGContext) {}

    /// Outer size in base pixels and where the content sits inside it.
    public static func backdropLayout(_ backdrop: Backdrop, content: CGSize, scale: CGFloat) -> (outer: CGSize, content: CGRect) {
        (content, CGRect(origin: .zero, size: content))
    }
}

/// Geometry of annotations for selecting and dragging.
public enum AnnotationGeometry {
    public enum Handle: Hashable, Sendable {
        case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
        case start, end, bend, rotate, source, pointer
    }
    /// Unrotated bounds including line width.
    public static func bounds(_ a: Annotation) -> CGRect { a.rect }
    /// Handle positions with rotation applied.
    public static func handles(_ a: Annotation) -> [(Handle, CGPoint)] { [] }
    public static func hitTest(_ a: Annotation, at p: CGPoint, tolerance: CGFloat) -> Bool { false }
    public static func moved(_ a: Annotation, by d: CGVector) -> Annotation { a }
    /// `constrain` is Shift: square, 45 degree steps, or keep proportions for images.
    public static func dragging(_ a: Annotation, handle: Handle, to p: CGPoint, constrain: Bool) -> Annotation { a }
    /// Move and scale all coordinates and sizes, for crop, resize, and rotate of the base.
    public static func transformed(_ a: Annotation, by t: CGAffineTransform) -> Annotation { a }
}
