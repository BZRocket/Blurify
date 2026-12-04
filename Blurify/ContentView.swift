import SwiftUI

struct ContentView: View {
    var doc: PhotoDocument
    @AppStorage("blurPercent") private var blurPercent = 1.5

    var body: some View {
        Group {
            if doc.hasImage {
                CanvasView(doc: doc)
            } else {
                EmptyStateView(doc: doc)
            }
        }
        .frame(minWidth: 640, minHeight: 440)
        .navigationTitle(doc.url?.lastPathComponent ?? "Blurify")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !doc.statusLines.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(doc.statusLines, id: \.self) { Text($0) }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.bar)
            }
        }
        .toolbar {
            ToolbarItemGroup {
                Button { doc.openWithPanel() } label: {
                    Label("Open", systemImage: "photo")
                }
                Button { doc.undoLast() } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward")
                }
                .disabled(doc.rects.isEmpty)
                Button { doc.clearAll() } label: {
                    Label("Clear All", systemImage: "trash")
                }
                .disabled(doc.rects.isEmpty)
            }
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Overwrite Original") { doc.overwriteOriginal() }
                    .disabled(!doc.canOverwrite || doc.rects.isEmpty)
                Button("Save as New Image…") { doc.saveAsNew() }
                    .disabled(doc.rects.isEmpty)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard let first = urls.first else { return false }
            doc.open(url: first)
            return true
        }
        .onChange(of: blurPercent) { _, _ in
            doc.refreshPreview()
        }
        .alert("Couldn’t finish that",
               isPresented: Binding(get: { doc.errorMessage != nil },
                                    set: { if !$0 { doc.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(doc.errorMessage ?? "")
        }
    }
}

struct EmptyStateView: View {
    var doc: PhotoDocument

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Drop a photo here")
                .font(.title2)
            Button("Choose Photo…") { doc.openWithPanel() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Shows the (blurred) preview and lets the user drag out rectangles.
struct CanvasView: View {
    var doc: PhotoDocument
    @State private var dragRect: CGRect?   // in view coordinates, while dragging

    var body: some View {
        GeometryReader { geo in
            let imageSize = doc.imagePixelSize
            let fit = Self.fittedRect(imageSize: imageSize, in: geo.size)

            ZStack(alignment: .topLeading) {
                Color(nsColor: .underPageBackgroundColor)

                if let preview = doc.preview {
                    Image(decorative: preview, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: fit.width, height: fit.height)
                        .offset(x: fit.minX, y: fit.minY)
                }

                // Thin outlines around rectangles that are already blurred.
                ForEach(Array(doc.rects.enumerated()), id: \.offset) { _, rect in
                    let r = Self.viewRect(for: rect, fit: fit, imageSize: imageSize)
                    Rectangle()
                        .stroke(Color.accentColor.opacity(0.7), lineWidth: 1)
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }

                // The rectangle currently being dragged.
                if let drag = dragRect {
                    Rectangle()
                        .fill(Color.accentColor.opacity(0.15))
                        .overlay(
                            Rectangle().stroke(Color.accentColor,
                                               style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                        )
                        .frame(width: drag.width, height: drag.height)
                        .offset(x: drag.minX, y: drag.minY)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .gesture(drawGesture(fit: fit, imageSize: imageSize))
        }
    }

    private func drawGesture(fit: CGRect, imageSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .onChanged { value in
                dragRect = Self.rect(from: value.startLocation, to: value.location, within: fit)
            }
            .onEnded { value in
                let r = Self.rect(from: value.startLocation, to: value.location, within: fit)
                dragRect = nil
                guard r.width >= 4, r.height >= 4, fit.width > 0, fit.height > 0 else { return }
                let sx = imageSize.width / fit.width
                let sy = imageSize.height / fit.height
                doc.addRect(CGRect(x: (r.minX - fit.minX) * sx,
                                   y: (r.minY - fit.minY) * sy,
                                   width: r.width * sx,
                                   height: r.height * sy))
            }
    }

    // MARK: - Geometry helpers

    /// Where the image sits inside the view (aspect-fit, centered).
    private static func fittedRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              container.width > 0, container.height > 0 else { return .zero }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let size = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        return CGRect(x: (container.width - size.width) / 2,
                      y: (container.height - size.height) / 2,
                      width: size.width,
                      height: size.height)
    }

    /// Image-pixel rectangle -> view rectangle.
    private static func viewRect(for imageRect: CGRect, fit: CGRect, imageSize: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return .zero }
        let sx = fit.width / imageSize.width
        let sy = fit.height / imageSize.height
        return CGRect(x: fit.minX + imageRect.minX * sx,
                      y: fit.minY + imageRect.minY * sy,
                      width: imageRect.width * sx,
                      height: imageRect.height * sy)
    }

    private static func rect(from a: CGPoint, to b: CGPoint, within bounds: CGRect) -> CGRect {
        let p1 = clamp(a, to: bounds)
        let p2 = clamp(b, to: bounds)
        return CGRect(x: min(p1.x, p2.x), y: min(p1.y, p2.y),
                      width: abs(p1.x - p2.x), height: abs(p1.y - p2.y))
    }

    private static func clamp(_ p: CGPoint, to r: CGRect) -> CGPoint {
        CGPoint(x: min(max(p.x, r.minX), r.maxX), y: min(max(p.y, r.minY), r.maxY))
    }
}
