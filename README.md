# Solstice

A native macOS menu bar wallpaper that follows the seasons and local time. Built with Swift and Metal.

[下载 macOS 通用版 · Download](https://github.com/Wjl-99/Solstice/releases/latest) · [源码构建](#从源码构建) · [GPL-3.0-only](LICENSE)

![Summer evening over the lake](docs/images/summer_golden_hour.jpg)

macOS 13+ 原生菜单栏动态壁纸。使用 SwiftUI、AppKit、CoreGraphics、MetalKit 和 ServiceManagement，零第三方依赖。构建与测试建议使用包含 Swift Testing 的 Swift 6 工具链，实时合成与高清导出需要 Metal 设备。

| 春日清晨 | 夏夜萤火 |
| --- | --- |
| ![Spring](docs/images/spring_morning.jpg) | ![Fireflies](docs/images/summer_night_fireflies.jpg) |
| 秋日暮色 | 冬夜星空 |
| ![Autumn](docs/images/autumn_dusk.jpg) | ![Winter](docs/images/winter_starry_night.jpg) |

## Solstice 2.2 · 桌面微件

[下载 2.2 通用版](https://github.com/Wjl-99/Solstice/releases/tag/v2.2) · [版本说明](CHANGELOG.md)

在菜单栏打开「融入壁纸的桌面微件」，分别开启时钟与日期、天气、日历日程或桌面文件抽屉。选择「自由拖拽排版」调整位置，完成后选择「锁定布局」。需要重新开始时点击「重置微件排版」。四季边框效果可单独关闭。

- **天气** 支持城市名或纬度、经度。查询时会将城市名或坐标发送至 [Open-Meteo](https://open-meteo.com/)。
- **日历** 可按需开启只读联动。授权后可显示今日日程并识别生日与纪念日。
- **桌面整理** 可独立隐藏系统桌面图标和原生小组件。关闭对应隐藏开关即可恢复，也可勾选「退出 Solstice 时自动恢复原生桌面」。切换原生小组件时无需重启 Dock。

## 安装

在 [Releases](https://github.com/Wjl-99/Solstice/releases/latest) 下载文件名含 `macOS-universal` 的 ZIP，解压并将 Solstice.app 拖到“应用程序”。退出旧版，再打开新版，点击菜单栏日出图标即可调整设置。通用包包含 Apple Silicon 和 Intel 两个架构。应用使用临时签名，未经 Apple 公证，macOS 可能阻止直接打开。也可从下面的源码自行构建。

Download the universal ZIP from Releases, extract it and move Solstice.app to Applications. Open the sun icon in the menu bar. Requires macOS 13+ and Metal. The app is ad-hoc signed and not notarized. Build locally with the commands below if preferred.

## 从源码构建

```sh
git clone https://github.com/Wjl-99/Solstice.git
cd Solstice
swift build
swift test
./scripts/bundle_app.sh
open ./Solstice.app
```

开发时可在项目目录运行 `swift run Solstice`。脚本采用本地临时签名，未进行分发公证。建议将打包好的应用移到固定位置后再启用开机自动启动。如系统要求批准，请在系统设置的登录项中允许 Solstice。

## 使用

- 默认动态模式会在每块屏幕的桌面层创建鼠标穿透窗口。退出时这些窗口消失，露出原系统壁纸。动态模式不写入桌面图片。
- 适中和轻柔的目标帧率分别为 30 和 15 fps。睡眠、显示器关闭、锁屏、切换用户或系统低电量模式会暂停动画，所有暂停原因解除后恢复。
- 切换到静态省电模式会实际设置系统桌面图片，退出后保留该图。默认按小时更新，也可以关闭每小时更新以改为每天更新。系统日期变化、时钟调整、唤醒和每半小时补检都会检查去重键，更新不保证在整点发生。图片保存在 `~/Library/Application Support/Solstice/Wallpapers/`，成功应用后清理超过 24 小时的历史生成文件。
- 展开预览后可调节日期与时刻，或播放昼夜、四季演示。只有“定格此刻”会把预览日期和时间应用到桌面。动态模式定格光照后云、水和微粒仍会运动。“回到当前真实时间”解除定格。
- 导出高清 PNG 会保存选定日期与光照下的 5120 × 2880 画面。动态元素使用固定动画时间以便复现，瞬时水纹和雪花的位置可能与桌面截图不同。

## 钢琴配乐 · 2.1

首次使用默认暂停，点击菜单栏面板的播放按钮启用，音量默认为 35%。播放、静音与音量独立保存，不更改系统音量。锁屏、显示器休眠、系统休眠和切换用户时暂停，恢复后按原来的播放意愿继续。低电量模式只暂停画面动画。

内置曲目为钢琴主题节选，可离线循环。优先使用 macOS 系统钢琴音色，缺失或渲染失败时改用内置泛音合成。音色库及第三方录音均不随包分发。曲目跟随画面的季节和昼夜阶段，冬季规则优先。预览停留 0.6 秒后选曲。切换时淡出 3 秒、停顿约 1.5 秒、再淡入 3 秒。收起预览后回到真实时间或已定格的时刻。

点击「自定义配乐文件夹…」在 Finder 打开 `~/Library/Application Support/Solstice/Audio/` 并生成 README.txt。放入自己有权使用的单声道或立体声录音，播放中约每 5 秒检查一次。以下示例可将扩展名替换为 mp3、wav、flac 或 aiff。多份同名文件按 m4a、mp3、wav、flac、aiff 的顺序尝试解码。移除自定义录音即可恢复钢琴。

| 场景 | 作曲家与曲目 | 示例文件名 |
| --- | --- | --- |
| 冬夜及蓝调 | Satie · Gymnopédie No. 1 | `winter_night_gymnopedie.m4a` |
| 冬季日间及黄金时刻 | Satie · Gnossienne No. 1 | `winter_day_snow.m4a` |
| 春夏秋黄金时刻 | Liszt · Liebestraum No. 3 | `golden_hour_liebestraum.m4a` |
| 春秋夜及蓝调 | Chopin · Nocturne in E-flat Major, Op. 9 No. 2 | `night_chopin_nocturne.m4a` |
| 夏夜及蓝调 | Debussy · Clair de Lune | `summer_night_clair_de_lune.m4a` |
| 春季日间 | Grieg · Morning Mood | `spring_day_morning.m4a` |
| 夏秋日间 | Schumann · Träumerei, Op. 15 No. 7 | `day_schumann_traumerei.m4a` |

### 乐谱参考

主题节选重新编配了声部、力度、踏板、节奏及循环收束。参考了 [李斯特乐谱](https://www.thepianonotes.com/wp-content/uploads/2021/09/Liebestraum-Sheet-Music-Franz-Liszt-thepianonotes.com_.pdf) 与 Mutopia Project 的以下排谱。

- [Gymnopédie](https://github.com/MutopiaProject/MutopiaProject/blob/master/ftp/SatieE/gymnopedie_1/gymnopedie_1.ly) · Evin Robertson，[Clair de Lune](https://github.com/MutopiaProject/MutopiaProject/blob/master/ftp/DebussyC/L75/debussy_Ste_Bergamesq_Clair/debussy_Ste_Bergamesq_Clair.ly) · Keith OHara，[Träumerei](https://github.com/MutopiaProject/MutopiaProject/blob/master/ftp/SchumannR/O15/SchumannOp15No07/SchumannOp15No07.ly) · Ying-Chun Liu（CC0）。
- [Gnossienne](https://github.com/MutopiaProject/MutopiaProject/blob/master/ftp/SatieE/Gnossienne/no_1/no_1.ly) · Knute Snortum，[Nocturne](https://github.com/MutopiaProject/MutopiaProject/blob/master/ftp/ChopinFF/O9/chopin_nocturne_op9_n2/chopin_nocturne_op9_n2.ly) · Renato Biolcati Rinaldi（排谱采用 [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)）。

## 合成与时间模型

本地公历提供日期和时刻，八个固定季节锚点按年循环插值，闰日连续映射。日照按北纬 48°、本地 12 点太阳正午估算。月亮采用与太阳相对的艺术化轨迹。这些值不依赖定位，也不代表所在地的天文预报。

CoreGraphics 绘制透明林岸与教堂，Metal 按需合成山体、雪线和明暗并缓存为纹理。正常实时模式约每分钟更新一次底图，旧纹理在四秒内淡出。实时着色器负责天体、云气、星光、水面、暖窗、微粒与纸纹。桌面、菜单栏和 CLI 共用合成器。

## 无界面导出

```sh
swift run -c release Solstice --export-samples /tmp/solstice-samples-v2
```

CLI 入口跳过 App、桌面窗口与壁纸写入。输出 spring_morning、summer_golden_hour、summer_night_fireflies、autumn_dusk、winter_midday_snow 和 winter_starry_night 六张四季样图，另有 special_christmas_night、special_newyear_night 和 special_anniversary_dusk 三张特别场景。共九张 5120 × 2880 PNG，会覆盖该目录下的同名文件。


![Winter snow](docs/images/winter_midday_snow.jpg)

## 发布构建

在项目根目录运行 `./scripts/release.sh`，脚本会分别构建 arm64 和 x86_64、合并通用二进制、签名、打包并验证解压后的应用。压缩包和 SHA-256 校验文件保存在 `dist/`。

## License

Copyright © 2026 Wjl-99. Solstice is distributed under the [GNU General Public License, version 3 only](LICENSE) (GPL-3.0-only), without warranty.
