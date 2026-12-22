import AVFoundation
import AudioToolbox

enum SoundError: Error { case invalidAudio, silentPiano }

enum PianoRenderer {
    static let bank = URL(fileURLWithPath:"/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")
    static let rate = 32000.0
    private struct Command {
        let frame: Int
        let note: Int?
        let value: UInt8
    }

    // The system DLS loader shares resources across sampler instances. Never load
    // or tear down a bank while another performance is being rendered.
    private static let samplerLock = NSLock()

    static func sample(_ score:PianoScore, bankURL:URL = bank) throws -> AVAudioPCMBuffer {
        try samplerLock.withLock {
            try Task.checkCancellation()
            return try render(score,bankURL:bankURL)
        }
    }

    // Render one dry loop on a worker thread. Splitting at each event boundary gives
    // sample-accurate pedal and note timing even when the menu or GPU is busy.
    private static func render(_ score:PianoScore, bankURL:URL) throws -> AVAudioPCMBuffer {
        guard FileManager.default.isReadableFile(atPath:bankURL.path) else { throw SoundError.invalidAudio }
        let engine = AVAudioEngine()
        let sampler = AVAudioUnitSampler()
        engine.attach(sampler)
        try sampler.loadSoundBankInstrument(at:bankURL,program:0,
            bankMSB:UInt8(kAUSampler_DefaultMelodicBankMSB),bankLSB:UInt8(kAUSampler_DefaultBankLSB))
        let format = AVAudioFormat(standardFormatWithSampleRate:rate,channels:2)!
        engine.connect(sampler,to:engine.mainMixerNode,format:format)
        try engine.enableManualRenderingMode(.offline,format:format,maximumFrameCount:2048)
        try engine.start()
        defer { engine.stop() }
        let count = Int(score.length*rate)
        guard let block = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:2048),
              let result = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(count))
        else { throw SoundError.invalidAudio }
        result.frameLength = result.frameCapacity
        var events = [Command]()
        for p in score.pedal {
            events.append(Command(frame:Int(p.lowerBound*rate),note:nil,value:100))
            events.append(Command(frame:Int(p.upperBound*rate),note:nil,value:0))
        }
        for n in score.notes {
            events.append(Command(frame:Int(n.start*rate),note:n.key,value:UInt8(clamping:n.velocity)))
            events.append(Command(frame:Int((n.start+n.duration)*rate),note:n.key,value:0))
        }
        events.sort { $0.frame < $1.frame }
        events.append(Command(frame:count,note:nil,value:0))
        var offset = 0
        for e in events {
            try Task.checkCancellation()
            while offset < min(count,e.frame) {
                let frames = AVAudioFrameCount(min(2048,e.frame-offset))
                guard try engine.renderOffline(frames,to:block) == .success, block.frameLength > 0
                else { throw SoundError.invalidAudio }
                for channel in 0..<2 {
                    result.floatChannelData![channel].advanced(by:offset)
                        .update(from:block.floatChannelData![channel],count:Int(block.frameLength))
                }
                offset += Int(block.frameLength)
            }
            if let note = e.note {
                let key = UInt8(clamping:note)
                if e.value == 0 { sampler.stopNote(key,onChannel:0) }
                else { sampler.startNote(key,withVelocity:e.value,onChannel:0) }
            } else { sampler.sendController(64,withValue:e.value,onChannel:0) }
        }
        var peak:Float = 0
        for ch in 0..<2 {
            let pcm = result.floatChannelData![ch]
            for i in 0..<count {
                pcm[i] *= min(1,Float(count-1-i)/Float(rate*0.26))
                peak = max(peak,abs(pcm[i]))
            }
        }
        guard peak.isFinite, peak > 0.0001 else { throw SoundError.silentPiano }
        let gain = min(8,0.58/peak)
        for ch in 0..<2 {
            let pcm = result.floatChannelData![ch]
            for i in 0..<count { pcm[i] *= gain }
        }
        return result
    }

    // Precompute hammer, slightly detuned strings, partials and damper release.
    // The real-time source callback only copies samples; it never allocates or locks.
    static func synthesis(_ score:PianoScore) throws -> (AVAudioSourceNode, AVAudioFormat) {
        let format = AVAudioFormat(standardFormatWithSampleRate:rate,channels:1)!
        let count = Int(score.length*rate)
        var samples = Array(repeating:Float.zero,count:count)
        for n in score.notes {
            try Task.checkCancellation()
            let frequency = 440*pow(2,Double(n.key-69)/12)
            let off = n.start+n.duration
            let release = (score.pedal.first { $0.contains(off) }?.upperBound ?? off)-n.start
            let first = Int(n.start*rate)
            let limit = min(count-first,Int((release+0.85)*rate))
            guard limit > 0 else { continue }
            let velocity = Float(n.velocity)/64
            let step = Float(frequency * 2 * Double.pi / rate)
            for i in 0..<limit {
                let t = Float(i)/Float(rate), p = Float(i)*step
                let decay = expf(-t*(0.61+Float(frequency)*0.0007))
                let body = 0.71*sinf(p)+0.29*sinf(p*1.0011)
                let harmonics = 0.31*sinf(p*2.0006)+0.13*sinf(p*3.002)+0.055*sinf(p*4.006)
                let envelope = min(1,t*110)*decay*expf(-max(0,t-Float(release))*8)
                samples[first+i] += 0.145*velocity*envelope*(body+harmonics*decay*velocity)
            }
        }
        for i in 0..<count {
            samples[i] = tanhf(samples[i])*min(1,Float(count-1-i)/Float(rate*0.26))
        }
        let loop = samples
        var cursor = 0
        let source = AVAudioSourceNode(format:format) { _,_,frames,list in
            for buffer in UnsafeMutableAudioBufferListPointer(list) {
                guard let out = buffer.mData?.assumingMemoryBound(to:Float.self) else { continue }
                for i in 0..<Int(frames) { out[i] = loop[(cursor+i)%count] }
            }
            cursor = (cursor+Int(frames))%count
            return noErr
        }
        return (source,format)
    }
}
