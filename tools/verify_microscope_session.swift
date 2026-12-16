import AVFoundation
import Foundation

private final class Frames: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let lock = NSLock()
    private var received = 0
    private var size = ""
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let frame = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lock.lock()
        received += 1
        size = "\(CVPixelBufferGetWidth(frame))x\(CVPixelBufferGetHeight(frame))"
        lock.unlock()
    }
    func snapshot() -> (Int, String) {
        lock.lock()
        defer { lock.unlock() }
        return (received, size)
    }
}

@main
struct VerifyMicroscopeSession {
    static func main() throws {
        let devices = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.external], mediaType: .video, position: .unspecified).devices
        guard let device = devices.first(where: { $0.localizedName == "ST301" }) else {
            print("Connect ST301 to the Mac before running this hardware regression check.")
            exit(2)
        }
        let session = AVCaptureSession()
        // Reproduce the bad starting state, then verify the production helper
        // recovers from it and accepts this camera's actual VGA format.
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        let output = AVCaptureVideoDataOutput()
        let frames = Frames()
        output.setSampleBufferDelegate(frames, queue: DispatchQueue(label: "scope.regression"))
        try MicroscopeCaptureSession.configure(session, device: device, output: output)
        guard session.sessionPreset == .vga640x480 else {
            print("FAIL: ST301 should use its supported VGA preset.")
            exit(3)
        }
        session.startRunning()
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline && frames.snapshot().0 < 30 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        session.stopRunning()
        let (count, size) = frames.snapshot()
        guard count >= 10, size == "640x480" else {
            print("FAIL: received \(count) frames at \(size).")
            exit(4)
        }
        print("PASS: production camera configuration recovered from 720p and delivered \(count) frames at \(size). No images saved.")
    }
}
