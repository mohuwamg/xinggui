import AppKit
import QuartzCore

@main
struct Bake {
    // Offline conversion only. Store full range BT.601 luminance and averaged 2×2 chroma.
    private static func encode(_ base: UnsafeRawPointer, width: Int, height: Int, row: Int) -> Data {
        precondition(width.isMultiple(of: 2) && height.isMultiple(of: 2))
        let pixels = base.assumingMemoryBound(to: UInt8.self)
        let plane = width * height
        var bytes = Data(count: plane * 3 / 2)
        bytes.withUnsafeMutableBytes { buffer in
            let out = buffer.bindMemory(to: UInt8.self)
            for y in stride(from: 0, to: height, by: 2) {
                for x in stride(from: 0, to: width, by: 2) {
                    var cb = 0, cr = 0
                    for j in 0..<2 {
                        for i in 0..<2 {
                            let offset = row * (y + j) + (x + i) * 4
                            let r = Int(pixels[offset + 2]), g = Int(pixels[offset + 1]), b = Int(pixels[offset])
                            out[(y + j) * width + x + i] = UInt8((19595*r + 38470*g + 7471*b + 32768) >> 16)
                            cb += -11059*r - 21709*g + 32768*b
                            cr += 32768*r - 27439*g - 5329*b
                        }
                    }
                    let p = plane + (y / 2) * width + x
                    out[p] = UInt8(clamping: 128 + ((cb + 131072) >> 18))
                    out[p+1] = UInt8(clamping: 128 + ((cr + 131072) >> 18))
                }
            }
        }
        return bytes
    }

    static func main() throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        guard let background = Artwork.twilight else { throw CocoaError(.fileReadNoSuchFile) }
        for small in [false, true] {
            for sheet in Sheet.allCases {
                try autoreleasepool {
                    let size = sheet.dimensions(small: small)
                    let row = Sheet.stride(size.width)
                    let ctx = CGContext(data: nil, width: size.width, height: size.height, bitsPerComponent: 8,
                                        bytesPerRow: row, space: Sheet.space, bitmapInfo: Sheet.format.rawValue)!
                    ctx.interpolationQuality = .high
                    let frame = CGRect(x: 0, y: 0, width: size.width, height: size.height)
                    switch sheet {
                    case .horizon:
                        ctx.draw(background, in: frame)
                        ctx.draw(NightSky.starMap, in: frame)
                        if !small {
                            let nv12 = encode(ctx.data!, width: size.width, height: size.height, row: row)
                            try nv12.write(to: directory.appendingPathComponent("horizon.nv12"))
                        }
                    case .dial:
                        ctx.scaleBy(x: frame.width / 500, y: frame.height / 500)
                        ClockFace.drawRim(ctx)
                    case .axis:
                        ctx.scaleBy(x: frame.width / 560, y: frame.height / 60)
                        ctx.translateBy(x: 60, y: 30)
                        ClockFace.drawAxis(ctx)
                    case .glyphs:
                        let labels = TexturePack.glyphs
                        let strings = labels + labels + TexturePack.yearGlyphs
                        precondition(strings.count <= TexturePack.columns * TexturePack.rows)
                        let scale: CGFloat = small ? 1 : 2.5
                        ctx.scaleBy(x: scale, y: scale)
                        // Slots count upward from the lower left in the unflipped scene.
                        for (slot, text) in strings.enumerated() {
                            let img = Lettering.shared.image(String(text), lit: slot >= labels.count, year: slot >= labels.count * 2)
                            let cell = TexturePack.cell
                            let x = CGFloat(slot % TexturePack.columns) * cell.width
                            let y = CGFloat(slot / TexturePack.columns) * cell.height
                            let clip = CGRect(origin: CGPoint(x: x, y: y), size: cell)
                            ctx.saveGState()
                            ctx.clip(to: clip)
                            ctx.draw(img, in: CGRect(x: clip.midX - Lettering.size.width / 2,
                                                    y: clip.midY - Lettering.size.height / 2,
                                                    width: Lettering.size.width, height: Lettering.size.height))
                            ctx.restoreGState()
                        }
                    }
                    let bytes = Data(bytesNoCopy: ctx.data!, count: row * size.height, deallocator: .none)
                    try withExtendedLifetime(ctx) {
                        try bytes.write(to: directory.appendingPathComponent(sheet.filename(small: small)))
                    }
                }
            }
        }
    }
}
