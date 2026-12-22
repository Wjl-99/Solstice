import Foundation

// Times in the finished performance are seconds. The notation below uses quarter notes.
struct PianoScore {
    struct Note {
        let key, velocity: Int
        let start, duration: Double
    }
    let notes: [Note]
    let pedal: [Range<Double>]
    let length: Double

    init(_ track: ClassicalTrack) {
        var events = [Note]()
        var pedals = [Range<Double>]()
        let beat = 60 / track.info.bpm
        // A shared, monotonic tempo curve keeps the hands together through rubato.
        func time(_ q: Double) -> Double {
            beat * (q + 0.072*sin(q*0.68) - 0.032*sin(q*1.53))
        }
        func note(_ q: Double, _ pitch: Int, _ duration: Double, _ strength: Int = 62) {
            let dynamic = 4*sin(q*0.49) + 2*cos(q*1.81)
            events.append(Note(key:pitch,velocity:strength + Int(dynamic.rounded()),
                               start:time(q),duration:time(q+duration*0.94)-time(q)))
        }
        func chord(_ q:Double,_ keys:[Int],_ duration:Double,_ force:Int = 40) {
            for (i,p) in keys.enumerated() { note(q+Double(i)*0.014,p,duration,force) }
        }
        func line(_ q:Double,_ notes:[(Int,Double)],_ force:Int = 62) {
            var start = q
            for (key,duration) in notes {
                if key > 0 { note(start,key,duration,force) }
                start += duration
            }
        }
        func pedalDown(_ q:Double,_ duration:Double) {
            pedals.append(time(q+0.03)..<time(q+duration-0.06))
        }
        let end: Double
        switch track {
        case .gymnopedie:
            // Gmaj7 / Dmaj7. A single sustained F-sharp spans four measures.
            for bar in 0..<16 {
                let q = Double(bar*3), g = bar.isMultiple(of:2)
                note(q,g ? 43 : 38,2.94,43)
                // Keep the long melody note sounding when the left hand shares F#4.
                let inner = g ? [59,62] : [57,61]
                chord(q+1,(8...11).contains(bar) ? inner : inner+[66],1.91,37)
                pedalDown(q,3)
            }
            for start in [13.0,37] {
                line(start,[(78,1),(81,1),(79,1),(78,1),(73,1),(71,1),(73,1),(74,1),(69,3)],59)
            }
            note(24,66,11.9,55)
            for (i,bass) in [42,35,40,40,38].enumerated() {
                let q = 48+Double(i*3)
                let harmony = [[57,61,66],[59,62,66],[55,59,62],[55,59,62],[54,57,62]][i]
                note(q,bass,2.9,43)
                chord(q+1,harmony,1.86,37)
                pedalDown(q,3)
            }
            line(48,[(73,3),(78,3),(64,8.8)],56)
            end = 64
        case .gnossienne:
            for bar in 0..<9 {
                let q = Double(bar*4)
                let keys = bar == 6 ? [51,55,60] : [56,60,65]
                note(q,bar == 6 ? 48 : 41,3.9,44)
                chord(q+1,keys,1.85)
                chord(q+3,keys,0.84,35)
                pedalDown(q,4)
            }
            for q in [1.0,9,17] { line(q,[(72,0.5),(75,0.5),(74,1),(72,1)]) }
            for (q,grace,key) in [(4.0,72,71),(6,72,71),(12,76,77),(14,76,77),
                                  (20,72,71),(22,68,67),(24,65,67),(25,65,67),(28,68,67),(29,67,65)] {
                note(q,grace,0.115,45)
                note(q+0.105,key,q == 29 ? 6.7 : q == 25 ? 2.5 : (q == 24 || q == 28 ? 0.83 : 1.8))
            }
            end = 37
        case .liebestraum:
            note(0,51,1,54)
            // A cantabile middle voice under the higher broken chords in A-flat.
            let figures = [
                [44,63,68,72,68,63],[44,63,68,72,68,63],
                [43,64,70,72,70,64],[43,64,70,72,70,64],
                [41,63,69,72,69,63],[41,63,69,72,69,63],
                [34,62,68,72,68,62],[34,62,68,72,68,62],
                [39,61,63,72,63,61],[51,61,63,67,63,61],
                [44,60,63,68,63,60],[32,56,60,68,60,56],
                [44,63,68,72,68,63],[44,63,68,72,68,63]
            ]
            for (i,pattern) in figures.enumerated() {
                let q = 1+Double(i*3)
                if i%2 == 0 || i == 11 { note(q,pattern[0],2.95,42) }
                for k in 1...5 { note(q+Double(k)*0.5,pattern[k],0.57,k == 3 ? 39 : 35) }
                pedalDown(q,3)
            }
            line(1,[(60,3),(60,3),(60,3),(60,2),(60,1),(60,2),(60,1),(61,2),(60,1),
                    (60,3),(53,3),(54,1),(56,1),(58,1),(60,2),(58,1),(56,5),(56,1),(60,3),(60,3)],65)
            end = 44
        case .nocturne:
            // 12/8, each bass gesture carries two lightly voiced upper chords.
            let waltz = [
                [39,55,63,58,63,67],[51,56,62,59,62,68],[39,55,63,58,63,67],[38,55,63,58,63,67],
                [36,55,64,58,64,67],[48,55,64,60,64,70],[41,53,61,58,61,64],[41,53,60,56,60,65],
                [46,53,62,58,62,68],[47,55,65,62,65,67],[48,55,63,60,63,67],[45,54,63,60,63,66],
                [46,53,63,58,63,68],[34,53,62,58,68],[39,55,63,58,63,67],[51,55,63,58,63,67]
            ]
            for pass in [0.0,24] {
                note(pass,70,0.45,53)
                for (i,c) in waltz.enumerated() {
                    let q = pass+0.5+Double(i)*1.5
                    note(q,c[0],0.45,41)
                    chord(q+0.5,Array(c[1...2]),0.39,36)
                    chord(q+1,Array(c[3...]),0.42,34)
                    pedalDown(q,1.5)
                }
                let q = pass+0.5
                if pass == 0 { line(q,[(79,2),(77,0.5),(79,0.5),(77,1.5),(75,1)]) }
                else { line(q,[(79,1.5),(77,0.25),(79,0.25),(77,0.25),(76,0.25),(77,0.25),(79,0.25),(77,0.5),(75,2)]) }
                line(q+5.5,[(70,0.5),(79,1),(72,0.5),(84,1),(79,0.5),(82,1.5),(80,1),(79,0.5),
                            (77,1.5),(79,1),(74,0.5),(75,1.5),(72,1.5),(70,0.5),(86,0.5),(84,0.5),
                            (82,0.25),(80,0.25),(79,0.25),(80,0.25),(72,0.25),(74,0.25),(75,1.5)])
            }
            end = 49.5
        case .clair:
            // Parallel thirds and the quiet lower voices of the 9/8 opening.
            let pairs = [
                [[65,68],[77,80],[73,77]], [[73,77],[72,75],[73,77],[72,75]],
                [[72,75],[70,73],[72,75],[73],[77],[73]], [[73],[68,72],[70,73],[68,72]]
            ]
            for (i,keys) in [[65,68],[66,69],[65,68],[63,66]].enumerated() {
                let q = Double(i)*4.5
                pedalDown(q,4.5)
                if i > 0 { chord(q,keys,4.4,41) }
                let lengths = [[0.5,2,1.5],[0.5,0.5,0.5,3],[0.5,0.5,0.5,0.75,1.5,0.75],[0.5,0.5,0.5,3]][i]
                var cursor = q+(i == 0 ? 0.5 : 0)
                if i == 2 { note(q+1.5,70,2.95,42) }
                for (j,keys) in pairs[i].enumerated() {
                    chord(cursor,keys,lengths[j],i == 0 && j == 0 ? 40 : 54)
                    cursor += lengths[j]
                }
            }
            let phrases = [[72,70,72,70,75,70,68,70,68],[68,66,68,66,65],
                           [65,65,66,65,70,65,63,65,63],[63,61,63,61,60]]
            let left = [[61,63,66],[58,61,63],[56,58,61],[53,56,58]]
            for (i,keys) in phrases.enumerated() {
                let q = 18+Double(i)*4.5
                chord(q,left[i],2.96,40)
                chord(q+3,[left[i][0]-1,left[i][1],left[i][2]],1.43,36)
                pedalDown(q,3)
                pedalDown(q+3,1.5)
                line(q,keys.enumerated().map { ($1,keys.count == 5 && $0 >= 3 ? 1.5 : 0.5) },53)
            }
            end = 36.4
        case .morning:
            for pass in [0.0,12] {
                let shift = pass == 0 ? 0 : 4
                let theme = [71,68,66,64,66,68,71,68,66,64,66,68,71,73,71,68,73,71,68,66,64]
                line(pass,theme.enumerated().map { ($1+shift, $0 == 20 ? 2 : 0.5) },58)
                for i in 0..<4 {
                    let q = pass+Double(i*3)
                    let tonic = i != 2
                    note(q,(tonic ? 40 : 35)+shift,2.8,42)
                    chord(q+0.5,(tonic ? [52,56,59] : [51,54,59]).map { $0+shift },2.3)
                    pedalDown(q,3)
                }
            }
            end = 25
        case .traumerei:
            let phrase = [(65,2.5),(64,0.5),(65,0.5),(69,0.5)]
            note(0,60,1,52)
            line(1,phrase+[(72,0.5),(77,0.5),(77,2),(76,0.5),(74,0.5),(72,0.5),(77,0.5),(67,0.5),
                          (69,0.5),(70,0.5),(74,0.5),(65,0.5),(67,0.5),(69,0.5),(72,0.5),(67,2),(60,1)])
            line(17,phrase+[(72,0.5),(81,0.5),(81,1.5),(79,0.5),(77,0.5),(76,0.5),
                            (77,0.5),(81,0.5),(74,0.5),(77,0.5),(76,1.5),(75,0.5),(74,1),(76,1),(72,1.6)])
            for (i,keys) in [[41,48,57,60],[46,53,58,62],[45,53,60,65],[41,48,57,60],
                             [41,48,57,60],[45,49,57,64],[50,57,62,65],[43,50,59,65]].enumerated() {
                let q = 1+Double(i*4)
                note(q,keys[0],3.85,44)
                chord(q+1,Array(keys.dropFirst()),2.8)
                pedalDown(q,4)
            }
            chord(33,[48,55,60,64],2,43)
            pedalDown(33,2)
            end = 35.4
        case .silentNight:
            // Tender 6/8 lullaby in C major with warm rocking arpeggios.
            let chords: [(Int, [Int])] = [
                (48, [55, 60, 64]), (48, [55, 60, 64]),
                (48, [55, 60, 64]), (48, [55, 60, 64]),
                (43, [53, 59, 62]), (43, [53, 59, 62]),
                (48, [55, 60, 64]), (48, [55, 60, 64]),
                (41, [53, 57, 60]), (41, [53, 57, 60]),
                (48, [55, 60, 64]), (48, [55, 60, 64]),
                (43, [53, 59, 62]), (43, [53, 59, 62]),
                (48, [55, 60, 64]), (48, [55, 60, 64]),
                (48, [55, 60, 64]), (43, [53, 59, 62]),
                (48, [55, 60, 64])
            ]
            for (bar, (bass, upper)) in chords.enumerated() {
                let q = Double(bar * 3)
                note(q, bass, 2.85, 40)
                note(q + 0.5, upper[0], 1.2, 34)
                note(q + 1.0, upper[1], 1.2, 36)
                note(q + 1.5, upper[2], 1.35, 38)
                note(q + 2.25, upper[1], 0.65, 33)
                pedalDown(q, 3.0)
            }
            line(0, [
                (67, 1.5), (69, 0.5), (67, 1.0), (64, 3.0),
                (67, 1.5), (69, 0.5), (67, 1.0), (64, 3.0),
                (74, 2.0), (74, 1.0), (71, 3.0),
                (72, 2.0), (72, 1.0), (67, 3.0),
                (69, 2.0), (69, 1.0), (72, 1.5), (71, 0.5), (69, 1.0),
                (67, 1.5), (69, 0.5), (67, 1.0), (64, 3.0),
                (74, 2.0), (74, 1.0), (77, 1.5), (74, 0.5), (71, 1.0),
                (72, 3.0), (76, 3.0),
                (72, 1.5), (67, 0.5), (64, 1.0), (67, 1.5), (65, 0.5), (62, 1.0),
                (60, 2.8)
            ], 57)
            end = 58.2
        case .odeToJoy:
            // Warm, unhurried piano transcription of Beethoven's theme in D major.
            let leftBars: [(Int, [Int])] = [
                (38, [50, 54, 57]), (45, [52, 55, 57]),
                (47, [54, 57, 62]), (43, [50, 55, 59]),
                (38, [50, 54, 57]), (45, [52, 55, 61]),
                (45, [52, 57, 61]), (45, [52, 55, 61]),
                (38, [50, 54, 57]), (45, [52, 55, 57]),
                (47, [54, 57, 62]), (43, [50, 55, 59]),
                (38, [50, 54, 57]), (43, [50, 55, 59]),
                (45, [52, 55, 61]), (38, [50, 54, 57])
            ]
            for (i, (bass, upper)) in leftBars.enumerated() {
                let q = Double(i * 2)
                note(q, bass, 1.88, 42)
                note(q + 0.5, upper[0], 0.9, 35)
                note(q + 1.0, upper[1], 0.9, 38)
                note(q + 1.5, upper[2], 0.45, 34)
                pedalDown(q, 2.0)
            }
            line(0, [
                (66, 1), (66, 1), (67, 1), (69, 1),
                (69, 1), (67, 1), (66, 1), (64, 1),
                (62, 1), (62, 1), (64, 1), (66, 1),
                (66, 1.5), (64, 0.5), (64, 2),
                (66, 1), (66, 1), (67, 1), (69, 1),
                (69, 1), (67, 1), (66, 1), (64, 1),
                (62, 1), (62, 1), (64, 1), (66, 1),
                (64, 1.5), (62, 0.5), (62, 1.8)
            ], 60)
            end = 33.4
        }
        notes = events.sorted { $0.start < $1.start }
        pedal = pedals
        length = time(end)
    }
}
