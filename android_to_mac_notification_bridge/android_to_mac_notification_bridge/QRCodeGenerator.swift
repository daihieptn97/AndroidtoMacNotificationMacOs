import Foundation
import CoreImage
import AppKit

struct QRCodeGenerator {
    private let context = CIContext()

    func image(from string: String, size: CGFloat = 240) -> NSImage? {
        guard let data = string.data(using: .utf8) else { return nil }
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let ciImage = filter.outputImage else { return nil }
        let transform = CGAffineTransform(scaleX: size / ciImage.extent.size.width,
                                          y: size / ciImage.extent.size.height)
        let scaled = ciImage.transformed(by: transform)
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        let nsImage = NSImage(size: NSSize(width: scaled.extent.size.width, height: scaled.extent.size.height))
        nsImage.lockFocus()
        NSGraphicsContext.current?.cgContext.draw(cgImage, in: CGRect(origin: .zero, size: nsImage.size))
        nsImage.unlockFocus()
        return nsImage
    }
}
