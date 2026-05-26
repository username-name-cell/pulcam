import CoreVideo
import Foundation

nonisolated enum SkinSampler {
    static func averageRGB(in pixelBuffer: CVPixelBuffer, faceBoundingBox: CGRect) -> RGBSample? {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let roi = skinROI(from: faceBoundingBox, width: width, height: height)

        guard roi.width > 8, roi.height > 8 else { return nil }

        let bytes = baseAddress.assumingMemoryBound(to: UInt8.self)
        var red = 0.0
        var green = 0.0
        var blue = 0.0
        var count = 0

        let step = 3
        for y in stride(from: Int(roi.minY), to: Int(roi.maxY), by: step) {
            for x in stride(from: Int(roi.minX), to: Int(roi.maxX), by: step) {
                let offset = y * bytesPerRow + x * 4
                let b = Double(bytes[offset])
                let g = Double(bytes[offset + 1])
                let r = Double(bytes[offset + 2])

                if isLikelySkin(red: r, green: g, blue: b) {
                    red += r
                    green += g
                    blue += b
                    count += 1
                }
            }
        }

        guard count > 30 else { return nil }

        return RGBSample(
            red: red / Double(count),
            green: green / Double(count),
            blue: blue / Double(count)
        )
    }

    private static func skinROI(from boundingBox: CGRect, width: Int, height: Int) -> CGRect {
        let faceX = boundingBox.minX * CGFloat(width)
        let faceY = (1 - boundingBox.maxY) * CGFloat(height)
        let faceW = boundingBox.width * CGFloat(width)
        let faceH = boundingBox.height * CGFloat(height)

        let roi = CGRect(
            x: faceX + faceW * 0.22,
            y: faceY + faceH * 0.20,
            width: faceW * 0.56,
            height: faceH * 0.46
        )

        return roi
            .intersection(CGRect(x: 0, y: 0, width: width, height: height))
            .integral
    }

    private static func isLikelySkin(red: Double, green: Double, blue: Double) -> Bool {
        let brightness = (red + green + blue) / 3
        guard brightness > 35, brightness < 245 else { return false }
        return red > blue * 0.85 && green > blue * 0.72 && max(red, green, blue) - min(red, green, blue) > 8
    }
}
