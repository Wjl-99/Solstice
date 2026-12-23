import AVFoundation

struct MusicRequest: Equatable {
    let track: ClassicalTrack
    let files: [Recording]
}

enum AudioOrigin: String {
    case collection = "Collection"
    case recording = "Custom Audio"
    case empty = "待导入"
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
    private(set) var origin: AudioOrigin = .empty
    private var normalization: Float = 1
    var volume: Float {
        get { engine.mainMixerNode.outputVolume }
        set { engine.mainMixerNode.outputVolume = newValue * normalization }
    }

    static func probe(_ url: URL) throws -> (AVAudioFile, Float) {
        let file = try AVAudioFile(forReading:url)
        let fmt = file.processingFormat
        guard file.length > 0, (1...2).contains(fmt.channelCount),
              let buffer = AVAudioPCMBuffer(pcmFormat:fmt,frameCapacity:8192)
        else { throw SoundError.invalidAudio }
        // Sample the whole performance, ignoring silent lead-ins. Leave headroom for overlap.
        var peak:Float = 0, power:Float = 0, count:Float = 0
        for i in 0..<12 {
            file.framePosition = file.length * Int64(i) / 12
            try file.read(into:buffer)
            guard buffer.frameLength > 0, let data = buffer.floatChannelData else {
                if i == 0 { throw SoundError.invalidAudio }
                break
            }
            for channel in 0..<Int(fmt.channelCount) {
                var energy: Float = 0
                for j in 0..<Int(buffer.frameLength) {
                    let v = data[channel][j]
                    energy += v*v
                    peak = max(peak,abs(v))
                }
                let rms2 = energy/Float(buffer.frameLength)
                if rms2 > 0.00001 { power += rms2; count += 1 }
            }
        }
        file.framePosition = 0
        return (file,min(1,0.69/max(peak,0.001),0.092/sqrt(max(0.00001,power/max(1,count)))))
    }

    init(_ request: MusicRequest, offline: Bool = false) throws {
        for candidate in request.files {
            if let (file,level) = try? Self.probe(candidate.url) {
                origin = candidate.url.deletingLastPathComponent().lastPathComponent == "Collection" ? .collection : .recording
                recording = file
                normalization = level
                break
            }
        }
        guard let recording else { throw SoundError.invalidAudio }
        let node = AVAudioPlayerNode()
        player = node
        engine.attach(node)
        engine.connect(node,to:engine.mainMixerNode,format:recording.processingFormat)
        enqueueRecording()
        enqueueRecording()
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

enum SoundError: Error { case invalidAudio }
