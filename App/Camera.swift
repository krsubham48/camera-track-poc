@preconcurrency import AVFoundation
import HandCore
import Vision

/// One camera frame's worth of hands, already mirrored into stage coordinates.
struct Detection: Sendable {
    var joints: [[HandJoint: Point]]
    var aspect: Double
}

private struct Frame: @unchecked Sendable {
    let buffer: CVPixelBuffer
}

/// Forwards frames into a stream that keeps only the newest, so a slow frame never builds up lag.
private final class FrameForwarder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
    let continuation: AsyncStream<Frame>.Continuation

    init(_ continuation: AsyncStream<Frame>.Continuation) { self.continuation = continuation }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            continuation.yield(Frame(buffer: buffer))
        }
    }
}

enum CameraError: LocalizedError {
    case denied, unavailable

    var errorDescription: String? {
        switch self {
        case .denied: "Camera access is off. Allow it in System Settings → Privacy & Security → Camera, then reopen the app."
        case .unavailable: "No usable camera was found."
        }
    }
}

@MainActor
final class Camera {
    let session = AVCaptureSession()
    private var forwarder: FrameForwarder?
    private let queue = DispatchQueue(label: "camera.frames", qos: .userInteractive)

    func start() async throws -> AsyncStream<Detection> {
        guard await AVCaptureDevice.requestAccess(for: .video) else { throw CameraError.denied }
        guard let device = AVCaptureDevice.default(for: .video) else { throw CameraError.unavailable }
        let input = try AVCaptureDeviceInput(device: device)

        let (frames, continuation) = AsyncStream.makeStream(of: Frame.self, bufferingPolicy: .bufferingNewest(1))
        let forwarder = FrameForwarder(continuation)
        self.forwarder = forwarder
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(forwarder, queue: queue)

        session.beginConfiguration()
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        guard session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            throw CameraError.unavailable
        }
        session.addInput(input)
        session.addOutput(output)
        session.commitConfiguration()

        let session = session
        queue.async { session.startRunning() }
        return Self.detections(from: frames)
    }

    nonisolated private static func detections(from frames: AsyncStream<Frame>) -> AsyncStream<Detection> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task.detached(priority: .userInitiated) {
                var request = DetectHumanHandPoseRequest()
                request.maximumHandCount = 2
                for await frame in frames {
                    let aspect = Double(CVPixelBufferGetWidth(frame.buffer)) / Double(CVPixelBufferGetHeight(frame.buffer))
                    let observations = (try? await request.perform(on: frame.buffer)) ?? []
                    let hands = observations.compactMap { joints(of: $0, aspect: aspect) }
                    continuation.yield(Detection(joints: hands, aspect: aspect))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    nonisolated private static func joints(of observation: HumanHandPoseObservation, aspect: Double) -> [HandJoint: Point]? {
        let names: [(HandJoint, HumanHandPoseObservation.JointName)] = [
            (.wrist, .wrist),
            (.thumbCMC, .thumbCMC), (.thumbMP, .thumbMP), (.thumbIP, .thumbIP), (.thumbTip, .thumbTip),
            (.indexMCP, .indexMCP), (.indexPIP, .indexPIP), (.indexDIP, .indexDIP), (.indexTip, .indexTip),
            (.middleMCP, .middleMCP), (.middlePIP, .middlePIP), (.middleDIP, .middleDIP), (.middleTip, .middleTip),
            (.ringMCP, .ringMCP), (.ringPIP, .ringPIP), (.ringDIP, .ringDIP), (.ringTip, .ringTip),
            (.littleMCP, .littleMCP), (.littlePIP, .littlePIP), (.littleDIP, .littleDIP), (.littleTip, .littleTip),
        ]
        var result: [HandJoint: Point] = [:]
        for (ours, theirs) in names {
            if let joint = observation.joint(for: theirs), joint.confidence > 0.3 {
                // Vision has its origin bottom-left; flip y, and flip x to act like a mirror.
                result[ours] = Point((1 - joint.location.x) * aspect, 1 - joint.location.y)
            }
        }
        return result[.wrist] != nil && result.count > 8 ? result : nil
    }
}
