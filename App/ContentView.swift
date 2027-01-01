@preconcurrency import AVFoundation
import HandCore
import SwiftUI

struct ContentView: View {
    let model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            Stage(model: model)
                .aspectRatio(model.aspect, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Footer(model: model)
        }
        .background(.black)
        // An unfinished recording would be unreadable.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            model.stopRecording()
        }
        .preferredColorScheme(.dark)
    }
}

private struct Stage: View {
    let model: AppModel

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.height // points per stage unit
            ZStack {
                CameraPreview(session: model.camera.session, live: model.cameraMessage == nil)
                Color.black.opacity(0.35)
                if model.activity == .shapes {
                    ShapesView(world: model.world)
                }
                ActivityCanvas(model: model)
                // The mouse layer sits below the controls so clicks on them don't also draw.
                Color.clear
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { model.mouse(Point($0.location.x, $0.location.y) / scale, down: true) }
                        .onEnded { model.mouse(Point($0.location.x, $0.location.y) / scale, down: false) })
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let p): model.mouse(Point(p.x, p.y) / scale, down: false)
                        case .ended: model.mouse(nil, down: false)
                        }
                    }
                ForEach(model.zones) { zone in
                    ZoneButton(zone: zone, progress: progress(for: zone.id), scale: scale)
                }
                HandOverlay(model: model)
                    .allowsHitTesting(false)
            }
            .clipped()
        }
    }

    private func progress(for zone: String) -> Double {
        model.dwells.values.filter { $0.target == zone }.map(\.progress).max() ?? 0
    }
}

private struct ZoneButton: View {
    let zone: Zone
    let progress: Double
    let scale: Double

    var body: some View {
        let width = zone.rect.width * scale, height = zone.rect.height * scale
        Button(action: zone.action) {
            Text(zone.title)
                .font(.system(size: height * 0.36, weight: .semibold, design: .rounded))
                .foregroundStyle(zone.tint)
                .frame(width: width, height: height)
                .background(alignment: .leading) {
                    Rectangle().fill(.white.opacity(0.35)).frame(width: width * progress)
                }
                .background(zone.selected ? AnyShapeStyle(.blue.opacity(0.55)) : AnyShapeStyle(.black.opacity(0.5)))
                .clipShape(RoundedRectangle(cornerRadius: height * 0.25))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .position(x: zone.rect.midX * scale, y: zone.rect.midY * scale)
    }
}

private struct HandOverlay: View {
    let model: AppModel

    var body: some View {
        Canvas { context, size in
            let scale = size.height
            for tracked in model.hands where tracked.id != AppModel.mouseID {
                let hand = tracked.hand
                for finger in Finger.allCases {
                    var path = Path()
                    path.addLines(([.wrist] + finger.joints).compactMap { hand[$0] }.map { CGPoint(x: $0.x * scale, y: $0.y * scale) })
                    context.stroke(path, with: .color(.white.opacity(0.45)), lineWidth: 2)
                }
                for finger in Finger.allCases {
                    guard let tip = hand[finger.joints[3]] else { continue }
                    let r = finger == .index ? 8.0 : 5.0
                    context.fill(Path(ellipseIn: CGRect(x: tip.x * scale - r, y: tip.y * scale - r, width: r * 2, height: r * 2)),
                                 with: .color(tracked.gesture == .pinch || model.penPoints[tracked.id] != nil ? .yellow : .cyan))
                }
                if let wrist = hand[.wrist] {
                    context.draw(Text(tracked.gesture.rawValue).font(.caption).foregroundStyle(.white),
                                 at: CGPoint(x: wrist.x * scale, y: wrist.y * scale + 14))
                }
            }
        }
    }
}

private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession
    let live: Bool // changing this re-runs layout once the camera has connected

    final class PreviewView: NSView {
        let preview: AVCaptureVideoPreviewLayer

        init(session: AVCaptureSession) {
            preview = AVCaptureVideoPreviewLayer(session: session)
            preview.videoGravity = .resizeAspectFill
            super.init(frame: .zero)
            wantsLayer = true
            layer?.addSublayer(preview)
        }

        required init?(coder: NSCoder) { fatalError() }

        override func layout() {
            super.layout()
            preview.frame = bounds
            // The connection only exists once the session has its input.
            if let connection = preview.connection, connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = true
            }
        }
    }

    func makeNSView(context: Context) -> PreviewView { PreviewView(session: session) }
    func updateNSView(_ view: PreviewView, context: Context) { view.needsLayout = true }
}
