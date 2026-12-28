import Foundation
import CoreGraphics
import Metal

final class SceneCompositor {
    private static let lock = NSLock()
    private static var instance: SceneCompositor?

    // A transient Metal error while the login session initializes must not
    // poison the cache for the lifetime of the process.
    static func shared() throws -> SceneCompositor {
        try lock.withLock {
            if let instance { return instance }
            let created = try SceneCompositor()
            instance = created
            return created
        }
    }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let background, animation: MTLRenderPipelineState
    private let noise: MTLTexture
    private let paintings = NSCache<NSString, AnyObject>()

    private init() throws {
        guard let gpu = MTLCreateSystemDefaultDevice(), let commands = gpu.makeCommandQueue()
        else { throw RenderError.metal }
        paintings.totalCostLimit = 160 * 1024 * 1024
        device = gpu
        queue = commands
        let source = try gpu.makeLibrary(source:sceneShaders,options:nil)
        func pipeline(_ fragment:String) throws -> MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = source.makeFunction(name:"triangle")
            descriptor.fragmentFunction = source.makeFunction(name:fragment)
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            return try gpu.makeRenderPipelineState(descriptor:descriptor)
        }
        background = try pipeline("terrain")
        animation = try pipeline("compose")
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.r8Unorm,width:256,height:256,mipmapped:false)
        desc.storageMode = .shared
        guard let tex = gpu.makeTexture(descriptor:desc) else { throw RenderError.metal }
        var generator = Grain()
        let values = (0..<65536).map { _ in UInt8(generator.next()*256) }
        tex.replace(region:MTLRegionMake2D(0,0,256,256),mipmapLevel:0,withBytes:values,bytesPerRow:256)
        noise = tex
    }

    private func target(_ width:Int,_ height:Int, readable:Bool = false) throws -> MTLTexture {
        guard width > 0, height > 0, max(width,height) <= 16384 else { throw RenderError.bitmap }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:height,mipmapped:false)
        desc.storageMode = readable ? .shared : .private
        desc.usage = [.shaderRead,.renderTarget]
        guard let tex = device.makeTexture(descriptor:desc) else { throw RenderError.metal }
        return tex
    }

    func artwork(_ state:AtmosphereState,width:Int,height:Int) throws -> MTLTexture {
        let renderer = SceneArtworkRenderer()
        if let url = state.gallery?.image {
            let stamp = try url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
            let key = "\(url.path)-\(stamp?.timeIntervalSince1970 ?? 0)-\(width)x\(height)" as NSString
            if let cached = paintings.object(forKey:key) as? MTLTexture { return cached }
            let image = try renderer.shore(state,width:width,height:height,device:device)
            paintings.setObject(image,forKey:key,cost:width*height*4)
            return image
        }
        let result = try target(width,height)
        let plate = try renderer.shore(state,width:width,height:height,device:device)
        try draw(state,texture:plate,into:result,base:true)
        return result
    }

    // Offscreen callers wait on their worker thread. The desktop submits asynchronously.
    func draw(_ s:AtmosphereState, texture:MTLTexture, into output:MTLTexture,
              previous:MTLTexture? = nil, fade:Double = 1, time:Double = 11,
              drawable:MTLDrawable? = nil, base:Bool = false,
              completed:(() -> Void)? = nil) throws {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = output
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let command = queue.makeCommandBuffer(), let encoder = command.makeRenderCommandEncoder(descriptor:pass)
        else { throw RenderError.metal }
        typealias Vec = SIMD4<Float>
        func rgb(_ c:RGB) -> Vec { Vec(Float(c.r),Float(c.g),Float(c.b),1) }
        let christmasFlag: Float = s.specialDay.kind == .christmas ? 1 : 0
        let newYearFlag: Float = s.specialDay.kind == .newYear ? 1 : 0
        let anniversaryFlag: Float = s.specialDay.kind == .anniversary ? 1 : 0
        let accentFlag: Float = (s.specialDay.kind == .solsticeOrEquinox || s.specialDay.kind == .valentine) ? 1 : 0
        let scene = s.gallery?.scene ?? .alpine
        let uniforms = [
            rgb(s.sky),rgb(s.middle),rgb(s.haze),rgb(s.ridge),
            Vec(Float(s.sun.x),Float(s.sun.y),Float(s.moon.x),Float(s.moon.y)),
            Vec(Float(s.night),Float(s.stars),Float(s.lamps),Float(s.gold)),
            Vec(Float(s.snow),Float(s.summer),Float(s.spring),Float(s.autumn)),
            Vec(Float(output.width)/Float(output.height),Float(time),Float(fade),1/Float(output.height)),
            Vec(christmasFlag,newYearFlag,anniversaryFlag,accentFlag),
            scene.geometry, scene.grade(s),
            Vec(scene.mode == .imageBacked ? 1 : 0,scene == .nordic ? 1 : 0,scene == .european ? 1 : 0,0)
        ]
        encoder.setRenderPipelineState(base ? background : animation)
        encoder.setFragmentBytes(uniforms,length:MemoryLayout<Vec>.stride*uniforms.count,index:0)
        encoder.setFragmentTexture(texture,index:0)
        encoder.setFragmentTexture(noise,index:1)
        if !base { encoder.setFragmentTexture(previous ?? texture,index:2) }
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        encoder.endEncoding()
        if let drawable { command.present(drawable) }
        if let completed { command.addCompletedHandler { _ in completed() } }
        command.commit()
        if drawable == nil {
            command.waitUntilCompleted()
            if let error = command.error { throw error }
        }
    }

    func snapshot(_ state:AtmosphereState,width:Int,height:Int,time:Double = 11) throws -> CGImage {
        var state = state
        if state.gallery == nil { state.gallery = GalleryManager.shared.resolve(state.season) }
        let art = try artwork(state,width:width,height:height)
        let image = try target(width,height,readable:true)
        try draw(state,texture:art,into:image,time:time)
        let flags = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        guard let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,
            bytesPerRow:width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:flags),
              let data = ctx.data else { throw RenderError.bitmap }
        image.getBytes(data,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,height),mipmapLevel:0)
        guard let result = ctx.makeImage() else { throw RenderError.bitmap }
        return result
    }
}
