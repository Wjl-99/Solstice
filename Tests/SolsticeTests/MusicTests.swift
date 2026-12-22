import Foundation
import AVFoundation
import Testing
@testable import Solstice

struct MusicTests {
    @Test func selection() {
        func pick(_ month:Int,_ day:Int,_ hour:Int) -> ClassicalTrack {
            MusicSelectionEngine.track(for:AtmosphereState(date(2026,month,day,hour)))
        }
        #expect(pick(12,22,22) == .gymnopedie)
        #expect(pick(12,22,17) == .gymnopedie)
        #expect(pick(12,22,12) == .gnossienne)
        #expect(pick(12,22,15) == .gnossienne)
        #expect(pick(6,21,19) == .liebestraum)
        #expect(pick(9,23,17) == .liebestraum)
        #expect(pick(4,10,23) == .nocturne)
        #expect(pick(10,5,22) == .nocturne)
        #expect(pick(7,8,23) == .clair)
        #expect(pick(4,10,10) == .morning)
        #expect(pick(7,8,12) == .traumerei)
        #expect(pick(10,5,14) == .traumerei)
    }

    @Test func notation() {
        for track in ClassicalTrack.allCases {
            let score = PianoScore(track)
            #expect(!score.pedal.isEmpty && !score.notes.isEmpty)
            #expect(score.notes.allSatisfy {
                (21...108).contains($0.key) && (1...127).contains($0.velocity) &&
                $0.start >= 0 && $0.duration > 0 && $0.start+$0.duration <= score.length
            }, "\(track)")
            #expect(score.pedal.allSatisfy { $0.lowerBound >= 0 && $0.upperBound < score.length })
            #expect(Set(score.notes.map(\.velocity)).count > 5)
        }
    }

    @Test func samplerOffline() throws {
        guard FileManager.default.isReadableFile(atPath:PianoRenderer.bank.path) else { return }
        for track in ClassicalTrack.allCases {
            let pcm = try PianoRenderer.sample(PianoScore(track))
            let samples = UnsafeBufferPointer(start:pcm.floatChannelData![0],count:Int(pcm.frameLength))
            let peak = samples.reduce(Float.zero) { max($0,abs($1)) }
            #expect(peak > 0.01 && peak <= 0.6)
            #expect(samples.allSatisfy { $0.isFinite })
        }
    }
}

extension MusicTests {
    @Test func playbackGraphsOffline() throws {
        let request = MusicRequest(track:.gymnopedie,files:[])
        let piano = try AudioVoice(request,offline:true)
        let peak = try piano.offlinePeak()
        #expect(peak > 0.001 && peak < 1)
        let soft = try AudioVoice(request,bank:URL(fileURLWithPath:"/nonexistent/solstice.dls"),offline:true)
        #expect(soft.origin == .synthesis)
        let softPeak = try soft.offlinePeak()
        #expect(softPeak > 0.001 && softPeak < 1)
    }
}

private final class SilentVoice: PlaybackVoice {
    var origin: AudioOrigin = .sampler
    var volume: Float = 0
    var plays = 0
    var pauses = 0
    func play() { plays += 1 }
    func pause() { pauses += 1 }
}

