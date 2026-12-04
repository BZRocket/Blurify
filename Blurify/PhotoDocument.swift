import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Holds the opened photo, the blur rectangles, and handles exporting.
@MainActor
@Observable
final class PhotoDocument {

    // MARK: - State the UI reads

    private(set) var url: URL?
    private(set) var preview: CGImage?
    /// Blur rectangles in FULL-resolution pixel coordinates, origin top-left.
    private(set) var rects: [CGRect] = []
    private(set) var statusMessage: String?
    var errorMessage: String?

    // MARK: - Loaded image data

    private var fullImage: CGImage?
    private var previewBase: CGImage?
    private var previewScale: CGFloat = 1
    private var metadata: [CFString: Any] = [:]
    private var sourceType: String?
    private var frameCount = 1

    private static let previewMaxPixels = 3000

    /// Formats this Mac's ImageIO can write (JPEG, PNG, HEIC, TIFF, GIF, BMP, ...).
    private static let writableTypes: Set<String> = {
        let ids = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []
        return Set(ids)
    }()

    // MARK: - Derived state

    var hasImage: Bool { fullImage != nil }

    var imagePixelSize: CGSize {
        CGSize(width: fullImage?.width ?? 0, height: fullImage?.height ?? 0)
    }

    /// Same format as the original when macOS can write it (and the file is a single image);
    /// otherwise PNG, which is lossless.
    private var exportType: String {
        if let type = sourceType, frameCount == 1, Self.writableTypes.contains(type) {
            return type
        }
        return UTType.png.identifier
    }

    var canOverwrite: Bool {
        hasImage && sourceType != nil && exportType == sourceType
    }

    private var formatNote: String? {
        guard hasImage, !canOverwrite else { return nil }
        if frameCount > 1 {
            return "This file has multiple frames and only the first is kept, so exports are saved as PNG and Overwrite is disabled."
        }
        let name = sourceType.flatMap { UTType($0)?.localizedDescription } ?? "This format"
        return "\(name): macOS can’t write this format, so exports are saved as PNG and Overwrite is disabled."
    }

    var statusLines: [String] {
        var lines: [String] = []
        if let note = formatNote { lines.append(note) }
        if let message = statusMessage { lines.append(message) }
        return lines
    }

    // MARK: - Settings

    private var blurPercent: Double {
        let value = UserDefaults.standard.double(forKey: "blurPercent")
        return value > 0 ? value : 1.5
    }

    /// Blur strength is relative to the image's longer side so it looks similar on any resolution.
    private func blurSigma(forLongSide side: Int) -> Double {
        max(6, Double(side) * blurPercent / 100)
    }

    // MARK: - Opening

