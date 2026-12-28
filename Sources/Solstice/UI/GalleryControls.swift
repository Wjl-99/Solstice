import SwiftUI
import UniformTypeIdentifiers

private func choose(_ types:[UTType], multiple:Bool = false, receive:@escaping ([URL])->Void) {
    NSApp.activate(ignoringOtherApps: true)
    let panel = NSOpenPanel()
    panel.allowedContentTypes = types
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = multiple
    panel.begin { if $0 == .OK { receive(panel.urls) } }
}

private struct DownloadStatus: View {
    @ObservedObject var download = AudioDownloadManager.shared
    var body: some View {
        if let progress = download.progress { ProgressView(value:progress) }
        if !download.status.isEmpty {
            Text(download.status).font(.caption2).foregroundStyle(.secondary).lineLimit(3)
        }
    }
}

struct GalleryControls: View {
    let model: AutoUpdateScheduler
    private let gallery = GalleryManager.shared
    @ObservedObject private var download = AudioDownloadManager.shared
    @ViewState private var scene = GalleryManager.shared.scene
    @ViewState private var note = ""
    @ViewState private var importing = false

    var body: some View {
        VStack(alignment:.leading,spacing:4) {
            HStack {
                Text("LIVE GALLERY").tracking(1.4).font(.caption2).foregroundStyle(.secondary)
                Picker("场景",selection:Binding(get:{ scene },set:select)) {
                    ForEach(GalleryScene.allCases) { Text($0.name).tag($0) }
                }.labelsHidden()
                Button("导入…") { choose([.image],multiple:true,receive:install) }
                    .disabled(importing)
            }
            Text(scene.subtitle).font(.system(size:12,design:.serif)).italic()
            if scene == .european && !FileManager.default.isReadableFile(atPath:gallery.monet.path) {
                Button("下载莫奈原画 · 公有领域") {
                    download.start(artOnly:true) {
                        if gallery.scene == .european { select(.european) }
                    }
                }.disabled(download.progress != nil)
                DownloadStatus()
            }
            if scene == .custom {
                Text("拖入 1 张或 4 张图片，按文件名依次对应春、夏、秋、冬。").font(.caption2)
            }
            if !note.isEmpty { Text(note).font(.caption2).foregroundStyle(.secondary) }
        }
        .contentShape(Rectangle())
        .dropDestination(for:URL.self) { urls,_ in install(urls); return true }
    }
    private func select(_ choice:GalleryScene) {
        scene = choice
        gallery.scene = choice
        note = gallery.resolve(model.atmosphereState(for:Date()).season).scene == choice ? "" : "未找到图片，暂用阿尔卑斯静湖"
        NotificationCenter.default.post(name:.galleryChanged,object:nil)
        if !model.live { model.checkAndUpdateIfNeeded(force:true) }
    }
    private func install(_ urls:[URL]) {
        guard !importing else { return }
        guard urls.count == 1 || urls.count == 4 else { note = "请选择一张或四张图片"; return }
        importing = true
        note = "正在检查图片…"
        Task {
            defer { importing = false }
            do {
                try await Task.detached { [gallery] in
                    try gallery.install(urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
                }.value
                select(.custom)
            } catch { note = "无法导入 · "+error.localizedDescription }
        }
    }
}

struct RecordingSlots: View {
    @ObservedObject var music: AudioPlaybackEngine
    @ObservedObject private var download = AudioDownloadManager.shared
    @ViewState private var note = ""
    @ViewState private var revision = 0

    var body: some View {
        VStack(alignment:.leading,spacing:6) {
            Button("一键下载钢琴录音 · 公有领域与 CC") {
                download.start { refresh() }
            }.disabled(download.progress != nil)
            DownloadStatus()
            Text("按时段拖入 MP3、M4A、WAV、FLAC 或 AIFF").font(.caption)
            if !note.isEmpty { Text(note).font(.caption2) }
            ScrollView {
                VStack(spacing:8) {
                    ForEach(ClassicalTrack.allCases) { song in
                        row(song)
                        Divider()
                    }
                }.id(revision)
            }.frame(height:265)
        }
    }

    private func row(_ song: ClassicalTrack) -> some View {
        let file = MusicLibrary.user.recordings(for:song).first?.url
        let asset = RealAudioCatalog.items.first { $0.id == song.slug }
        return HStack {
            VStack(alignment:.leading,spacing:3) {
                Text(song.info.mood).font(.caption2).foregroundStyle(.secondary)
                Text(song.info.title).font(.system(size:13,design:.serif)).lineLimit(1)
                Text(file?.lastPathComponent ?? "待导入真人钢琴录音").lineLimit(1).font(.caption2)
                if let asset {
                    Link("曲库 · "+asset.credit+" · "+asset.license,destination:asset.source).font(.caption2)
                }
            }
            Spacer()
            Button("选择…") {
                choose([.audio]) { urls in if let file = urls.first { install(file,song) } }
            }
        }
        .contentShape(Rectangle())
        .dropDestination(for:URL.self) { urls,_ in
            guard urls.count == 1, let file = urls.first else { return false }
            install(file,song)
            return true
        }
    }

    private func refresh() { revision += 1; music.update() }

    private func install(_ file:URL,_ song:ClassicalTrack) {
        note = "检查录音…"
        Task {
            do {
                try await Task.detached { try MusicLibrary.user.importFile(file,for:song) }.value
                note = file.lastPathComponent+" → "+song.info.chinese
                refresh()
            } catch { note = "无法导入，请使用可解码的单声道或立体声录音" }
        }
    }
}
