import SwiftUI

struct MusicControls: View {
    @ObservedObject var music: AudioPlaybackEngine

    var body: some View {
        let info = music.track.info
        VStack(alignment:.leading,spacing:7) {
            HStack(spacing:10) {
                Button { music.setEnabled(!music.enabled) } label: {
                    Image(systemName:music.enabled ? "pause.circle" : "play.circle")
                        .font(.system(size:28,weight:.light))
                }.help(music.enabled ? "暂停配乐" : "播放配乐")
                VStack(alignment:.leading,spacing:3) {
                    Text(info.title).font(.system(size:15,design:.serif)).italic()
                        .lineLimit(1).minimumScaleFactor(0.74)
                    HStack {
                        Text(info.composer)
                        Spacer()
                        Text(music.suspended && music.enabled ? "已挂起" : music.origin.rawValue)
                            .font(.caption2).padding(.horizontal,6).padding(.vertical,2)
                            .background(.secondary.opacity(0.1),in:Capsule())
                    }.font(.caption).foregroundStyle(.secondary)
                }.help("\(info.composer) · \(info.chinese)")
            }
            HStack(spacing:8) {
                Button { music.toggleMute() } label: {
                    Image(systemName:music.muted || music.volume == 0 ? "speaker.slash" : "speaker.wave.2")
                        .frame(width:28)
                }.help(music.muted ? "取消静音" : "静音")
                Slider(value:Binding(get:{music.volume},set:music.setVolume),in:0...1)
                    .accessibilityLabel("配乐音量")
                Text(music.volume.formatted(.percent.precision(.fractionLength(0))))
                    .monospacedDigit().frame(width:36,alignment:.trailing)
                Button("自定义配乐文件夹…",action:music.openFolder)
            }.font(.caption).foregroundStyle(.secondary)
            if music.origin == .empty {
                Text("待导入真人钢琴录音 · 点击下载或拖入 MP3 / FLAC").font(.caption)
            }
            if let message = music.message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }.buttonStyle(.plain)
    }
}
