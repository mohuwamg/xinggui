import AppKit
import QuartzCore
import IOSurface
import CoreVideo

// The builder and the screen saver use identical, row-aligned native BGRA.
enum Sheet: String, CaseIterable {
    case horizon, dial, axis, glyphs

    func dimensions(small: Bool) -> (width: Int, height: Int) {
        switch self {
        case .horizon: return small ? (640, 400) : (1586, 992)
        case .dial: return small ? (256, 256) : (576, 576)
        case .axis: return small ? (280, 30) : (784, 84)
        case .glyphs:
            let side = small ? 28 : 70
            return (TexturePack.columns * side, TexturePack.rows * side)
        }
    }

    func filename(small: Bool) -> String { rawValue + (small ? "-small" : "") + ".bgra" }
    static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    static let format = CGBitmapInfo.byteOrder32Little.union(
        CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue))
    static func stride(_ width: Int) -> Int { (width * 4 + 63) & ~63 }

    func read(from directory: URL, small: Bool, direct: Bool) throws -> AnyObject {
        let size = dimensions(small: small)
        // Keep all luma samples of the painting. Only the opaque background uses
        // 4:2:0 chroma. Text, stars, plate and offline renders retain full BGRA.
        #if arch(arm64)
        if self == .horizon && direct && !small,
           let compact = VideoBackdrop.read(directory, width: size.width, height: size.height) {
            return compact
        }
        #endif
        let row = Self.stride(size.width)
        let data = try NSData(contentsOf: directory.appendingPathComponent(filename(small: small)), options: .alwaysMapped)
        guard data.length == row * size.height else { throw CocoaError(.fileReadCorruptFile) }
        // Fill the compositor's surface once. The mapped file is released immediately.
        // No global surface IDs, no second decoded bitmap, no per-frame pixel copies.
        if direct, let surface = IOSurface(properties: [
            .width: size.width, .height: size.height, .bytesPerElement: 4,
            .bytesPerRow: row, .pixelFormat: UInt32(0x42475241)
        ]), surface.bytesPerRow == row, surface.lock(options: [], seed: nil) == 0 {
            memcpy(surface.baseAddress, data.bytes, data.length)
            surface.unlock(options: [], seed: nil)
            return surface
        }
        // Offline render(in:) and machines rejecting the surface layout use a CGImage.
        guard let provider = CGDataProvider(data: data),
              let image = CGImage(width: size.width, height: size.height, bitsPerComponent: 8, bitsPerPixel: 32,
                                  bytesPerRow: row, space: Self.space, bitmapInfo: Self.format,
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw CocoaError(.fileReadCorruptFile) }
        return image
    }
}

/// Only active scenes retain the textures. Each character is stored once per style,
/// even when it recurs across all sixty seconds, all sixty minutes and other rings.
final class TexturePack {
    private final class Marker: NSObject {}
    private static weak var sharedSmall: TexturePack?
    private static weak var sharedFull: TexturePack?

    // The desktop reuses the resources in its embedded .saver bundle.
    static var resources: URL? {
        let owner = Bundle(for: Marker.self)
        if let url = owner.url(forResource: "星轨", withExtension: "saver") {
            return url.appendingPathComponent("Contents/Resources")
        }
        return owner.resourceURL
    }

    static func bundled(small: Bool) -> TexturePack? {
        if let cached = small ? sharedSmall : sharedFull { return cached }
        guard let directory = resources, let value = try? TexturePack(directory: directory, small: small) else { return nil }
        if small { sharedSmall = value } else { sharedFull = value }
        return value
    }

    static let columns = 8
    static let rows = 6
    static let cell = CGSize(width: 28, height: 28)
    static let glyphs = Array("零一二三四五六七八九十月日星期时分秒")
    static let yearGlyphs = Array("〇一二三四五六七八九年")
    static let indices = Dictionary(uniqueKeysWithValues: glyphs.enumerated().map { ($1, $0) })
    static let yearIndices = Dictionary(uniqueKeysWithValues: yearGlyphs.enumerated().map { ($1, $0 + glyphs.count * 2) })
    let horizon: AnyObject
    private let directory: URL
    private let small: Bool
    private let direct: Bool
    private(set) weak var activeWheel: WheelTextures?

