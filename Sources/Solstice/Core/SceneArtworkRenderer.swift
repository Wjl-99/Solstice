import CoreGraphics
import Metal

// This transparent plate is uploaded only when the lighting, season or canvas changes.
// Coordinates are measured in canvas heights to keep brush sizes independent of aspect ratio.
struct SceneArtworkRenderer: SeasonWallpaperRenderer {
    func render(_ season: AtmosphereState, width:Int, height:Int) throws -> CGImage {
        try SceneCompositor.shared().snapshot(season,width:width,height:height)
    }

    func shore(_ s: AtmosphereState, width:Int, height:Int, device:MTLDevice) throws -> MTLTexture {
        // Rasterize fine needles on a regular supersample grid. Tiny, nearly
        // degenerate paths can otherwise vary across CoreGraphics AA backends.
        let grid = s.gallery?.scene == .alpine && max(width,height) <= 1600 ? 2 : 1
        let width = width * grid, height = height * grid
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,
            bytesPerRow:width*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let raw = ctx.data else { throw RenderError.bitmap }
        let h = Double(height), aspect = Double(width)/h
        ctx.clear(CGRect(x:0,y:0,width:width,height:height))
        ctx.translateBy(x:0,y:h)
        ctx.scaleBy(x:h,y:-h)
        let ink = RGB(0x152731).mix(RGB(0x080f21),s.night)
        let snow = RGB(0xe4e7ea).mix(s.haze,0.32).mix(RGB(0x576888),s.night)

        var random = Grain(seed:512)
        func fill(_ c:RGB,_ opacity:Double = 1) {
            ctx.setFillColor(red:c.r,green:c.g,blue:c.b,alpha:opacity)
        }
        func shape(_ points:[(Double,Double)]) {
            ctx.beginPath()
            for (index,p) in points.enumerated() {
                if index == 0 { ctx.move(to:CGPoint(x:p.0,y:p.1)) }
                else { ctx.addLine(to:CGPoint(x:p.0,y:p.1)) }
            }
            ctx.closePath()
            ctx.fillPath()
        }
        func rect(_ x:Double,_ y:Double,_ w:Double,_ height:Double) {
            ctx.fill(CGRect(x:x,y:y,width:w,height:height))
        }
        func fir(_ x:Double,_ y:Double,_ size:Double,_ c:RGB,_ detail:Int) {
            if detail > 9 {
                // Irregular drooping boughs with broken, snow-dusted tips.
                var r = Grain(seed:UInt64(x*100000+size*10000))
                fill(c)
                shape([(x-size*0.011,y),(x,y-size),(x+size*0.011,y)])
                for j in 0..<(detail*4) {
                    let t = Double(j)/Double(detail*4)
                    let side = j%2 == 0 ? 1.0 : -1.0
                    let length = size*(0.024+0.18*t)*(0.31+r.next()*0.72)
                    let py = y-size+size*t*0.87
                    let drop = size*(0.029+r.next()*0.102)
                    let tone = c.mix(s.leaf,r.next()*0.21)
                    fill(tone)
                    shape([(x,py),(x+side*length,py+drop),(x,py+size*0.049)])
                    for k in 1...10 {
                        let u = Double(k)/10
                        let xx = x+side*length*u
                        let yy = py+drop*u+size*0.012*sin(u*3.14)
                        let tip = size*(0.017+0.049*r.next())*(1-u*0.76)
                        fill(tone)
                        shape([(xx,yy-size*0.018),(xx+side*tip*0.63,yy+tip),(xx-side*size*0.017,yy)])
                        fill(snow,s.snow*r.next()*0.8)
                        shape([(xx,yy-size*0.021),(xx+side*tip*0.4,yy),(xx-side*size*0.024,yy-size*0.01)])
                    }
                }
                return
            }
            fill(c)
            rect(x-size*0.013,y-size*0.94,size*0.026,size*0.95)
            for i in 0..<detail {
                let t = Double(i)/Double(detail)
                let py = y-size+size*t*0.84
                let span = size*(0.034+0.15*t)
                let left = span*(0.5+random.next()*0.65), right = span*(0.5+random.next()*0.65)
                let bottom = py+size*(0.13+random.next()*0.08)
                fill(c)
                shape([(x,py),(x-left,bottom),(x-left*0.33,bottom-size*0.025),
                       (x,bottom),(x+right,bottom+size*0.013)])
                fill(snow,s.snow*0.42)
                shape([(x,py),(x-left,bottom),(x,py+size*0.052),(x+right*0.86,bottom-size*0.016)])
            }
        }
        if let url = s.gallery?.image {
            let image = try GalleryManager.decode(url,limit:max(width,height)*2)
            let w = Double(image.width), ih = Double(image.height)
            let zoom = max(aspect/w,1/ih)
            ctx.setFillColor(gray:0.12,alpha:1)
            ctx.fill(CGRect(x:0,y:0,width:aspect,height:1))
            ctx.interpolationQuality = .high
            ctx.translateBy(x:aspect/2,y:0.5)
            ctx.scaleBy(x:zoom,y:-zoom)
            ctx.draw(image,in:CGRect(x:-w/2,y:-ih/2,width:w,height:ih))
        } else if s.gallery?.scene != .nordic {
        if grid > 1 { ctx.setAllowsAntialiasing(false) }
        for layer in 0..<3 {
            let z = Double(layer)
            let base = s.ridge.mix(s.leaf,0.39).mix(ink,0.31+z*0.19).mix(s.haze,0.33-0.11*z)
            let count = Int(aspect*(width < 1000 ? 240 : 780))
            for i in 0...count {
                let x = Double(i)/Double(count), px = x*aspect
                let edge = abs(x-0.56)*1.7
                let rise = edge*edge*(0.099-z*0.038)*(1+0.33*sin(22*x+z*4))
                let y = 0.660+z*0.006-rise-0.007*sin(26*x+z)-0.003*cos(65*x-z)
                let size = (0.005+random.next()*0.023)*(0.68+edge+z*0.16)
                let tone = base.mix(s.leaf,random.next()*0.28)
                fill(base)
                rect(px,y,aspect/Double(count)+0.002,0.68-y)
                if random.next() < 0.35 {
                    let hue = s.leaf.mix(RGB(0x893d36),random.next()*s.autumn*(1-s.night))
                    fill(tone.mix(hue,0.65*s.leaves).mix(snow,s.snow*0.39))
                    let r = size*(0.23+0.25*s.leaves)
                    ctx.fillEllipse(in:CGRect(x:px-r,y:y-r*1.5,width:2*r,height:2*r))
                } else {
                    fir(px,y+0.002,size,tone,8)
                }
            }
        }
        let ground = ink.mix(snow,s.snow*0.75)
        fill(ground)
        for i in 0...900 {
            let x = Double(i)/900
            let y = 0.679-0.002*random.next()-0.0015*cos(x*27)
            fill(ground.mix(s.haze,0.13+0.16*random.next()))
            rect(x*aspect,y,aspect/900+0.001,0.681-y)
        }
        // Near banks leave a clear corridor through the centre of the lake.
        for layer in 0...1 {
            let z = Double(layer)
            let earth = ink.mix(s.leaf,0.39-z*0.22).mix(snow,s.snow*(0.74-z*0.31))
            for i in 0...1200 {
                let u = Double(i)/1200, edge = abs(u-0.48)*2
                let y = 1.059+z*0.04-edge*edge*0.244+0.018*sin(u*20+z)+0.003*sin(u*91)
                if y > 1.08 { continue }
                let x = u*aspect
                fill(earth)
                rect(x,y,aspect/1200+0.001,1.1-y)
                let blade = random.next()*0.038
                fill(ink.mix(s.leaf,random.next()*0.6),0.69)
                shape([(x,y+0.003),(x+blade*0.32,y-blade),(x+0.0014,y+0.004)])
                if i%29 == 0 {
                    fill(earth.mix(ink,0.3))
                    ctx.fillEllipse(in:CGRect(x:x,y:y-0.005,width:random.next()*0.042,height:0.015))
                }
            }
        }
        for x in [0.008,0.032,0.06,0.099,0.947,0.963,0.989] {
            fir(x*aspect,1.03,(0.095+abs(x-0.5)*0.28)*random.next()+0.096,ink,26)
        }
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,
            width:width,height:height,mipmapped:false)
        descriptor.storageMode = .shared
        guard let plate = device.makeTexture(descriptor:descriptor) else { throw RenderError.metal }
        plate.replace(region:MTLRegionMake2D(0,0,width,height),mipmapLevel:0,withBytes:raw,bytesPerRow:width*4)
        return plate
    }
}
