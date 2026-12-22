import AppKit
import SwiftUI

struct DesktopWidgetHostView: View {
    let kind: DesktopWidgetKind
    @ObservedObject var manager: DesktopWidgetManager
    @State private var isHovered = false
    @State private var isDragging = false

    private var theme: WidgetAdaptiveTheme {
        WidgetAdaptiveTheme(state: manager.atmosphere)
    }

    var body: some View {
        ZStack {
            switch kind {
            case .clock:
                EditorialClockWidgetView(
                    date: manager.currentDate,
                    atmosphere: manager.atmosphere,
                    music: manager.music,
                    theme: theme
                )
            case .weather:
                AtmosphericWeatherWidgetView(
                    weather: manager.weather,
                    theme: theme
                )
            case .calendar:
                CalendarGlanceWidgetView(
                    calendar: manager.calendar,
                    theme: theme
                )
            case .desktopShelf:
                DesktopShelfWidgetView(
                    hygiene: manager.hygiene,
                    expanded: $manager.shelfExpanded,
                    season: manager.atmosphere.season,
                    fxEnabled: manager.interactionFXEnabled,
                    theme: theme
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(kind == .desktopShelf && manager.shelfExpanded ? theme.elevatedFill : theme.cardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(
                    !manager.layoutLocked && (isHovered || isDragging)
                        ? theme.accentGold.opacity(0.65)
                        : theme.hairlineStroke,
                    style: StrokeStyle(
                        lineWidth: !manager.layoutLocked && isDragging ? 1.4 : 0.8,
                        dash: !manager.layoutLocked && isHovered ? [4, 3] : []
                    )
                )
        )
        .seasonalInteractionBorder(
            season: manager.atmosphere.season,
            enabled: manager.interactionFXEnabled,
            cornerRadius: cornerRadius,
            isDarkBackdrop: theme.isDarkBackdrop,
            isHovered: isHovered,
            isPressed: isDragging
        )
        .overlay(alignment: .topTrailing) {
            if !manager.layoutLocked && isHovered {
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(theme.accentGold)
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .onHover { hovering in
            isHovered = hovering
        }
        .gesture(
            DragGesture(minimumDistance: 3, coordinateSpace: .global)
                .onChanged { value in
                    guard !manager.layoutLocked else { return }
                    isDragging = true
                    manager.handleDragChanged(for: kind, translation: value.translation)
                }
                .onEnded { _ in
                    guard !manager.layoutLocked else { return }
                    isDragging = false
                    manager.handleDragEnded(for: kind)
                }
        )
        .animation(.easeInOut(duration: 0.35), value: theme.isDarkBackdrop)
    }

    private var cornerRadius: CGFloat {
        kind == .desktopShelf && !manager.shelfExpanded ? 21 : 16
    }
}

// MARK: - 1. Editorial Clock & Date (with Season / Special Day & Now Playing whisper line)

private struct EditorialClockWidgetView: View {
    let date: Date
    let atmosphere: AtmosphereState
    @ObservedObject var music: AudioPlaybackEngine
    let theme: WidgetAdaptiveTheme

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEEE · MMM d"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.dateFormatter.string(from: date).uppercased())
                    .font(.system(size: 10, weight: .medium))
                    .tracking(2.0)
                    .foregroundStyle(theme.secondaryText)
                Spacer(minLength: 6)
                Text(atmosphere.phase.uppercased())
                    .font(.system(size: 9, weight: .medium))
                    .tracking(1.4)
                    .foregroundStyle(theme.tertiaryText)
            }

            Text(Self.timeFormatter.string(from: date))
                .font(.system(size: 48, weight: .light, design: .serif))
                .monospacedDigit()
                .foregroundStyle(theme.primaryText)
                .lineLimit(1)

            if atmosphere.specialDay.isActive {
                HStack(spacing: 5) {
                    Image(systemName: specialDaySymbol)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.accentGold)
                    Text(atmosphere.specialDay.title)
                        .font(.system(size: 12, design: .serif))
                        .italic()
                        .foregroundStyle(theme.accentGold)
                        .lineLimit(1)
                }
            } else {
                Text("\(atmosphere.name)  ·  Day \(SeasonEngine.position(date).day)")
                    .font(.system(size: 12, design: .serif))
                    .italic()
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(1)
            }

            if music.enabled {
                HStack(spacing: 6) {
                    Button {
                        music.setEnabled(!music.enabled)
                    } label: {
                        Image(systemName: music.suspended ? "pause.fill" : "music.note")
                            .font(.system(size: 9))
                            .foregroundStyle(theme.accentGold)
                    }
                    .buttonStyle(.plain)

                    Text("\(music.track.info.title) — \(music.track.info.composer)")
                        .font(.system(size: 10.5))
                        .foregroundStyle(theme.tertiaryText)
                        .lineLimit(1)
                }
                .padding(.top, 1)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var specialDaySymbol: String {
        switch atmosphere.specialDay.kind {
        case .christmas: return "sparkles"
        case .newYear: return "star.fill"
        case .anniversary: return "flame"
        case .valentine: return "heart"
        default: return "sun.horizon"
        }
    }
}

// MARK: - 2. Atmospheric Weather

private struct AtmosphericWeatherWidgetView: View {
    @ObservedObject var weather: WeatherService
    let theme: WidgetAdaptiveTheme

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text((weather.snapshot?.locationName ?? weather.query).uppercased())
                    .font(.system(size: 10, weight: .medium))
                    .tracking(1.8)
                    .foregroundStyle(theme.secondaryText)
                    .lineLimit(1)
                Spacer()
                Button {
                    weather.refresh()
                } label: {
                    Image(systemName: weather.loading ? "arrow.triangle.2.circlepath" : "arrow.clockwise")
                        .font(.system(size: 10))
                        .foregroundStyle(theme.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("刷新天气")
            }

            if let data = weather.snapshot {
                HStack(alignment: .center, spacing: 12) {
                    Image(systemName: data.symbolName)
                        .font(.system(size: 24, weight: .light))
                        .foregroundStyle(theme.accentGold)
                        .frame(width: 30)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(Int(data.temperatureC.rounded()))°")
                            .font(.system(size: 30, weight: .light, design: .serif))
                            .monospacedDigit()
                            .foregroundStyle(theme.primaryText)
                        Text("\(data.conditionDescription) · Feels \(Int(data.apparentTemperatureC.rounded()))°")
                            .font(.system(size: 11))
                            .foregroundStyle(theme.secondaryText)
                            .lineLimit(1)
                    }
                }
            } else {
                HStack(spacing: 10) {
                    Image(systemName: weather.isOffline ? "wifi.slash" : "cloud.sun")
                        .font(.system(size: 20, weight: .light))
                        .foregroundStyle(theme.tertiaryText)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(weather.isOffline ? "Offline · —°" : "Updating…")
                            .font(.system(size: 17, weight: .light, design: .serif))
                            .foregroundStyle(theme.primaryText)
                        Text(weather.isOffline ? "离线优雅降级模式" : "Open-Meteo")
                            .font(.system(size: 10.5))
                            .foregroundStyle(theme.tertiaryText)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - 3. Calendar Glance (Read-Only EventKit)

private struct CalendarGlanceWidgetView: View {
    @ObservedObject var calendar: CalendarAccessManager
    let theme: WidgetAdaptiveTheme

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("TODAY'S AGENDA")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(1.8)
                    .foregroundStyle(theme.secondaryText)
                Spacer()
                Image(systemName: "calendar")
                    .font(.system(size: 10))
                    .foregroundStyle(theme.tertiaryText)
            }

            if !calendar.enabled {
                Spacer(minLength: 2)
                Text("日历联动已关闭")
                    .font(.system(size: 12, design: .serif))
                    .italic()
                    .foregroundStyle(theme.secondaryText)
                Text("可在菜单栏「桌面」页重新开启")
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.tertiaryText)
                Spacer(minLength: 2)
            } else if calendar.authorization == .authorized {
                if calendar.upcomingEvents.isEmpty {
                    Spacer(minLength: 2)
                    Text("Clear Horizons")
                        .font(.system(size: 16, design: .serif))
                        .italic()
                        .foregroundStyle(theme.primaryText)
                    Text("今日余下时间暂无日程")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.tertiaryText)
                    Spacer(minLength: 2)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(calendar.upcomingEvents.prefix(3)) { event in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(event.isAllDay ? "全天" : Self.timeFormatter.string(from: event.startDate))
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(theme.accentGold)
                                    .frame(width: 38, alignment: .leading)
                                Text(event.title)
                                    .font(.system(size: 12))
                                    .foregroundStyle(theme.primaryText)
                                    .lineLimit(1)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                Spacer(minLength: 2)
                Text("只读预览今日日程")
                    .font(.system(size: 13, design: .serif))
                    .italic()
                    .foregroundStyle(theme.primaryText)
                Text(calendar.authorization == .denied ? "可在系统设置 → 隐私与安全性中开启日历权限" : "授权后自动呈现今日 1–3 条日程与纪念日")
                    .font(.system(size: 10.5))
                    .foregroundStyle(theme.tertiaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if calendar.authorization == .notDetermined {
                    Button {
                        calendar.requestReadAccess()
                    } label: {
                        Text("授权只读日历")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(theme.primaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(theme.hairlineStroke, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - 4. Desktop Shelf (Minimalist Non-Destructive ~/Desktop Drawer)

private struct DesktopShelfWidgetView: View {
    @ObservedObject var hygiene: DesktopHygieneManager
    @Binding var expanded: Bool
    let season: AtmosphereState.Season
    let fxEnabled: Bool
    let theme: WidgetAdaptiveTheme

    var body: some View {
        if expanded {
            expandedDrawer
        } else {
            collapsedCapsule
        }
    }

    private var collapsedCapsule: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.22)) {
                expanded = true
            }
            hygiene.refreshFiles()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "tray.full")
                    .font(.system(size: 11.5, weight: .regular))
                    .foregroundStyle(theme.accentGold)
                Text("Shelf · \(hygiene.items.count)")
                    .font(.system(size: 11, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(theme.primaryText)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("展开桌面文件抽屉（只读索引 ~/Desktop）")
    }

    private var expandedDrawer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("DESKTOP SHELF")
                    .font(.system(size: 10, weight: .medium))
                    .tracking(1.8)
                    .foregroundStyle(theme.secondaryText)
                Spacer()
                Button {
                    hygiene.grouping = hygiene.grouping == .recent ? .type : .recent
                } label: {
                    Text(hygiene.grouping.label)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.accentGold)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(theme.hairlineStroke, in: Capsule())
                }
                .buttonStyle(.plain)
                .help("切换分组方式")

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        expanded = false
                    }
                } label: {
                    Image(systemName: "chevron.right.circle")
                        .font(.system(size: 13))
                        .foregroundStyle(theme.tertiaryText)
                }
                .buttonStyle(.plain)
                .help("收起抽屉")
            }

            if hygiene.items.isEmpty {
                Spacer()
                VStack(spacing: 4) {
                    Text("A Quiet Desk")
                        .font(.system(size: 16, design: .serif))
                        .italic()
                        .foregroundStyle(theme.primaryText)
                    Text("~/Desktop 当前没有可见文件")
                        .font(.system(size: 11))
                        .foregroundStyle(theme.tertiaryText)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(hygiene.groupedSections) { section in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(section.title.uppercased())
                                    .font(.system(size: 9.5, weight: .medium))
                                    .tracking(1.2)
                                    .foregroundStyle(theme.tertiaryText)
                                    .padding(.horizontal, 4)

                                ForEach(section.items) { item in
                                    DesktopShelfFileRow(
                                        item: item,
                                        season: season,
                                        fxEnabled: fxEnabled,
                                        theme: theme,
                                        onOpen: { hygiene.openItem(item) },
                                        onReveal: { hygiene.revealInFinder(item) }
                                    )
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            HStack {
                Text("只读索引 ~/Desktop · 零文件改动")
                    .font(.system(size: 9.5))
                    .foregroundStyle(theme.tertiaryText)
                Spacer()
                Button {
                    hygiene.refreshFiles()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 10))
                        .foregroundStyle(theme.tertiaryText)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct DesktopShelfFileRow: View {
    let item: DesktopFileItem
    let season: AtmosphereState.Season
    let fxEnabled: Bool
    let theme: WidgetAdaptiveTheme
    let onOpen: () -> Void
    let onReveal: () -> Void

    @State private var isHovered = false
    @State private var isPressed = false

    var body: some View {
        HStack(spacing: 9) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.url.path))
                .resizable()
                .interpolation(.high)
                .frame(width: 20, height: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 11.5))
                    .foregroundStyle(theme.primaryText)
                    .lineLimit(1)
                Text(item.category.label + (item.isAlias ? " · 替身" : ""))
                    .font(.system(size: 9.5))
                    .foregroundStyle(theme.tertiaryText)
            }
            Spacer(minLength: 4)
            if isHovered {
                Button(action: onReveal) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 10))
                        .foregroundStyle(theme.secondaryText)
                }
                .buttonStyle(.plain)
                .help("在访达中显示")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isHovered ? theme.hairlineStroke : Color.clear)
        )
        .seasonalInteractionBorder(
            season: season,
            enabled: fxEnabled,
            cornerRadius: 9,
            isDarkBackdrop: theme.isDarkBackdrop,
            isHovered: isHovered,
            isPressed: isPressed
        )
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onHover { hovering in
            isHovered = hovering
        }
        .onTapGesture(count: 1) {
            isPressed = true
            onOpen()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(160))
                isPressed = false
            }
        }
    }
}
