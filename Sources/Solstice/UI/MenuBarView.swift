import SwiftUI
import UniformTypeIdentifiers

struct MenuBarView: View {
    @ObservedObject var model: AutoUpdateScheduler
    @ObservedObject var hygiene: DesktopHygieneManager
    @ObservedObject var widgets: DesktopWidgetManager
    @ObservedObject var weather: WeatherService
    @ObservedObject var calendar: CalendarAccessManager

    @State private var tab: PanelTab = .ambient
    @State private var login = LoginItemManager.enabled
    @State private var expanded = false
    @State private var playing: Demo?
    @State private var day = 1.0
    @State private var minute = 720.0
    @State private var exporting = false
    @State private var visible = false
    @State private var clock = Date()

    private enum Demo { case hours, seasons }

    private enum PanelTab: String, CaseIterable, Identifiable {
        case ambient = "氛围 Ambient"
        case desktop = "桌面 Desktop"
        case audio = "配乐 Audio"
        var id: String { rawValue }
    }

    init(model: AutoUpdateScheduler) {
        self.model = model
        self.hygiene = model.hygiene
        self.widgets = model.widgets
        self.weather = model.weather
        self.calendar = model.calendar
    }

    private var selected: Date? {
        guard expanded else { return model.pinned }
        let calendar = SeasonEngine.local
        let year = calendar.component(.year, from: clock)
        let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        let base = calendar.date(byAdding: .day, value: Int(day) - 1, to: start)!
        if minute == 1440 { return calendar.date(byAdding: .day, value: 1, to: base) }
        return calendar.date(
            bySettingHour: Int(minute) / 60,
            minute: Int(minute) % 60,
            second: 0,
            of: base,
            matchingPolicy: .nextTime
        )
    }

