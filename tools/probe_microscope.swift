import AVFoundation
import Foundation

// Read-only probe. Does not start a capture session or write images.
let discovery = AVCaptureDevice.DiscoverySession(
    deviceTypes: [.external], mediaType: .video, position: .unspecified)
let devices = discovery.devices
if devices.isEmpty {
    print("No external AVFoundation video devices found. USB enumeration alone does not prove video works.")
    exit(2)
}
for device in devices {
    print("Camera: \(device.localizedName)")
    print("Connected: \(device.isConnected)")
    var seen = Set<String>()
    for format in device.formats {
        let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
        for range in format.videoSupportedFrameRateRanges {
            let description = "\(size.width)x\(size.height), \(range.minFrameRate)-\(range.maxFrameRate) fps"
            if seen.insert(description).inserted { print("  \(description)") }
        }
    }
}
