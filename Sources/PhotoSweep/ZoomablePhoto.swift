import AppKit
import SwiftUI
import SweepCore

/// A photo of the preview. All photos on screen share the zoom of the model.
struct ZoomablePhoto: View {
    let model: LibraryModel
    let photo: Photo

    /// The zoom when the current gesture began.
    @State private var start: Zoom?
    @State private var scrollMonitor: Any?

    var body: some View {
        GeometryReader { geometry in
            let frame = Zoom.Frame(view: geometry.size, photoWidth: photo.width, photoHeight: photo.height)
            PhotoImage(
                source: model.source, id: photo.id,
                // The full resolution is only needed, and loaded from iCloud, for a closer look.
                sizes: model.zoom.isZoomed ? [400, 2400, 12000] : [400, 2400], download: true)
                .scaleEffect(model.zoom.scale)
                .offset(model.zoom.offset(in: frame))
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .contentShape(Rectangle())
                .gesture(drag(frame))
                .simultaneousGesture(pinch(frame))
                .simultaneousGesture(doubleClick(frame))
                .onHover { inside in
                    stopScrolling()
                    if inside { watchScrolling(frame) }
                }
                .onDisappear(perform: stopScrolling)
        }
    }

    private func drag(_ frame: Zoom.Frame) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                var zoom = start ?? model.zoom
                if start == nil { start = zoom }
                zoom.move(by: value.translation, in: frame)
                model.zoom = zoom
            }
            .onEnded { _ in start = nil }
    }

    private func pinch(_ frame: Zoom.Frame) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                var zoom = start ?? model.zoom
                if start == nil { start = zoom }
                zoom.multiply(by: value.magnification, at: value.startLocation, in: frame)
                model.zoom = zoom
            }
            .onEnded { _ in start = nil }
    }

    private func doubleClick(_ frame: Zoom.Frame) -> some Gesture {
        SpatialTapGesture(count: 2).onEnded { value in
            withAnimation(.easeOut(duration: 0.2)) {
                if model.zoom.isZoomed {
                    model.zoom = Zoom()
                } else {
                    model.zoom.multiply(by: 3, at: value.location, in: frame)
                }
            }
        }
    }

    /// Two fingers or the wheel move a magnified photo, with Command they zoom.
    private func watchScrolling(_ frame: Zoom.Frame) {
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { event in
            guard event.window === NSApp.mainWindow, event.window?.attachedSheet == nil else { return event }
            let step = event.hasPreciseScrollingDeltas ? 1.0 : 10.0
            if event.modifierFlags.contains(.command) {
                model.zoom.multiply(by: exp(event.scrollingDeltaY * step * 0.01))
            } else if model.zoom.isZoomed {
                model.zoom.move(by: CGSize(width: event.scrollingDeltaX * step,
                                           height: event.scrollingDeltaY * step), in: frame)
            } else {
                return event
            }
            return nil
        }
    }

    private func stopScrolling() {
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor) }
        scrollMonitor = nil
    }
}

struct ZoomControls: View {
    let model: LibraryModel

    var body: some View {
        HStack(spacing: 10) {
            Button { model.zoom.multiply(by: 1 / 1.5) } label: { Image(systemName: "minus.magnifyingglass") }
                .disabled(!model.zoom.isZoomed)
                .help("Zoom out (\(model.keys.name(.zoomOut)))")
            if model.zoom.isZoomed {
                Button { model.zoom = Zoom() } label: {
                    Text("\(model.zoom.scale, format: .number.precision(.fractionLength(1)))×").monospacedDigit()
                }
                .help("Show the whole photo (\(model.keys.name(.wholePhoto)))")
            }
            Button { model.zoom.multiply(by: 1.5) } label: { Image(systemName: "plus.magnifyingglass") }
                .disabled(model.zoom.scale >= Zoom.maxScale)
                .help("Zoom in (\(model.keys.name(.zoomIn)))")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.regularMaterial, in: Capsule())
    }
}