extension MusicTests {
    @Test func recordingPreferenceAndRecovery() throws {
        let folder = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
        let library = MusicLibrary(folder:folder)
        defer { try? FileManager.default.removeItem(at:folder) }
        try library.prepare()
        let guide = try String(contentsOf:folder.appendingPathComponent("README.txt"),encoding:.utf8)
        #expect(ClassicalTrack.allCases.allSatisfy { guide.contains($0.slug) })
        let song = ClassicalTrack.gymnopedie
        #expect(library.recordings(for:song).isEmpty)
        let bad = folder.appendingPathComponent(song.slug+".MP3")
        try Data([1,2,3]).write(to:bad)
        #expect(library.recordings(for:song).first?.url.lastPathComponent == bad.lastPathComponent)
        let wave = folder.appendingPathComponent(song.slug+".wav")
        try makeWave(wave)
        let files = library.recordings(for:song)
        #expect(files.map(\.url.lastPathComponent) == [bad.lastPathComponent,wave.lastPathComponent])
        let recording = try AudioVoice(MusicRequest(track:song,files:files),offline:true)
        #expect(recording.origin == .recording)
        let peak = try recording.offlinePeak()
        #expect(peak > 0.01)
        try FileManager.default.removeItem(at:wave)
        let fallback = try AudioVoice(MusicRequest(track:song,files:library.recordings(for:song)),offline:true)
        #expect(fallback.origin != .recording)
        try FileManager.default.removeItem(at:bad)
        #expect(library.recordings(for:song).isEmpty)
    }

    private func makeWave(_ url:URL) throws {
        let format = AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
        let file = try AVAudioFile(forWriting:url,settings:format.settings)
        let buffer = AVAudioPCMBuffer(pcmFormat:format,frameCapacity:88200)!
        buffer.frameLength = buffer.frameCapacity
        for i in 0..<Int(buffer.frameLength) { buffer.floatChannelData![0][i] = 0.1*sinf(Float(i)*0.03) }
        try file.write(from:buffer)
    }

    @MainActor @Test func controlAndSuspension() async throws {
        let id = UUID().uuidString
        let suite = UserDefaults(suiteName:id)!
        defer { suite.removePersistentDomain(forName:id) }
        let voice = SilentVoice()
        let library = MusicLibrary(folder:FileManager.default.temporaryDirectory.appendingPathComponent(id))
        let control = AudioPlaybackEngine(defaults:suite,library:library,
            timing:MusicTiming(fade:0.04,silence:0.04,debounce:0.075,pause:0.02),
            clock:{date(2026,12,22,22)},factory:{ _ in voice })
        control.start(pinned:nil,suspended:false)
        #expect(control.volume == 0.35 && !control.enabled)
        control.setVolume(-1)
        #expect(control.volume == 0)
        control.setVolume(4)
        #expect(control.volume == 1)
        control.setVolume(0.46)
        control.setEnabled(true)
        try await Task.sleep(for:.milliseconds(160))
        #expect(voice.plays == 1 && voice.volume > 0)
        control.toggleMute()
        #expect(voice.volume == 0 && control.volume == 0.46)
        let restored = AudioPlaybackEngine(defaults:suite)
        #expect(restored.enabled && restored.muted && restored.volume == 0.46)
        control.toggleMute()
        #expect(voice.volume > 0 && control.volume == 0.46)
        var power = PowerGuard()
        power.asleep = true
        control.setSuspended(power.audioPaused)
        try await Task.sleep(for:.milliseconds(100))
        #expect(voice.pauses == 1 && voice.volume == 0 && control.enabled)
        power.locked = true
        power.asleep = false
        control.setSuspended(power.audioPaused)
        #expect(control.suspended)
        power.locked = false
        control.setSuspended(power.audioPaused)
        try await Task.sleep(for:.milliseconds(150))
        #expect(voice.plays == 2 && voice.volume > 0)
        control.preview(date(2026,6,21,19))
        control.preview(date(2026,5,1,22))
        control.preview(date(2026,7,9,22))
        try await Task.sleep(for:.milliseconds(35))
        #expect(voice.plays == 2 && control.track == .gymnopedie)
        try await Task.sleep(for:.milliseconds(300))
        #expect(voice.plays == 3 && control.track == .clair)
        control.preview(nil)
        try await Task.sleep(for:.milliseconds(230))
        #expect(control.track == .gymnopedie && voice.plays == 4)
        control.setEnabled(false)
        control.setSuspended(true)
        control.setSuspended(false)
        try await Task.sleep(for:.milliseconds(100))
        #expect(voice.plays == 4 && voice.volume == 0 && !control.enabled)
    }
}
