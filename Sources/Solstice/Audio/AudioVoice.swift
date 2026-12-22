import AVFoundation

struct MusicRequest: Equatable {
    let track: ClassicalTrack
    let files: [Recording]
}

enum AudioOrigin: String {
    case recording = "Custom Audio"
    case sampler = "Built-in Piano"
    case synthesis = "Soft Piano"
}

protocol PlaybackVoice: AnyObject {
    var origin: AudioOrigin { get }
    var volume: Float { get set }
    func play() throws
    func pause()
}

final class AudioVoice: PlaybackVoice {
    private let engine = AVAudioEngine()
    private var player: AVAudioPlayerNode?
    private var recording: AVAudioFile?
    private(set) var origin: AudioOrigin = .sampler
    var volume: Float {
        get { engine.mainMixerNode.outputVolume }
        set { engine.mainMixerNode.outputVolume = newValue }
    }

    init(_ request: MusicRequest, bank: URL = PianoRenderer.bank, offline: Bool = false) throws {
        for candidate in request.files {
            guard let file = try? AVAudioFile(forReading:candidate.url), file.length > 0,
                  (1...2).contains(file.processingFormat.channelCount),
                  let probe = AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:1024)
            else { continue }
            do { try file.read(into:probe) } catch { continue }
            guard probe.frameLength > 0 else { continue }
            file.framePosition = 0
            recording = file
            break
        }

        var pianoLoop: AVAudioPCMBuffer?
        let input: AVAudioNode
        let format: AVAudioFormat
        if let recording {
            let node = AVAudioPlayerNode()
            player = node
            origin = .recording
            input = node
            format = recording.processingFormat
        } else {
            let score = PianoScore(request.track)
            if let loop = try? PianoRenderer.sample(score,bankURL:bank) {
                let node = AVAudioPlayerNode()
                player = node
                input = node
                format = loop.format
                pianoLoop = loop
            } else {
                origin = .synthesis
                (input,format) = try PianoRenderer.synthesis(score)
            }
        }
        engine.attach(input)
        if origin == .recording {
            engine.connect(input,to:engine.mainMixerNode,format:format)
            // Two queued passes keep streaming files gapless without loading an album into RAM.
            enqueueRecording()
            enqueueRecording()
        } else {
            let eq = AVAudioUnitEQ(numberOfBands:1)
            let band = eq.bands[0]
            band.filterType = .lowPass
            band.frequency = 4700
            band.bypass = false
            let hall = AVAudioUnitReverb()
            hall.loadFactoryPreset(.mediumHall)
            hall.wetDryMix = 15
            let stereo = AVAudioFormat(standardFormatWithSampleRate:format.sampleRate,channels:2)!
            let mixer = AVAudioMixerNode()
            for node in [mixer,eq,hall] as [AVAudioNode] { engine.attach(node) }
            engine.connect(input,to:mixer,format:format)
            engine.connect(mixer,to:eq,format:stereo)
            engine.connect(eq,to:hall,format:stereo)
            engine.connect(hall,to:engine.mainMixerNode,format:stereo)
            if let pianoLoop { player?.scheduleBuffer(pianoLoop,at:nil,options:.loops) }
        }
        volume = 0
        if offline {
            try engine.enableManualRenderingMode(.offline,
                format:AVAudioFormat(standardFormatWithSampleRate:44100,channels:2)!,maximumFrameCount:1024)
        }
        engine.prepare()
    }

    private func enqueueRecording() {
        guard let recording else { return }
        player?.scheduleFile(recording,at:nil,completionCallbackType:.dataRendered) { [weak self] _ in
            DispatchQueue.main.async { [weak self] in self?.enqueueRecording() }
        }
    }

    func play() throws {
        if !engine.isRunning { try engine.start() }
        if let player, !player.isPlaying { player.play() }
    }

    func pause() { engine.pause() }

    // Available only to explicitly offline instances.
    func offlinePeak() throws -> Float {
        guard engine.isInManualRenderingMode, let block = AVAudioPCMBuffer(
            pcmFormat:engine.manualRenderingFormat,frameCapacity:1024) else { throw SoundError.invalidAudio }
        volume = 1
        try play()
        defer { pause() }
        var peak:Float = 0
        for _ in 0..<60 {
            guard try engine.renderOffline(1024,to:block) == .success else { throw SoundError.invalidAudio }
            for i in 0..<Int(block.frameLength) { peak = max(peak,abs(block.floatChannelData![0][i])) }
        }
        return peak
    }
}
