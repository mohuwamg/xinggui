import AppKit
import QuartzCore
import Metal

@main
struct Render {
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 4 || args.count == 6, let w = Int(args[1]), let h = Int(args[2]),
              w > 0 && h > 0 else {
            print("Render width height output.png [frames fps]")
            exit(1)
        }
        _ = NSApplication.shared
        let size = CGSize(width: w, height: h)
        let count = args.count == 6 ? Int(args[4])! : 1
        let fps = args.count == 6 ? Double(args[5])! : 1
        let style = SceneStyle(rawValue: ProcessInfo.processInfo.environment["XINGGUI_STYLE"] ?? "") ?? .wheel
        precondition(style == .digital || Artwork.twilight != nil, "Place Twilight.png beside Render")
        let scene = Scene(style: style)
        scene.layout(size: size)
        let video = style == .digital && count > 1 ? FlipRenderer(scene) : nil
        let start = ISO8601DateFormatter().date(from: "2026-12-16T18:23:57+08:00")!
        for index in 0..<count {
            try autoreleasepool {
                let elapsed = Double(index) / fps
                let date = start.addingTimeInterval(0.5 + elapsed)
                let frame: CGImage
                if let video {
                    frame = video.render(date: date, elapsed: elapsed)
                } else {
                    scene.update(date: date, elapsed: elapsed)
                    frame = paint(size, scale: 1) { scene.root.render(in: $0) }
                }
                let filename = count == 1 ? args[3] : String(format: "%@/%05d.png", args[3], index)
                let data = NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:])!
                try data.write(to: URL(fileURLWithPath: filename))
            }
        }
    }
}

/// CALayer.render(in:) ignores perspective and explicit animations. Advance a paused
/// layer tree on an offscreen Metal target to export the actual flip at a fixed rate.
private final class FlipRenderer {
    let scene: Scene
    let queue: MTLCommandQueue
    let texture: MTLTexture
    let renderer: CARenderer

    init(_ scene: Scene) {
        self.scene = scene
        let device = MTLCreateSystemDefaultDevice()!
        let size = scene.root.bounds.size
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,
            width: Int(size.width), height: Int(size.height), mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead, .shaderWrite]
        descriptor.storageMode = .shared
        texture = device.makeTexture(descriptor: descriptor)!
        queue = device.makeCommandQueue()!
        renderer = CARenderer(mtlTexture: texture, options: [kCARendererMetalCommandQueue: queue])
        renderer.bounds = scene.root.bounds
        // Texture row zero and the AppKit scene use opposite vertical origins.
        scene.root.sublayerTransform = CATransform3DMakeScale(1, -1, 1)
        scene.root.speed = 0
        renderer.layer = scene.root
    }

    func render(date: Date, elapsed: Double) -> CGImage {
        withoutAnimation {
            scene.root.timeOffset = 1 + elapsed
            scene.tickSaver(date: date, fps: 30, reducedMotion: false)
        }
        CATransaction.flush()
        renderer.beginFrame(atTime: CACurrentMediaTime(), timeStamp: nil)
        renderer.addUpdate(renderer.bounds)
        renderer.render()
        renderer.endFrame()
        let fence = queue.makeCommandBuffer()!
        fence.commit()
        fence.waitUntilCompleted()
        let w = texture.width, h = texture.height
        let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: w * 4, space: Sheet.space, bitmapInfo: Sheet.format.rawValue)!
        texture.getBytes(context.data!, bytesPerRow: w * 4,
                         from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        return context.makeImage()!
    }
}
