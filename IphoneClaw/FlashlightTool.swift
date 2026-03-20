import Foundation
import AVFoundation

struct FlashlightTool: IntegrationTool {
    let name = "Flashlight"

    func canHandle(_ input: String) -> Bool {
        let lower = input.lowercased()
        let keywords = ["flashlight", "torch", "flash light", "turn on light", "turn off light"]
        return keywords.contains(where: { lower.contains($0) })
    }

    func execute(_ input: String) async throws -> String {
        let lower = input.lowercased()
        let turnOff = lower.contains("off")

        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
            return "This device doesn't have a flashlight."
        }

        do {
            try device.lockForConfiguration()
            if turnOff {
                device.torchMode = .off
            } else {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            }
            device.unlockForConfiguration()
            return turnOff ? "Flashlight turned off." : "Flashlight turned on."
        } catch {
            return "Couldn't control the flashlight: \(error.localizedDescription)"
        }
    }
}
