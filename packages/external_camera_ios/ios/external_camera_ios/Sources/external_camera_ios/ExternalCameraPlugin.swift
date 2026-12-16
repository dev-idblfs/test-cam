import AVFoundation
import AVKit
import CoreImage
import Flutter
import ImageIO
import UIKit

public final class ExternalCameraPlugin: NSObject, FlutterPlugin, AVCaptureVideoDataOutputSampleBufferDelegate {
    private let session = AVCaptureSession()
    // All capture state and samples are accessed on this serial queue.
    private let queue = DispatchQueue(label: "scalp_scope.capture")
    private let context = CIContext()
    private var deviceID: String?
    private var frame: CVPixelBuffer?
    private var frameTime = Date.distantPast
    private var openedAt = Date.distantPast
    private var channel: FlutterMethodChannel?
    private var hostViewProvider: (() -> UIView?)?
    private var captureInteraction: UIInteraction?
    private weak var interactionView: UIView?
    private var lastHardwareState = ""

    public static func register(with registrar: FlutterPluginRegistrar) {
        let instance = ExternalCameraPlugin()
        let channel = FlutterMethodChannel(name: "scalp_scope/external_camera", binaryMessenger: registrar.messenger())
        instance.channel = channel
        registrar.addMethodCallDelegate(instance, channel: channel)
        instance.hostViewProvider = { [weak registrar] in
            registrar?.viewController?.viewIfLoaded
        }
        registrar.register(PreviewFactory(session: instance.session), withId: "scalp_scope/preview")
    }

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "setHardwareCaptureEnabled":
            result(setHardwareCaptureEnabled(call.arguments as? Bool ?? false))
        case "connect":
            guard #available(iOS 17.0, *), UIDevice.current.userInterfaceIdiom == .pad else {
                result(["phase": "unsupported", "message": "Direct USB microscopes require a supported USB-C iPad with iPadOS 17 or later. iPhone USB camera access is not supported by this app."])
                return
            }
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized: connect(result)
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { allowed in
                    if allowed { self.connect(result) }
                    else { self.reply(result, ["phase": "permissionDenied", "message": "Allow Camera access in Settings, then tap Retry."]) }
                }
            default:
                result(["phase": "permissionDenied", "message": "Allow Camera access in Settings, then tap Retry."])
            }
        case "capture":
            queue.async {
                self.recordDiagnostic("capture_requested", details: [:])
                guard self.session.isRunning, let frame = self.frame,
                      Date().timeIntervalSince(self.frameTime) < 2 else {
                    self.reply(result, FlutterError(code: "NO_FRAME", message: "No current microscope frame is available.", details: nil))
                    return
                }
                let image = CIImage(cvPixelBuffer: frame)
                guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                      let jpeg = self.context.jpegRepresentation(of: image, colorSpace: colorSpace,
                          options: [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.95]) else {
                    self.reply(result, FlutterError(code: "JPEG", message: "Could not encode the microscope frame.", details: nil))
                    return
                }
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("ScalpScope-\(UUID().uuidString).jpg")
                do {
                    try jpeg.write(to: url, options: .atomic)
                    self.recordDiagnostic("capture_encoded", details: ["bytes": jpeg.count])
                    self.reply(result, url.path)
                } catch {
                    self.reply(result, FlutterError(code: "WRITE", message: error.localizedDescription, details: nil))
                }
            }
        case "stop":
            _ = setHardwareCaptureEnabled(false)
            queue.async {
                self.reset()
                self.reply(result, nil)
            }
        default: result(FlutterMethodNotImplemented)
        }
    }

    // Register on the active Flutter view controller, with an explicit readiness
    // acknowledgement, rather than on a transient embedded preview view.
    private func setHardwareCaptureEnabled(_ enabled: Bool) -> Bool {
        guard #available(iOS 17.2, *) else { return !enabled }
        if enabled {
            let host = hostViewProvider?() ?? UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
                .flatMap { $0.windows }
                .first(where: { $0.isKeyWindow })?.rootViewController?.viewIfLoaded
            if let host = host, interactionView !== host || captureInteraction == nil {
                if let existing = captureInteraction { interactionView?.removeInteraction(existing) }
                let interaction = AVCaptureEventInteraction { [weak self] event in
                    self?.handleHardwareCaptureEvent(completed: event.phase == .ended)
                }
                interaction.isEnabled = false
                host.addInteraction(interaction)
                captureInteraction = interaction
                interactionView = host
            }
        }
        let interaction = captureInteraction as? AVCaptureEventInteraction
        let attached = interactionView?.window != nil
        interaction?.isEnabled = enabled && attached
        let active = interaction?.isEnabled ?? false
        let state = "requested=\(enabled), enabled=\(active), attached=\(attached)"
        if state != lastHardwareState {
            lastHardwareState = state
            queue.async {
                self.recordDiagnostic("hardware_handler_state", details: [
                    "requested": enabled, "enabled": active, "attachedToWindow": attached,
                    "sessionRunning": self.session.isRunning
                ])
            }
        }
        return enabled ? active : !active
    }

    private func handleHardwareCaptureEvent(completed: Bool) {
        queue.async {
            self.recordDiagnostic("system_capture_event", details: ["completed": completed])
            guard completed, self.session.isRunning, self.frame != nil,
                  Date().timeIntervalSince(self.frameTime) < 2 else { return }
            DispatchQueue.main.async {
                self.channel?.invokeMethod("hardwareCapture", arguments: nil)
            }
        }
    }

    private func connect(_ result: @escaping FlutterResult) {
        queue.async {
            guard #available(iOS 17.0, *) else { return }
            let devices = AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .video, position: .unspecified).devices
            guard let device = devices.first(where: { $0.localizedName.contains("ST301") }) ?? devices.first else {
                self.reset()
                self.reply(result, ["phase": "waiting", "message": "Connect your USB-C microscope to begin."])
                return
            }
            if self.deviceID != device.uniqueID || !self.session.isRunning {
                self.reset()
                do {
                    let output = AVCaptureVideoDataOutput()
                    output.setSampleBufferDelegate(self, queue: self.queue)
                    try MicroscopeCaptureSession.configure(self.session, device: device, output: output)
                    if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
                        connection.automaticallyAdjustsVideoMirroring = false
                        connection.isVideoMirrored = false
                    }
                    self.deviceID = device.uniqueID
                    self.openedAt = Date()
                    self.session.startRunning()
                    self.recordDiagnostic("session_started", details: [
                        "camera": device.localizedName,
                        "preset": self.session.sessionPreset.rawValue,
                        "running": self.session.isRunning
                    ])
                } catch {
                    let error = error as NSError
                    self.recordDiagnostic("setup_failed", details: [
                        "camera": device.localizedName,
                        "error": error.localizedDescription,
                        "domain": error.domain,
                        "code": error.code
                    ])
                    self.reset()
                    self.reply(result, ["phase": "error", "message": "Could not start the external camera. Reconnect it and tap Retry."])
                    return
                }
            }
            if let frame = self.frame, Date().timeIntervalSince(self.frameTime) < 2 {
                self.reply(result, ["phase": "live", "message": "Microscope connected",
                    "aspectRatio": Double(CVPixelBufferGetWidth(frame)) / Double(CVPixelBufferGetHeight(frame))])
            } else if Date().timeIntervalSince(self.openedAt) > 10 {
                self.reset()
                self.reply(result, ["phase": "error", "message": "The microscope stopped sending video. Reconnect it and tap Retry."])
            } else {
                self.reply(result, ["phase": "connecting", "message": "Waiting for microscope video…"])
            }
        }
    }

    private func reset() {
        if session.isRunning { session.stopRunning() }
        session.beginConfiguration()
        for input in session.inputs { session.removeInput(input) }
        for output in session.outputs { session.removeOutput(output) }
        session.commitConfiguration()
        frame = nil
        deviceID = nil
        frameTime = .distantPast
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if frame == nil, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            recordDiagnostic("first_frame", details: [
                "width": CVPixelBufferGetWidth(buffer),
                "height": CVPixelBufferGetHeight(buffer)
            ])
        }
        frame = CMSampleBufferGetImageBuffer(sampleBuffer)
        frameTime = Date()
    }

    // Metadata only, so a physical-device failure can be inspected without
    // collecting any microscope images. Keep a small bounded event history.
    private var diagnosticEvents: [[String: Any]] = []
    private func recordDiagnostic(_ event: String, details: [String: Any]) {
        var entry = details
        entry["event"] = event
        entry["time"] = ISO8601DateFormatter().string(from: Date())
        diagnosticEvents.append(entry)
        diagnosticEvents = Array(diagnosticEvents.suffix(20))
        print("[ScalpScope] \(entry)")
        do {
            let directory = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true)
            let data = try JSONSerialization.data(withJSONObject: diagnosticEvents, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: directory.appendingPathComponent("camera-diagnostics.json"), options: .atomic)
        } catch {
            print("[ScalpScope] Could not persist camera diagnostics: \(error.localizedDescription)")
        }
    }

    private func reply(_ result: @escaping FlutterResult, _ value: Any?) {
        DispatchQueue.main.async { result(value) }
    }
}

private final class PreviewFactory: NSObject, FlutterPlatformViewFactory {
    let session: AVCaptureSession
    init(session: AVCaptureSession) { self.session = session; super.init() }
    func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
        Preview(session: session, frame: frame)
    }
}

private final class Preview: NSObject, FlutterPlatformView {
    let preview: PreviewView
    init(session: AVCaptureSession, frame: CGRect) {
        preview = PreviewView(frame: frame)
        super.init()
        preview.previewLayer.session = session
        preview.previewLayer.videoGravity = .resizeAspect
        if let connection = preview.previewLayer.connection, connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
    }
    func view() -> UIView { preview }
}

private final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
