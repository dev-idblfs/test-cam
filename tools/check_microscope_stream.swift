import AVFoundation
import CoreImage
import Foundation

// Local diagnostic only: receive frames, without writing or transmitting images.
final class FrameCounter: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let lock = NSLock()
    private var count = 0
    private var width = 0
    private var height = 0
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lock.lock()
        count += 1
        width = CVPixelBufferGetWidth(buffer)
        height = CVPixelBufferGetHeight(buffer)
        lock.unlock()
    }
    func snapshot() -> (Int, Int, Int) {
        lock.lock()
        defer { lock.unlock() }
        return (count, width, height)
    }
}

func runUntil(_ deadline: Date, condition: () -> Bool) {
    while Date() < deadline && !condition() {
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
}

let status = AVCaptureDevice.authorizationStatus(for: .video)
print("Camera authorization: \(status.rawValue)")
if status == .notDetermined {
    final class PermissionResponse: @unchecked Sendable {
        private let lock = NSLock()
        private var finished = false
        func finish() { lock.lock(); finished = true; lock.unlock() }
        func isFinished() -> Bool { lock.lock(); defer { lock.unlock() }; return finished }
    }
    let response = PermissionResponse()
    AVCaptureDevice.requestAccess(for: .video) { _ in response.finish() }
    runUntil(Date().addingTimeInterval(20), condition: { response.isFinished() })
}
guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized else {
    print("Camera access is not granted to this process. Allow camera access to the calling app in macOS Settings before retrying.")
    exit(3)
}
let devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .video, position: .unspecified).devices
guard let device = devices.first(where: { $0.localizedName == "ST301" }) else {
    print("ST301 is not connected.")
    exit(2)
}
let session = AVCaptureSession()
let counter = FrameCounter()
let queue = DispatchQueue(label: "scalp_scope.diagnostic.frames")
do {
    let input = try AVCaptureDeviceInput(device: device)
    let output = AVCaptureVideoDataOutput()
    output.alwaysDiscardsLateVideoFrames = true
    output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    output.setSampleBufferDelegate(counter, queue: queue)
    session.beginConfiguration()
    if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
    guard session.canAddInput(input) else { print("Cannot add camera input."); exit(4) }
    session.addInput(input)
    guard session.canAddOutput(output) else { print("Cannot add video output."); exit(4) }
    session.addOutput(output)
    session.commitConfiguration()
    session.startRunning()
    let start = Date()
    runUntil(start.addingTimeInterval(10), condition: { counter.snapshot().0 >= 60 })
    let elapsed = Date().timeIntervalSince(start)
    session.stopRunning()
    let (frames, width, height) = counter.snapshot()
    print("Camera: \(device.localizedName)")
    print("Received \(frames) video frames at \(width)x\(height) in \(String(format: "%.2f", elapsed)) seconds.")
    print("Images were not saved or transmitted.")
    if frames == 0 { exit(5) }
} catch {
    print("Stream failed: \(error.localizedDescription)")
    exit(4)
}