    func openWithPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            open(url: url)
        }
    }

    /// Entry point for every user-initiated open (panel, drag-and-drop, Finder "Open With").
    /// Asks first if that would throw away rectangles that haven't been exported yet.
    func open(url: URL) {
        if !rects.isEmpty && !confirmDiscard() { return }
        load(url: url)
    }

    private func confirmDiscard() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Discard your blur rectangles?"
        alert.informativeText = "Opening another photo will discard the rectangles you’ve drawn on “\(url?.lastPathComponent ?? "this photo")”. They haven’t been saved."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Discard")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    private func load(url: URL) {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(source) > 0,
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = props[kCGImagePropertyPixelWidth] as? Int,
              let height = props[kCGImagePropertyPixelHeight] as? Int,
              let full = Self.makeImage(from: source, maxPixelSize: max(width, height))
        else {
            errorMessage = "That file couldn’t be opened as an image."
            return
        }

        let longSide = max(full.width, full.height)
        let smaller: CGImage
        if longSide > Self.previewMaxPixels {
            smaller = Self.makeImage(from: source, maxPixelSize: Self.previewMaxPixels) ?? full
        } else {
            smaller = full
        }

        self.url = url
        fullImage = full
        previewBase = smaller
        previewScale = CGFloat(smaller.width) / CGFloat(full.width)
        metadata = props
        if let type = CGImageSourceGetType(source) {
            sourceType = type as String
        } else {
            sourceType = nil
        }
        frameCount = CGImageSourceGetCount(source)
        rects = []
        statusMessage = "Click and drag over the photo to blur an area."
        refreshPreview()
    }

    /// Decodes the image with EXIF orientation already applied, so what you see is what you draw on.
    private static func makeImage(from source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    // MARK: - Editing

    func addRect(_ rect: CGRect) {
        guard let full = fullImage else { return }
        let bounds = CGRect(x: 0, y: 0, width: full.width, height: full.height)
        let clipped = rect.integral.intersection(bounds)
        guard !clipped.isNull, clipped.width >= 2, clipped.height >= 2 else { return }
        rects.append(clipped)
        statusMessage = nil
        refreshPreview()
    }

    func undoLast() {
        guard !rects.isEmpty else { return }
        rects.removeLast()
        refreshPreview()
    }

    func clearAll() {
        rects = []
        refreshPreview()
    }

    /// Re-renders the on-screen preview (a downscaled copy for speed). Call after any change to
    /// the rectangles or the blur-strength setting.
    func refreshPreview() {
        guard let base = previewBase, let full = fullImage else {
            preview = nil
            return
        }
        guard !rects.isEmpty else {
            preview = base
            return
        }
        let scale = previewScale
        let scaledRects = rects.map {
            CGRect(x: $0.minX * scale, y: $0.minY * scale,
                   width: $0.width * scale, height: $0.height * scale)
        }
        let sigma = blurSigma(forLongSide: max(full.width, full.height)) * Double(scale)
        preview = BlurRenderer.render(base: base, rects: scaledRects, sigma: sigma) ?? base
    }

    // MARK: - Exporting

    func overwriteOriginal() {
        guard let url, canOverwrite, !rects.isEmpty else { return }
        guard confirmOverwrite() else { return }
        guard let data = encodedData() else { return }
        do {
            // The data is fully encoded in memory first, so a failed encode never touches the original.
            // Written in place (not atomically) so it also works inside the App Sandbox.
            try data.write(to: url)
            load(url: url)   // reload so the blur is now part of the "original"
            statusMessage = "Original overwritten with the blurred version."
        } catch {
            errorMessage = "Couldn’t overwrite the file: \(error.localizedDescription)"
        }
    }

    func saveAsNew() {
        guard let url, !rects.isEmpty else { return }

        var ext = canOverwrite ? url.pathExtension : "png"
        if ext.isEmpty { ext = UTType(exportType)?.preferredFilenameExtension ?? "" }
        let baseName = url.deletingPathExtension().lastPathComponent

        let panel = NSSavePanel()
        panel.nameFieldStringValue = ext.isEmpty ? "\(baseName)-blurred" : "\(baseName)-blurred.\(ext)"
        panel.directoryURL = url.deletingLastPathComponent()
        panel.canCreateDirectories = true
        if let type = UTType(exportType) { panel.allowedContentTypes = [type] }
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        guard let data = encodedData() else { return }
        do {
            try data.write(to: destination, options: .atomic)
            statusMessage = "Saved “\(destination.lastPathComponent)”."
        } catch {
            errorMessage = "Couldn’t save the file: \(error.localizedDescription)"
        }
    }

    private func confirmOverwrite() -> Bool {
        let alert = NSAlert()
        alert.messageText = "Overwrite the original photo?"
        alert.informativeText = "“\(url?.lastPathComponent ?? "This file")” will be permanently replaced by the blurred version. This can’t be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Overwrite")
        alert.addButton(withTitle: "Cancel")
        alert.buttons.first?.hasDestructiveAction = true
        return alert.runModal() == .alertFirstButtonReturn
    }

    /// Renders at full resolution and encodes in the export format.
    private func encodedData() -> Data? {
        guard let full = fullImage else { return nil }

        let sigma = blurSigma(forLongSide: max(full.width, full.height))
        guard let blurred = BlurRenderer.render(base: full, rects: rects, sigma: sigma) else {
            errorMessage = "The blur couldn’t be applied to this image."
            return nil
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, exportType as CFString, 1, nil) else {
            errorMessage = "macOS couldn’t create a file in this format."
            return nil
        }
        CGImageDestinationAddImage(destination, blurred, exportProperties(for: blurred) as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            errorMessage = "The edited image couldn’t be encoded."
            return nil
        }
        return output as Data
    }

    /// Carries the original metadata over. Orientation is reset to "up" because the rotation is
    /// already baked into the pixels. Embedded thumbnails from the original are NOT copied, so no
    /// unblurred preview survives inside the exported file.
    private func exportProperties(for image: CGImage) -> [CFString: Any] {
        var props = metadata
        props.removeValue(forKey: kCGImagePropertyPixelWidth)
        props.removeValue(forKey: kCGImagePropertyPixelHeight)
        props[kCGImagePropertyOrientation] = 1

        if var tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            tiff[kCGImagePropertyTIFFOrientation] = 1
            props[kCGImagePropertyTIFFDictionary] = tiff
        }
        if var exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            exif[kCGImagePropertyExifPixelXDimension] = image.width
            exif[kCGImagePropertyExifPixelYDimension] = image.height
            props[kCGImagePropertyExifDictionary] = exif
        }
        if UserDefaults.standard.bool(forKey: "stripGPS") {
            props.removeValue(forKey: kCGImagePropertyGPSDictionary)
        }

        // Only used by lossy formats (JPEG, HEIC); ignored by the rest.
        props[kCGImageDestinationLossyCompressionQuality] = 0.95
        return props
    }
}
