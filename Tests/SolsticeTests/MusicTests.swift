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
        #expect(pick(4,10,10) == .arabesque)
        #expect(pick(7,8,12) == .traumerei)
        #expect(pick(10,5,14) == .traumerei)
    }

}

private final class SilentVoice: PlaybackVoice {
    var origin: AudioOrigin = .recording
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
        #expect(throws: SoundError.self) {
            try AudioVoice(MusicRequest(track:song,files:library.recordings(for:song)),offline:true)
        }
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
        try library.prepare()
        defer { try? FileManager.default.removeItem(at:library.folder) }
        for song in ClassicalTrack.allCases { try Data([1]).write(to:library.folder.appendingPathComponent(song.slug+".mp3")) }
        let control = AudioPlaybackEngine(defaults:suite,library:library,
            timing:MusicTiming(fade:0.04,debounce:0.075,pause:0.02),
            clock:{date(2026,12,22,22)},factory:{ _ in voice })
        control.start(pinned:nil,suspended:false)
        #expect(control.volume == 0.35 && !control.enabled)
        control.setVolume(-1)
        #expect(control.volume == 0)
        control.setVolume(4)
        #expect(control.volume == 1)
        control.setVolume(0.46)
        control.setEnabled(true)
        for _ in 0..<100 where voice.volume == 0 { try await Task.sleep(for:.milliseconds(15)) }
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

extension MusicTests {
    @Test func importsAndCatalog() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:dir) }
        let lib = MusicLibrary(folder:dir)
        try lib.prepare()
        let song = ClassicalTrack.gymnopedie
        for ext in ["mp3","m4a","wav","flac","aiff"] {
            try Data([1,2]).write(to:dir.appendingPathComponent(song.slug+"."+ext))
        }
        #expect(lib.recordings(for:song).count == 5)
        let source = dir.appendingPathComponent("test.wav")
        try makeWave(source)
        try lib.importFile(source,for:song)
        #expect(lib.recordings(for:song).first?.url.pathExtension == "wav")
        #expect(RealAudioCatalog.items.contains { $0.id == song.slug && $0.credit.contains("Alciatore") })
        let ids = Set(RealAudioCatalog.items.map(\.id))
        #expect(ids.contains("monet"))
        #expect(ClassicalTrack.allCases.filter { $0 != .odeToJoy }.allSatisfy { ids.contains($0.slug) })
        #expect(RealAudioCatalog.items.allSatisfy { ["mp3","jpg"].contains($0.url.pathExtension) })
    }

    @MainActor @Test func silenceAndOverlap() async throws {
        let id = UUID().uuidString
        let suite = UserDefaults(suiteName:id)!
        let lib = MusicLibrary(folder:FileManager.default.temporaryDirectory.appendingPathComponent(id))
        defer { suite.removePersistentDomain(forName:id); try? FileManager.default.removeItem(at:lib.folder) }
        try lib.prepare()
        let winter = SilentVoice(), summer = SilentVoice()
        let music = AudioPlaybackEngine(defaults:suite,library:lib,
            timing:MusicTiming(fade:0.35,debounce:0.01,pause:0.01),
            clock:{date(2026,12,22,22)},factory:{ $0.track == .gymnopedie ? winter : summer })
        music.start(pinned:nil,suspended:false)
        music.setVolume(1)
        music.setEnabled(true)
        try await Task.sleep(for:.milliseconds(80))
        #expect(music.origin == .empty && winter.plays == 0 && summer.plays == 0)
        for song in [ClassicalTrack.gymnopedie,.clair] {
            try Data([1]).write(to:lib.folder.appendingPathComponent(song.slug+".mp3"))
        }
        music.update()
        for _ in 0..<100 where winter.volume < 1 { try await Task.sleep(for:.milliseconds(20)) }
        #expect(winter.volume == 1)
        music.follow(date(2026,7,8,23))
        for _ in 0..<100 where summer.volume < 0.35 { try await Task.sleep(for:.milliseconds(10)) }
        #expect(winter.volume > 0 && summer.volume > 0)
        #expect(abs(winter.volume*winter.volume+summer.volume*summer.volume-1) < 0.001)
        try await Task.sleep(for:.milliseconds(410))
        #expect(winter.pauses == 1 && winter.volume == 0 && summer.volume == 1)
        #expect(MusicTiming().fade == 4)
        music.setEnabled(false)
    }
}