    var body: some View {
        let date = selected ?? clock
        let season = model.atmosphereState(for: date)
        let count = Double(SeasonEngine.position(clock).days)

        VStack(alignment: .leading, spacing: 10) {
            headerBar(season: season)

            Picker("栏目", selection: $tab) {
                ForEach(PanelTab.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)

            switch tab {
            case .ambient:
                ambientTab(date: date, season: season, dayCount: count)
            case .desktop:
                desktopTab(season: season)
            case .audio:
                audioTab(season: season)
            }

            if let message = model.message ?? hygiene.statusMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            HStack {
                if tab == .ambient {
                    Button(exporting ? "导出中…" : "导出高清 PNG") {
                        playing = nil
                        export(season)
                    }
                    .disabled(exporting)

                    if !model.live {
                        Button(model.busy ? "更新中…" : "立即刷新") {
                            model.checkAndUpdateIfNeeded(force: true)
                        }
                        .disabled(model.busy || expanded)
                    }
                } else if tab == .desktop {
                    Button("重置微件排版") {
                        widgets.resetLayout()
                    }
                } else {
                    Button("自定义配乐文件夹…", action: model.music.openFolder)
                }
                Spacer()
                Button("退出") { NSApp.terminate(nil) }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 348)
        .toggleStyle(.switch)
        .controlSize(.small)
        .padding(18)
        .onAppear {
            visible = true
            clock = Date()
            login = LoginItemManager.enabled
            model.checkAndUpdateIfNeeded()
        }
        .onChange(of: expanded ? selected : nil) { nextDate in
            let previewSpecial = nextDate.map { model.resolvedSpecialDay(for: $0) }
            model.music.preview(nextDate, specialDay: previewSpecial)
        }
        .onChange(of: model.specialDaySimulation) { _ in
            if expanded, let previewDate = selected {
                model.music.preview(previewDate, specialDay: model.resolvedSpecialDay(for: previewDate))
            }
        }
        .onDisappear {
            model.music.preview(nil, specialDay: model.resolvedSpecialDay(for: model.pinned ?? Date()))
            visible = false
            playing = nil
            expanded = false
        }
        .task(id: visible) {
            while visible && !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
                clock = Date()
            }
        }
        .onChange(of: model.paused) { if $0 { playing = nil } }
        .task(id: playing) {
            while let mode = playing, !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(85)) } catch { return }
                if model.paused { playing = nil; return }
                if mode == .hours { minute = (minute + 6).truncatingRemainder(dividingBy: 1440) }
                else { day = day >= count ? 1 : day + 1 }
            }
        }
    }

    // MARK: - Header

    private func headerBar(season: AtmosphereState) -> some View {
        HStack {
            Text("SOLSTICE").tracking(3)
            Spacer()
            if season.specialDay.isActive {
                Text(season.specialDay.isSimulated ? "模拟 · \(season.specialDay.title)" : season.specialDay.title)
                    .foregroundStyle(.primary)
            } else {
                Text(expanded ? "预览中" : model.pinned != nil ? "已定格" : model.paused && model.live ? "动画已暂停" : "Automatic")
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
    }

    // MARK: - Ambient Tab

    private func ambientTab(date: Date, season: AtmosphereState, dayCount: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            LiveThumbnail(
                date: selected,
                paused: model.paused || !visible,
                fps: model.gentle ? 15 : 30,
                specialDay: season.specialDay
            )
            .frame(width: 348, height: expanded ? 128 : 168)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 4) {
                Text("\(season.name) · \(season.phase)")
                    .font(.system(size: 21, design: .serif))
                    .italic()
                    .lineLimit(1)
                    .minimumScaleFactor(0.74)

                HStack(spacing: 6) {
                    Text("\(date.formatted(date: .abbreviated, time: .shortened))  ·  Day \(SeasonEngine.position(date).day)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                }

                if season.specialDay.isActive {
                    Text("✦ \(season.specialDay.title) — \(season.specialDay.subtitle)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            Divider()

            Picker("模式", selection: Binding(get: { model.live }, set: model.setLive)) {
                Text("动态壁纸（实时）").tag(true)
                Text("静态省电模式").tag(false)
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .disabled(model.busy)

            if model.live {
                Picker("动画帧率", selection: Binding(get: { model.gentle }, set: model.setGentle)) {
                    Text("轻柔 · 15 fps").tag(true)
                    Text("适中 · 30 fps").tag(false)
                }
            } else {
                Toggle("每小时更新光影（关闭后每天更新）", isOn: Binding(get: { model.hourly }, set: model.setHourly))
                Text("上次自动更新  " + (model.last?.formatted(date: .abbreviated, time: .shortened) ?? "—"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Toggle("开机自动启动", isOn: Binding(get: { login }, set: { value in
                do { model.message = try LoginItemManager.set(value) }
                catch { model.message = error.localizedDescription }
                login = LoginItemManager.enabled
            }))
            if !LoginItemManager.bundled {
                Text("打包为 .app 后可启用开机启动")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            DisclosureGroup("预览  ·  Seasons, Light & Special Days", isExpanded: $expanded) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Day \(Int(day))").frame(width: 58, alignment: .leading)
                        Slider(value: $day, in: 1...dayCount, step: 1, onEditingChanged: pauseForDrag)
                    }
                    HStack {
                        Text(String(format: "%02d:%02d", Int(minute) / 60, Int(minute) % 60))
                            .frame(width: 58, alignment: .leading)
                        Slider(value: $minute, in: 0...1440, step: 1, onEditingChanged: pauseForDrag)
                    }
                    Picker("模拟特别日", selection: $model.specialDaySimulation) {
                        ForEach(SpecialDaySimulation.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    HStack {
                        Button(playing == .hours ? "暂停" : "24h 昼夜演示") { playing = playing == .hours ? nil : .hours }
                        Button(playing == .seasons ? "暂停" : "四季演示") { playing = playing == .seasons ? nil : .seasons }
                        Spacer()
                        Button("定格此刻") {
                            model.pin(date)
                            expanded = false
                        }
                        .disabled(model.busy)
                    }
                }
                .monospacedDigit()
                .padding(.top, 8)
            }
            .onChange(of: expanded) { open in
                playing = nil
                if open {
                    let p = SeasonEngine.position(model.pinned ?? Date())
                    day = min(dayCount, Double(p.day))
                    minute = floor(p.time * 1440)
                }
            }

            if expanded || model.pinned != nil || model.specialDaySimulation != .automatic {
                Button("回到当前真实时间") {
                    expanded = false
                    clock = Date()
                    if model.specialDaySimulation != .automatic {
                        model.specialDaySimulation = .automatic
                    }
                    if model.pinned != nil { model.pin(nil) }
                }
                .disabled(model.busy)
            }
        }
    }

    // MARK: - Desktop Tab

    private func desktopTab(season: AtmosphereState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("净空桌面 · NON-DESTRUCTIVE")
                        .font(.caption2.weight(.medium))
                        .tracking(1.4)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(hygiene.isFullyCleanDesktop ? "一键全部恢复" : "一键完全净空") {
                        hygiene.setFullCleanDesktop(!hygiene.isFullyCleanDesktop)
                    }
                    .disabled(hygiene.busy)
                }

                Toggle(
                    "隐藏系统原生桌面图标",
                    isOn: Binding(
                        get: { hygiene.desktopIconsHidden },
                        set: { hygiene.setDesktopIconsHidden($0) }
                    )
                )
                .disabled(hygiene.busy)

                Toggle(
                    "隐藏系统原生桌面小组件（通知中心）",
                    isOn: Binding(
                        get: { hygiene.desktopWidgetsHidden },
                        set: { hygiene.setDesktopWidgetsHidden($0) }
                    )
                )
                .disabled(hygiene.busy)

                Toggle("退出 Solstice 时自动恢复原生桌面", isOn: $hygiene.restoreOnQuit)

                Text("仅切换系统显示开关，绝不移动、改名或删除 ~/Desktop 文件或小组件配置。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("融入壁纸的桌面微件")
                        .font(.caption2.weight(.medium))
                        .tracking(1.4)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(season.prefersLightForeground ? "自动适配：浅色象牙" : "自动适配：深色柔墨")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                Picker("排版模式", selection: $widgets.layoutLocked) {
                    Text("锁定布局").tag(true)
                    Text("自由拖拽排版").tag(false)
                }
                .labelsHidden()
                .pickerStyle(.segmented)

                ForEach(DesktopWidgetKind.allCases) { kind in
                    Toggle(
                        "\(kind.title)  ·  \(kind.subtitle)",
                        isOn: Binding(
                            get: { widgets.isEnabled(kind) },
                            set: { widgets.setEnabled(kind, $0) }
                        )
                    )
                }

                Toggle("四季交互边框特效（冬日霜冻 / 四季悬停）", isOn: $widgets.interactionFXEnabled)
            }

            Divider()

            VStack(alignment: .leading, spacing: 7) {
                Text("数据源与文件抽屉")
                    .font(.caption2.weight(.medium))
                    .tracking(1.4)
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    TextField("城市名或 纬度,经度（如 Zurich）", text: $weather.query)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { weather.refresh() }
                    Button(weather.loading ? "…" : "更新") { weather.refresh() }
                        .disabled(weather.loading)
                }

                HStack {
                    Toggle("只读日历联动（日程与纪念日）", isOn: $calendar.enabled)
                    Spacer()
                    if calendar.enabled && calendar.authorization == .notDetermined {
                        Button("授权") { calendar.requestReadAccess() }
                    } else {
                        Text(calendar.authorization.label)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("文件抽屉排序", selection: $hygiene.grouping) {
                    ForEach(DesktopFileGrouping.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    // MARK: - Audio Tab

    private func audioTab(season: AtmosphereState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MusicControls(music: model.music)

            if season.specialDay.kind == .christmas || season.specialDay.kind == .newYear || season.specialDay.kind == .anniversary {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption)
                    Text("特别日限定乐章生效：\(season.specialDay.title)")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            Divider()

            VStack(alignment: .leading, spacing: 5) {
                Text("曲目编排 · REPERTOIRE")
                    .font(.caption2.weight(.medium))
                    .tracking(1.4)
                    .foregroundStyle(.secondary)

                ForEach(ClassicalTrack.allCases) { track in
                    HStack(alignment: .firstTextBaseline) {
                        Text(track.info.title)
                            .font(.caption)
                            .fontWeight(model.music.track == track ? .semibold : .regular)
                            .lineLimit(1)
                        Spacer()
                        Text(track.info.mood)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }

    private func pauseForDrag(_ dragging: Bool) { if dragging { playing = nil } }

    private func export(_ season: AtmosphereState) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Solstice-\(season.name)-\(season.phase).png"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        exporting = true
        Task {
            defer { exporting = false }
            do {
                try await Task.detached {
                    let image = try SceneArtworkRenderer().render(season, width: 5120, height: 2880)
                    try writePNG(image, to: url)
                }.value
            } catch { model.message = error.localizedDescription }
        }
    }
}
