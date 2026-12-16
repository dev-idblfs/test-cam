import AVFoundation
import Foundation

/// Shared by the iPad plugin and the physical-microscope regression check.
enum MicroscopeCaptureSession {
    static func configure(
        _ session: AVCaptureSession,
        device: AVCaptureDevice,
        output: AVCaptureVideoDataOutput
    ) throws {
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        defer { session.commitConfiguration() }

        // A preset selected before attaching an input can be accepted by an
        // empty session even when the microscope cannot supply that resolution.
        // Restore adaptive quality before adding the device (also on retry).
        if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }
        guard session.canAddInput(input) else { throw SetupError.inputRejected }
        session.addInput(input)

        // Check against the attached camera, not an empty session. The inspected
        // ST301 supports VGA, not 720p. Lower presets allow other UVC modes.
        for preset in [AVCaptureSession.Preset.vga640x480, .medium, .low] {
            if session.canSetSessionPreset(preset) {
                session.sessionPreset = preset
                break
            }
        }

        guard session.canAddOutput(output) else { throw SetupError.outputRejected }
        session.addOutput(output)
        output.alwaysDiscardsLateVideoFrames = true
        if output.availableVideoPixelFormatTypes.contains(kCVPixelFormatType_32BGRA) {
            output.videoSettings = [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ]
        }
    }

    private enum SetupError: LocalizedError {
        case inputRejected
        case outputRejected

        var errorDescription: String? {
            switch self {
            case .inputRejected: return "AVFoundation rejected the external camera input."
            case .outputRejected: return "AVFoundation rejected the video frame output."
            }
        }
    }
}