    init(directory: URL, small: Bool, direct: Bool = true) throws {
        self.directory = directory
        self.small = small
        self.direct = direct
        horizon = try Sheet.horizon.read(from: directory, small: small, direct: direct)
    }

    // A sky view can outlive the wheel in the same process. Retain only the horizon then.
    func wheel() -> WheelTextures? {
        if let activeWheel { return activeWheel }
        let wheel = try? WheelTextures(directory: directory, small: small, direct: direct)
        activeWheel = wheel
        return wheel
    }
}

final class WheelTextures {
    private let dial: AnyObject
    private let axis: AnyObject
    let letters: AnyObject

    init(directory: URL, small: Bool, direct: Bool) throws {
        dial = try Sheet.dial.read(from: directory, small: small, direct: direct)
        axis = try Sheet.axis.read(from: directory, small: small, direct: direct)
        letters = try Sheet.glyphs.read(from: directory, small: small, direct: direct)
    }

    // The dial is symmetric about both axes. Only the illuminated reading line is unique.
    func installPlate(on plate: CALayer) {
        for x: CGFloat in [-1, 1] {
            for y: CGFloat in [-1, 1] {
                let center = CGPoint(x: 500 + x * 250, y: 500 + y * 250)
                let item = sprite(in: plate, size: CGSize(width: 500, height: 500), at: center)
                item.setAffineTransform(CGAffineTransform(scaleX: x, y: y))
                item.contents = dial
                item.minificationFilter = .linear
            }
        }
        let line = sprite(in: plate, size: CGSize(width: 560, height: 60), at: CGPoint(x: 720, y: 500))
        line.contents = axis
        line.minificationFilter = .linear
    }

    func displayYear(_ text: String, on layer: CALayer) {
        let count = text.count
        if layer.sublayers?.count != count {
            layer.sublayers = (0..<count).map { _ in
                let item = CALayer()
                item.bounds = CGRect(origin: .zero, size: TexturePack.cell)
                item.contents = letters
                return item
            }
        }
        guard let items = layer.sublayers else { return }
        for (i, char) in text.enumerated() {
            let x = layer.bounds.midX + (CGFloat(i) - CGFloat(count - 1) * 0.5) * 13.9
            items[i].position = CGPoint(x: x, y: layer.bounds.midY)
            items[i].contentsRect = Self.rect(TexturePack.yearIndices[char]!)
        }
    }

    static func rect(_ slot: Int) -> CGRect {
        let w = 1 / CGFloat(TexturePack.columns), h = 1 / CGFloat(TexturePack.rows)
        return CGRect(x: CGFloat(slot % TexturePack.columns) * w, y: CGFloat(slot / TexturePack.columns) * h,
                      width: w, height: h)
    }
}

private enum VideoBackdrop {
    static func read(_ directory: URL, width: Int, height: Int) -> IOSurface? {
        guard let bytes = try? NSData(contentsOf: directory.appendingPathComponent("horizon.nv12"),options: .alwaysMapped),
              bytes.length == width * height * 3 / 2 else { return nil }
        var buffer: CVPixelBuffer?
        let options = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
        guard CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
                                 options, &buffer) == kCVReturnSuccess, let buffer,
              CVPixelBufferGetPlaneCount(buffer) == 2,
              let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue(),
              CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        for plane in 0...1 {
            let stride = CVPixelBufferGetBytesPerRowOfPlane(buffer, plane)
            guard let base = CVPixelBufferGetBaseAddressOfPlane(buffer, plane), stride >= width else { return nil }
            guard CVPixelBufferGetHeightOfPlane(buffer, plane) == height >> plane else { return nil }
            let start = bytes.bytes.advanced(by: plane * width * height)
            for y in 0..<(height >> plane) {
                memcpy(base.advanced(by: y * stride), start.advanced(by: y * width), width)
            }
        }
        return surface
    }
}

