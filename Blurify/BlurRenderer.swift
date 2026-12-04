import CoreImage
import CoreGraphics

/// Applies a Gaussian blur inside each rectangle and leaves the rest of the image untouched.
@MainActor
enum BlurRenderer {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// - Parameters:
    ///   - base: the image to blur
    ///   - rects: rectangles in pixel coordinates of `base`, origin at the TOP-left
    ///   - sigma: Gaussian blur radius in pixels
    static func render(base: CGImage, rects: [CGRect], sigma: Double) -> CGImage? {
        guard !rects.isEmpty else { return base }

        let height = CGFloat(base.height)
        let input = CIImage(cgImage: base)

        // Blur once, then paste the blurred pixels back into each rectangle.
        // Core Image evaluates lazily, so only the cropped regions are actually computed.
        let blurred = input.clampedToExtent().applyingGaussianBlur(sigma: sigma)

        var output = input
        for rect in rects {
            // Core Image's origin is bottom-left, ours is top-left.
            let flipped = CGRect(x: rect.minX,
                                 y: height - rect.maxY,
                                 width: rect.width,
                                 height: rect.height)
            output = blurred.cropped(to: flipped).composited(over: output)
        }

        // Prefer the photo's own color space; fall back to sRGB for exotic ones (gray, indexed, ...).
        let spaces: [CGColorSpace?] = [base.colorSpace, CGColorSpace(name: CGColorSpace.sRGB)]
        for case let space? in spaces {
            if let result = context.createCGImage(output,
                                                  from: input.extent,
                                                  format: .RGBA8,
                                                  colorSpace: space) {
                return result
            }
        }
        return nil
    }
}
