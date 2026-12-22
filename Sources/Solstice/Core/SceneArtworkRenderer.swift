import CoreGraphics
import Metal

// This transparent plate is uploaded only when the lighting, season or canvas changes.
// Coordinates are measured in canvas heights so the chapel keeps its proportions.
struct SceneArtworkRenderer: SeasonWallpaperRenderer {
    func render(_ season: AtmosphereState, width:Int, height:Int) throws -> CGImage {
        try SceneCompositor.shared().snapshot(season,width:width,height:height)
    }

    func shore(_ s: AtmosphereState, width:Int, height:Int, device:MTLDevice) throws -> MTLTexture {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,
            bytesPerRow:width*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let raw = ctx.data else { throw RenderError.bitmap }
        let h = Double(height), aspect = Double(width)/h
        ctx.translateBy(x:0,y:h)
        ctx.scaleBy(x:h,y:-h)
        let ink = RGB(0x152731).mix(RGB(0x080f21),s.night)
        let snow = RGB(0xe4e7ea).mix(s.haze,0.32).mix(RGB(0x576888),s.night)
        let amber = RGB(0xffbf68)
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
        let chapel = 0.618*aspect
        for layer in 0..<3 {
            let z = Double(layer)
            let base = s.ridge.mix(s.leaf,0.39).mix(ink,0.31+z*0.19).mix(s.haze,0.33-0.11*z)
            let count = Int(aspect*(width < 1000 ? 240 : 780))
            for i in 0...count {
                let x = Double(i)/Double(count), px = x*aspect
                let edge = abs(x-0.56)*1.7
                let rise = edge*edge*(0.099-z*0.038)*(1+0.33*sin(22*x+z*4))
                let y = 0.660+z*0.006-rise-0.007*sin(26*x+z)-0.003*cos(65*x-z)
                let size = (0.004+random.next()*0.018)*(0.68+edge+z*0.16)
                let tone = base.mix(s.leaf,random.next()*0.28)
                fill(base)
                rect(px,y,aspect/Double(count)+0.002,0.68-y)
                if random.next() < 0.35 {
                    let hue = s.leaf.mix(RGB(0x893d36),random.next()*s.autumn*(1-s.night))
                    fill(tone.mix(hue,0.65*s.leaves).mix(snow,s.snow*0.39))
                    let r = size*(0.23+0.25*s.leaves)
                    ctx.fillEllipse(in:CGRect(x:px-r,y:y-r*1.5,width:2*r,height:2*r))
                } else {
                    fir(px,y+0.002,size,tone,5)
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
        fill(ground)
        shape([(chapel-0.14,0.675),(chapel-0.045,0.66),(chapel+0.05,0.662),(chapel+0.14,0.678)])
        for dx in [-0.085,-0.067,-0.048,0.071,0.085,0.103] {
            fir(chapel+dx,0.667,0.032+random.next()*0.052,ink.mix(s.leaf,0.25),10)
        }

        // Stone nave, slate roof, bell tower and lancet windows.
        ctx.saveGState()
        ctx.translateBy(x:chapel,y:0.666)
        let stone = RGB(0xe3d3b8).mix(s.haze,0.49).mix(ink,0.12).mix(RGB(0x364158),s.night)
        let roof = RGB(0x67453e).mix(ink,0.38+s.night*0.62).mix(snow,s.snow*0.84)
        fill(stone)
        rect(-0.027,-0.031,0.078,0.031)
        fill(stone.mix(ink,0.35))
        shape([(0.029,0),(0.029,-0.029),(0.041,-0.047),(0.053,-0.029),(0.053,0)])
        fill(roof)
        shape([(-0.033,-0.027),(-0.021,-0.048),(0.042,-0.048),(0.029,-0.027)])
        fill(stone)
        rect(-0.024,-0.062,0.019,0.062)
        fill(stone.mix(ink,0.38))
        rect(-0.01,-0.062,0.006,0.062)
        fill(ink)
        shape([(-0.027,-0.061),(-0.0145,-0.102),(-0.001,-0.061)])
        fill(ink.mix(s.haze,0.32))
        shape([(-0.027,-0.061),(-0.0145,-0.102),(-0.012,-0.061)])
        fill(ink)
        rect(-0.015,-0.112,0.001,0.014)
        rect(-0.018,-0.108,0.007,0.001)
        for _ in 0..<250 {
            fill(ink,random.next()*0.15)
            rect(-0.026+random.next()*0.076,-0.026+random.next()*0.024,0.002,0.0008)
        }
        for x in [-0.018,0.003,0.013,0.023,0.04] {
            let y = x < 0 ? -0.051 : -0.016
            fill(ink)
            rect(x-0.0026,y-0.006,0.0052,0.012)
            let windowGlow = s.specialDay.kind == .anniversary ? max(s.lamps, s.gold * 0.72) : s.lamps
            fill(amber, windowGlow)
            rect(x-0.0018,y-0.005,0.0036,0.01)
        }
        fill(ink)
        rect(-0.021,-0.015,0.008,0.015)

        // Special-day restrained architectural accents on the lakeside chapel.
        switch s.specialDay.kind {
        case .christmas:
            let garland = RGB(0x234232).mix(ink, s.night * 0.55)
            // Subtle evergreen wreath above the chapel door.
            fill(garland, 0.92)
            ctx.fillEllipse(in: CGRect(x: -0.0202, y: -0.0125, width: 0.0064, height: 0.0064))
            fill(ink, 0.85)
            ctx.fillEllipse(in: CGRect(x: -0.0188, y: -0.0111, width: 0.0036, height: 0.0036))
            fill(RGB(0xa63c38).mix(amber, 0.25), 0.9)
            ctx.fillEllipse(in: CGRect(x: -0.0177, y: -0.0126, width: 0.0014, height: 0.0014))

            // Fine warm-gold fairy lights draped gently along the nave eaves and bell-tower ledge.
            let bulbGlow = max(0.32, s.lamps)
            let warmGold = RGB(0xffe19c)
            let softHalo = RGB(0xffb54c)
            for idx in 0..<11 {
                let u = Double(idx) / 10.0
                let bx = -0.031 + u * 0.060
                let sag = 0.0028 * sin(u * Double.pi * 2.0).magnitude
                let by = -0.0268 + sag
                fill(softHalo, bulbGlow * 0.34)
                ctx.fillEllipse(in: CGRect(x: bx - 0.0024, y: by - 0.0024, width: 0.0048, height: 0.0048))
                fill(warmGold, min(1.0, bulbGlow * 0.95))
                ctx.fillEllipse(in: CGRect(x: bx - 0.00085, y: by - 0.00085, width: 0.0017, height: 0.0017))
            }
            for idx in 0..<5 {
                let u = Double(idx) / 4.0
                let bx = -0.025 + u * 0.022
                let by = -0.0605 + 0.0014 * sin(u * Double.pi)
                fill(softHalo, bulbGlow * 0.30)
                ctx.fillEllipse(in: CGRect(x: bx - 0.0020, y: by - 0.0020, width: 0.0040, height: 0.0040))
                fill(warmGold, min(1.0, bulbGlow * 0.92))
                ctx.fillEllipse(in: CGRect(x: bx - 0.00075, y: by - 0.00075, width: 0.0015, height: 0.0015))
            }
        case .newYear:
            let champagne = RGB(0xf7e3b2)
            let glow = max(0.28, s.lamps)
            for bx in [-0.0235, -0.0105, 0.041] {
                let by = bx > 0 ? -0.0475 : -0.011
                fill(champagne, glow * 0.32)
                ctx.fillEllipse(in: CGRect(x: bx - 0.0026, y: by - 0.0026, width: 0.0052, height: 0.0052))
                fill(RGB(0xfff4d6), glow * 0.92)
                ctx.fillEllipse(in: CGRect(x: bx - 0.0009, y: by - 0.0009, width: 0.0018, height: 0.0018))
            }
        case .anniversary:
            let lanternGlow = max(0.35, max(s.lamps, s.gold * 0.8))
            for bx in [-0.036, -0.010, 0.056] {
                let by = -0.004
                fill(RGB(0xffa43b), lanternGlow * 0.34)
                ctx.fillEllipse(in: CGRect(x: bx - 0.0032, y: by - 0.0032, width: 0.0064, height: 0.0064))
                fill(RGB(0xffe2a3), lanternGlow * 0.94)
                ctx.fillEllipse(in: CGRect(x: bx - 0.0011, y: by - 0.0011, width: 0.0022, height: 0.0022))
            }
        default:
            break
        }
        ctx.restoreGState()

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
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,
            width:width,height:height,mipmapped:false)
        descriptor.storageMode = .shared
        guard let plate = device.makeTexture(descriptor:descriptor) else { throw RenderError.metal }
        plate.replace(region:MTLRegionMake2D(0,0,width,height),mipmapLevel:0,withBytes:raw,bytesPerRow:width*4)
        return plate
    }
}
