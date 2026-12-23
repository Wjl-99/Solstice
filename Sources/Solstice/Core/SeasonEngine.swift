import Foundation

struct RGB: Equatable {
    let r, g, b: Double
    init(_ hex: Int) {
        r = Double(hex >> 16)/255
        g = Double(hex >> 8 & 255)/255
        b = Double(hex & 255)/255
    }
    init(_ r: Double, _ g: Double, _ b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }
    func mix(_ c: RGB, _ t: Double) -> RGB {
        RGB(r+(c.r-r)*t, g+(c.g-g)*t, b+(c.b-b)*t)
    }
}

struct SeasonEngine {
    static var local: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }
    // Month, day, title, sky, haze, foliage, ridge, leaf density, snow
    static let frames = [
        (2,10,"Late Winter",0xA7A8BC,0xF5EBE4,0x514F53,0x616274,0.0,0.67),
        (3,20,"Early Spring",0x99AFBF,0xF6E1D9,0x80917C,0x607677,0.24,0.08),
        (5,5,"High Spring",0x8FAFC4,0xFFF0D4,0x798451,0x526D63,0.84,0.0),
        (6,21,"Summer Solstice",0x719BB4,0xFFE6BE,0x305D50,0x305660,1.0,0.0),
        (8,8,"Late Summer",0x879BAF,0xF4C998,0x927443,0x615857,0.95,0.0),
        (9,23,"Autumn Equinox",0xA39690,0xFFDBB5,0xA45031,0x73534B,0.81,0.0),
        (11,7,"Late Autumn",0x858F99,0xE9CEB5,0x705347,0x514F53,0.15,0.04),
        (12,21,"Winter Solstice",0x748BA6,0xFBE3DF,0x424955,0x475D78,0.0,1.0)
    ]
    static let anchors = [40.0,78,124,171,219,265,310,354]

    static func position(_ date: Date, calendar c: Calendar = local) -> (day:Int, days:Int, time:Double) {
        let parts = c.dateComponents([.hour,.minute,.second,.nanosecond], from:date)
        let seconds = parts.hour! * 3600 + parts.minute! * 60 + parts.second!
        return (c.ordinality(of:.day,in:.year,for:date)!,
                c.range(of:.day,in:.year,for:date)!.count,
                (Double(seconds) + Double(parts.nanosecond!)*1e-9)/86400)
    }
}

struct AtmosphereState {
    var gallery: GallerySelection?
    let yearProgress, dayProgress: Double
    let name, phase: String
    enum Season: String, CaseIterable, Codable { case winter, spring, summer, autumn }
    let season: Season
    let specialDay: SpecialDay
    let leaves, snow, summer, autumn, spring: Double
    let daylight, sunrise, sunset, night, stars, lamps, gold: Double
    let sun, moon: CGPoint
    let sky, middle, haze, leaf, ridge: RGB

    /// Perceived luminance of the upper/mid sky backdrop (0 = deep night, 1 = bright daylight)
    /// used by desktop widgets to adapt smoothly between ivory-light and soft-ink foregrounds.
    var backdropLuminance: Double {
        func lum(_ c: RGB) -> Double { 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b }
        return lum(sky) * 0.45 + lum(middle) * 0.40 + lum(haze) * 0.15
    }

    var prefersLightForeground: Bool { backdropLuminance < 0.48 }

    init(
        _ date: Date,
        calendar c: Calendar = SeasonEngine.local,
        specialDay: SpecialDay? = nil,
        calendarEvents: [SpecialDayCalendarEvent] = [],
        useCalendarEvents: Bool = true,
        customDates: [CustomSpecialDate] = [],
        simulation: SpecialDaySimulation = .automatic
    ) {
        let p = SeasonEngine.position(date, calendar: c)
        // Stretch late February in leap years; keep the eight anchors on their calendar days.
        var d = Double(p.day - 1) + p.time
        if p.days == 366 && d > 58 { d -= min(1, (d - 58) / 2) }
        let resolvedSpecial = specialDay ?? SpecialDayEngine.resolve(
            date: date,
            calendar: c,
            calendarEvents: calendarEvents,
            useCalendarEvents: useCalendarEvents,
            customDates: customDates,
            simulation: simulation
        )
        self.init(yearProgress: d / 365, dayProgress: p.time, specialDay: resolvedSpecial)
    }

