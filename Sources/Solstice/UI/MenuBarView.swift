import SwiftUI
import UniformTypeIdentifiers

struct MenuBarView: View {
    @ObservedObject var model: AutoUpdateScheduler
    @State private var login = LoginItemManager.enabled
    @State private var expanded = false
    @State private var playing: Demo?
    @State private var day = 1.0
    @State private var minute = 720.0
    @State private var exporting = false
    @State private var visible = false
    @State private var clock = Date()
    private enum Demo { case hours, seasons }

    private var selected: Date? {
        guard expanded else { return model.pinned }
        let calendar = SeasonEngine.local
        let year = calendar.component(.year,from:clock)
        let start = calendar.date(from:DateComponents(year:year,month:1,day:1))!
        let base = calendar.date(byAdding:.day,value:Int(day)-1,to:start)!
        if minute == 1440 { return calendar.date(byAdding:.day,value:1,to:base) }
        return calendar.date(bySettingHour:Int(minute)/60,minute:Int(minute)%60,
                             second:0,of:base,matchingPolicy:.nextTime)
    }

    var body: some View {
        let date = selected ?? clock
        let season = AtmosphereState(date)
        let count = Double(SeasonEngine.position(clock).days)
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text("SOLSTICE").tracking(3)
                Spacer()
                Text(expanded ? "预览中" : model.pinned != nil ? "已定格" : model.paused && model.live ? "动画已暂停" : "Automatic")
            }.font(.caption.weight(.medium)).foregroundStyle(.secondary)
            LiveThumbnail(date:selected,paused:model.paused || !visible,fps:model.gentle ? 15 : 30)
                .frame(width:334,height:expanded ? 132 : 176).clipShape(RoundedRectangle(cornerRadius:8))
            VStack(alignment:.leading,spacing:5) {
                Text("\(season.name) · \(season.phase)").font(.system(size:22,design:.serif)).italic()
                    .lineLimit(1).minimumScaleFactor(0.74)
                Text("\(date.formatted(date:.abbreviated,time:.shortened))   ·   Day \(SeasonEngine.position(date).day)")
                    .font(.system(.callout,design:.monospaced)).foregroundStyle(.secondary)
            }
            Divider()
            MusicControls(music:model.music)
            Divider()
            Picker("模式",selection:Binding(get:{ model.live },set:model.setLive)) {
                Text("动态壁纸（实时）").tag(true)
                Text("静态省电模式").tag(false)
            }.labelsHidden().pickerStyle(.segmented).disabled(model.busy)
            if model.live {
                Picker("动画帧率",selection:Binding(get:{model.gentle},set:model.setGentle)) {
                    Text("轻柔 · 15 fps").tag(true)
                    Text("适中 · 30 fps").tag(false)
                }
            } else {
                Toggle("每小时更新光影（关闭后每天更新）",isOn:Binding(get:{model.hourly},set:model.setHourly))
                Text("上次自动更新  " + (model.last?.formatted(date:.abbreviated,time:.shortened) ?? "—"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("开机自动启动",isOn:Binding(get:{login},set:{ value in
                do { model.message = try LoginItemManager.set(value) }
                catch { model.message = error.localizedDescription }
                login = LoginItemManager.enabled
            }))
            if !LoginItemManager.bundled { Text("打包为 .app 后可启用开机启动").font(.caption).foregroundStyle(.secondary) }
            Divider()
            DisclosureGroup("预览  ·  Seasons & Light",isExpanded:$expanded) {
                VStack(spacing:8) {
                    HStack {
                        Text("Day \(Int(day))").frame(width:58,alignment:.leading)
                        Slider(value:$day,in:1...count,step:1,onEditingChanged:pauseForDrag)
                    }
                    HStack {
                        Text(String(format:"%02d:%02d",Int(minute)/60,Int(minute)%60))
                            .frame(width:58,alignment:.leading)
                        Slider(value:$minute,in:0...1440,step:1,onEditingChanged:pauseForDrag)
                    }
                    HStack {
                        Button(playing == .hours ? "暂停" : "24h 昼夜演示") { playing = playing == .hours ? nil : .hours }
                        Button(playing == .seasons ? "暂停" : "四季演示") { playing = playing == .seasons ? nil : .seasons }
                        Spacer()
                        Button("定格此刻") { model.pin(date); expanded = false }.disabled(model.busy)
                    }
                }.monospacedDigit().padding(.top,8)
            }.onChange(of:expanded) { open in
                playing = nil
                if open {
                    let p = SeasonEngine.position(model.pinned ?? Date())
                    day = min(count,Double(p.day))
                    minute = floor(p.time*1440)
                }
            }
            if expanded || model.pinned != nil {
                Button("回到当前真实时间") {
                    expanded = false
                    clock = Date()
                    if model.pinned != nil { model.pin(nil) }
                }.disabled(model.busy)
            }
            if let message = model.message { Text(message).font(.caption).fixedSize(horizontal:false,vertical:true) }
            Divider()
            HStack {
                Button(exporting ? "导出中…" : "导出高清 PNG") { playing = nil; export(season) }.disabled(exporting)
                if !model.live {
                    Button(model.busy ? "更新中…" : "立即刷新") { model.checkAndUpdateIfNeeded(force:true) }
                        .disabled(model.busy || expanded)
                }
                Spacer()
                Button("退出") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(.secondary)
            }
        }
        .frame(width:334).toggleStyle(.switch).controlSize(.small).padding(18)
        .onAppear { visible = true; clock = Date(); login = LoginItemManager.enabled; model.checkAndUpdateIfNeeded() }
        .onChange(of:expanded ? selected : nil) { model.music.preview($0) }
        .onDisappear { model.music.preview(nil); visible = false; playing = nil; expanded = false }
        .task(id:visible) {
            while visible && !Task.isCancelled {
                do { try await Task.sleep(for:.seconds(1)) } catch { return }
                clock = Date()
            }
        }
        .onChange(of:model.paused) { if $0 { playing = nil } }
        .task(id:playing) {
            while let mode = playing, !Task.isCancelled {
                do { try await Task.sleep(for:.milliseconds(85)) } catch { return }
                if model.paused { playing = nil; return }
                if mode == .hours { minute = (minute+6).truncatingRemainder(dividingBy:1440) }
                else { day = day >= count ? 1 : day+1 }
            }
        }
    }

    private func pauseForDrag(_ dragging:Bool) { if dragging { playing = nil } }

    private func export(_ season:AtmosphereState) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Solstice-\(season.name)-\(season.phase).png"
        NSApp.activate(ignoringOtherApps:true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        exporting = true
        Task {
            defer { exporting = false }
            do {
                try await Task.detached {
                    let image = try SceneArtworkRenderer().render(season,width:5120,height:2880)
                    try writePNG(image,to:url)
                }.value
            } catch { model.message = error.localizedDescription }
        }
    }
}