    init(yearProgress y: Double, dayProgress t: Double, specialDay: SpecialDay = .none) {
        self.specialDay = specialDay
        func smooth(_ a:Double,_ b:Double,_ x:Double) -> Double {
            let v = min(1,max(0,(x-a)/(b-a)))
            return v*v*(3-2*v)
        }
        let year = y-floor(y), day = t-floor(t)
        yearProgress = year
        dayProgress = day
        let d = year*365
        let points = SeasonEngine.anchors
        let i = points.lastIndex(where: { $0 <= d }) ?? 7
        let j = (i+1)%8
        let a = SeasonEngine.frames[i], b = SeasonEngine.frames[j]
        let u = (d-points[i]+(d < points[i] ? 365 : 0))/(points[j]-points[i]+(j == 0 ? 365 : 0))
        let k = smooth(0,1,u)
        name = u < 0.5 ? a.2 : b.2
        switch u < 0.5 ? i : j {
        case 1, 2: season = .spring
        case 3, 4: season = .summer
        case 5, 6: season = .autumn
        default: season = .winter
        }
        leaves = a.7+(b.7-a.7)*k
        snow = a.8+(b.8-a.8)*k
        let tau = Double.pi*2
        let declination = 0.4091*cos(tau*(year-171.5/365))
        summer = 0.5+0.5*cos(tau*(year-171.5/365))
        autumn = smooth(0.56,0.74,year)*(1-smooth(0.8,0.94,year))
        spring = smooth(0.1,0.23,year)*(1-smooth(0.34,0.47,year))
        // Solar hour angle at 48° N, local solar noon approximated by 12:00.
        daylight = 24/Double.pi*acos(-tan(48*Double.pi/180)*tan(declination))
        sunrise = 12-daylight/2
        sunset = 12+daylight/2
        let hour = day*24
        let above = daylight/2-abs(hour-12)
        night = 1-smooth(-1.28,0.62,above)
        stars = (1-smooth(-1.34,-0.18,above))*(0.75+0.25*max(snow,autumn))
        lamps = 1-smooth(-0.48,0.42,above)
        gold = (1-smooth(0.12,1.95,abs(above-0.34)))*(1-smooth(0.3,1.35,-above))
        phase = above < -1.16 ? "Night" : above < -0.28 ? "Blue Hour" :
            hour < 12 ? (above < 0.88 ? "Dawn" : hour < 10 ? "Morning" : "Midday") :
            (above < 1.65 ? "Golden Hour" : "Midday")
        // Project the arcs into the valley, where the visible horizon is the ridgeline.
        let angle = tau*(day-0.5)
        let horizon = cos(daylight*Double.pi/24)
        sun = CGPoint(x:0.5+0.332*sin(angle),y:0.512-0.268*(cos(angle)-horizon))
        moon = CGPoint(x:0.5-0.317*sin(angle),y:0.538+0.271*(cos(angle)-horizon))
        let warm = RGB(0xe99073).mix(RGB(0xffbb72),smooth(7,17,hour))
        let blue = (1-smooth(0.12,0.85,abs(above+0.68)))
        let top = RGB(a.3).mix(RGB(b.3),k)
        let fog = RGB(a.4).mix(RGB(b.4),k)
        sky = top.mix(RGB(0x526485),gold*0.52).mix(RGB(0x0c172f),night).mix(RGB(0x263e69),blue*0.65)
        middle = top.mix(fog,0.48).mix(RGB(0xd7978c),gold*0.54).mix(RGB(0x203654),night).mix(RGB(0x6278a1),blue*0.64)
        haze = fog.mix(warm,gold*0.83).mix(RGB(0x57647c),night).mix(RGB(0xffab98),blue*0.66)
        leaf = RGB(a.5).mix(RGB(b.5),k).mix(RGB(0x112039),night*0.90)
        ridge = RGB(a.6).mix(RGB(b.6),k).mix(RGB(0x172540),night*0.96)
    }
}
