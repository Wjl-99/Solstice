# Solstice

A native macOS menu bar wallpaper that follows the seasons and local time. Built with Swift and Metal.

[直接下载 Solstice 2.3.1 通用包 (ZIP)](https://github.com/Wjl-99/Solstice/releases/download/v2.3.1/Solstice-2.3.1-macOS-universal.zip) · [Releases 发布页](https://github.com/Wjl-99/Solstice/releases/latest) · [源码构建](#从源码构建) · [GPL-3.0-only](LICENSE)

> **升级前请先从菜单栏退出旧版。** 此命令下载通用包，校验 SHA-256 和应用签名，再安装到 `/Applications/Solstice.app`。
> ```sh
> curl -fsSL https://raw.githubusercontent.com/Wjl-99/Solstice/v2.3.1/scripts/install.sh | bash
> ```

![Summer evening over the lake](docs/images/summer_golden_hour.jpg)

macOS 13+ 原生菜单栏动态壁纸。使用 SwiftUI、AppKit、CoreGraphics、MetalKit 和 ServiceManagement，零第三方依赖。构建与测试建议使用包含 Swift Testing 的 Swift 6 工具链，实时合成与高清导出需要 Metal 设备。

| 春日清晨 | 夏夜萤火 |
| --- | --- |
| ![Spring](docs/images/spring_morning.jpg) | ![Fireflies](docs/images/summer_night_fireflies.jpg) |
| 秋日暮色 | 冬夜星空 |
| ![Autumn](docs/images/autumn_dusk.jpg) | ![Winter](docs/images/winter_starry_night.jpg) |

## 2.3.1 · 登录后安静启动

从「应用程序」打开 Solstice，在菜单栏的「氛围」页开启「开机自动启动」。登录后会出现太阳图标、动态壁纸和你启用的微件，控制面板等你点击图标时才展开。重复打开只保留一个实例。退出后本次登录期间不会自动重启。

- 如果旧版指向桌面或下载目录，打开「应用程序」里的新版可更新已有的启动路径。没有启用过的登录项保持关闭。
- 如有重复启动，请在「系统设置 → 通用 → 登录项与扩展」检查是否曾手动添加旧目录或备份里的 Solstice。移除对应旧副本的「登录时打开」记录，保留 Solstice 的后台运行许可。无需再把新版手动添加为第二个登录项。
- 文件抽屉仅在展开时读取桌面目录，收起后停止监听。桌面图标与原生小组件是否在退出时恢复，仍由「桌面」页的开关决定。

## Live Gallery

首次使用请在配乐页下载录音，在欧洲画廊下载莫奈原画。

| 北欧静海灯塔 | 欧洲古典画廊 |
| --- | --- |
| ![海岸雾与灯塔](docs/images/nordic_blue_hour.jpg) | ![莫奈海岸的黄昏调色](docs/images/european_dusk.jpg) |

在「氛围」选择阿尔卑斯静湖、北欧静海灯塔、欧洲古典画廊或自定义画廊。欧洲画廊首次使用请点击下载原画。原作是莫奈 1867 年的 [The Beach at Sainte-Adresse](https://commons.wikimedia.org/?curid=80546371)，芝加哥艺术博物馆藏，公有领域，3000 × 2198。上图展示了日落调色效果。

可将 1 张或 4 张图拖到画廊栏，或点击「导入」。四张图按文件名自然排序，建议命名为 01 春、02 夏、03 秋、04 冬。图片居中裁切并保存在 `~/Library/Application Support/Solstice/Gallery/`，缺图时回退到阿尔卑斯静湖。更换画廊会直接更新桌面，在静态模式下会设置新的系统壁纸。

## 桌面微件

在菜单栏打开「融入壁纸的桌面微件」，分别开启时钟与日期、天气、日历日程或桌面文件抽屉。选择「自由拖拽排版」调整位置，完成后选择「锁定布局」。需要重新开始时点击「重置微件排版」。四季边框效果可单独关闭。

- **天气** 支持城市名或纬度、经度。查询时会将城市名或坐标发送至 [Open-Meteo](https://open-meteo.com/)。
- **日历** 可按需开启只读联动。授权后可显示今日日程并识别生日与纪念日。
- **桌面整理** 可独立隐藏系统桌面图标和原生小组件。关闭对应隐藏开关即可恢复，也可勾选「退出 Solstice 时自动恢复原生桌面」。切换原生小组件时无需重启 Dock。

## 安装

[下载 2.3.1 通用包](https://github.com/Wjl-99/Solstice/releases/download/v2.3.1/Solstice-2.3.1-macOS-universal.zip) 和 [SHA256SUMS.txt](https://github.com/Wjl-99/Solstice/releases/download/v2.3.1/SHA256SUMS.txt)，在两个文件所在目录运行 `shasum -a 256 -c SHA256SUMS.txt`。退出旧版，解压，将 `Solstice.app` 移到「应用程序」再打开。需要 macOS 13 或更高版本及 Metal，支持 Apple Silicon 和 Intel。应用使用本地临时签名，未经过 Apple 公证。

也可先查看[安装脚本](scripts/install.sh)，再执行本页开头的安装命令。脚本会检查版本、应用标识和签名。旧版正在运行时会提示先退出。脚本不会强制关闭程序、清除隔离属性或修改画廊和录音。已有源码和本地发布包时，可在项目根目录执行以下命令。

```sh
./scripts/install.sh --local dist --verify-only
./scripts/install.sh --local dist
```

Quit the previous version from the menu bar. Verify the [universal ZIP](https://github.com/Wjl-99/Solstice/releases/download/v2.3.1/Solstice-2.3.1-macOS-universal.zip), move Solstice.app to Applications, and click the sun in the menu bar. Enable launch at login once inside the app. Requires macOS 13+ and Metal. The build is ad-hoc signed and has not been notarized.

## 从源码构建

```sh
git clone https://github.com/Wjl-99/Solstice.git
cd Solstice
swift build
swift test
./scripts/bundle_app.sh
open ./Solstice.app
```

开发时可在项目目录运行 `swift run Solstice`。如已有实例在运行，先从菜单栏退出再测试新构建。命令行导出无需退出正在使用的壁纸。

## 使用

- 默认动态模式会在每块屏幕的桌面层创建鼠标穿透窗口。退出时这些窗口消失，露出原系统壁纸。动态模式不写入桌面图片。
- 适中和轻柔的目标帧率分别为 30 和 15 fps。睡眠、显示器关闭、锁屏、切换用户或系统低电量模式会暂停动画，所有暂停原因解除后恢复。
- 切换到静态省电模式会实际设置系统桌面图片，退出后保留该图。默认按小时更新，也可以关闭每小时更新以改为每天更新。系统日期变化、时钟调整、唤醒和每半小时补检都会检查去重键，更新不保证在整点发生。图片保存在 `~/Library/Application Support/Solstice/Wallpapers/`，成功应用后清理超过 24 小时的历史生成文件。
- 展开预览后可调节日期与时刻，或播放昼夜、四季演示。只有“定格此刻”会把预览日期和时间应用到桌面。动态模式定格光照后云、水和微粒仍会运动。“回到当前真实时间”解除定格。
- 导出高清 PNG 会保存选定日期与光照下的 5120 × 2880 画面。动态元素使用固定动画时间以便复现，瞬时水纹和雪花的位置可能与桌面截图不同。

## 真人钢琴录音 · 2.3

首次使用默认暂停，点击菜单栏面板的播放按钮启用，音量默认为 35%。播放、静音与音量独立保存，不更改系统音量。锁屏、显示器休眠、系统休眠和切换用户时暂停，恢复后按原来的播放意愿继续。低电量模式只暂停画面动画。

在「配乐」点击一键下载。也可将自己的录音拖到对应曲目行或点击「选择」。只播放可解码的单声道或立体声录音，空槽位保持安静。预览停留 0.6 秒后选曲，切换时两路录音重叠 4 秒，按等功率曲线调节音量。响度通过多点采样估计。

```sh
./scripts/fetch_media_assets.sh                          # 获取曲库和画作
./scripts/fetch_media_assets.sh winter_night_gymnopedie  # 仅冬夜
./scripts/fetch_media_assets.sh monet                    # 仅画作
```

脚本和应用读取同一份 [清单](Sources/Solstice/manifest.json)。下载来自 Wikimedia Commons 的 MP3 转码及 JPEG，校验 SHA-256 和解码结果。已完成的文件会跳过，失败时可重试。音频在 `~/Library/Application Support/Solstice/Audio/Collection/`。个人文件保存在上一级 Audio 目录，优先于下载版本。支持 MP3、M4A、WAV、FLAC 和 AIFF，直接放入文件夹时使用下表文件名替换扩展名。应用内导入时会保留同名旧录音的备份。

| 场景 | 作曲家与曲目 | 示例文件名 |
| --- | --- | --- |
| 冬夜及蓝调 | Satie · Gymnopédie No. 1 | `winter_night_gymnopedie.m4a` |
| 冬季日间及黄金时刻 | Satie · Gnossienne No. 1 | `winter_day_snow.m4a` |
| 春夏秋黄金时刻 | Liszt · Liebestraum No. 3 | `golden_hour_liebestraum.m4a` |
| 春秋夜及蓝调 | Chopin · Nocturne in E-flat Major, Op. 9 No. 2 | `night_chopin_nocturne.m4a` |
| 夏夜及蓝调 | Debussy · Clair de Lune | `summer_night_clair_de_lune.m4a` |
| 春季日间 | Debussy · Arabesque No. 1 | `spring_day_arabesque.m4a` |
| 夏秋日间 | Schumann · Träumerei, Op. 15 No. 7 | `day_schumann_traumerei.m4a` |
| 圣诞 | Tchaikovsky · Dance of the Sugar Plum Fairy | `special_christmas_nutcracker.m4a` |
| 新年（仅手动导入） | Beethoven · Ode to Joy | `special_newyear_ode_to_joy.m4a` |

### 录音来源

录音不随源码或应用分发。以下为来源页标注的录音许可，点击曲名可查看演奏和授权信息。

- 公有领域：[Gymnopédie](https://commons.wikimedia.org/?curid=3432550) · Robin Alciatore，[Gnossienne](https://commons.wikimedia.org/?curid=12402239) · La Pianista，[Clair de Lune](https://commons.wikimedia.org/?curid=35176940) · Laurens Goedhart，[Träumerei](https://commons.wikimedia.org/?curid=3434462) · Musopen。
- [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0/)：[Liebestraum](https://commons.wikimedia.org/?curid=1066029) · Al Goldstein Collection / Pandora。
- [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/)：[Nocturne](https://commons.wikimedia.org/?curid=45335858)、[Arabesque](https://commons.wikimedia.org/?curid=49096199) · Patrizia Prati，[Dance of the Sugar Plum Fairy](https://commons.wikimedia.org/?curid=94006102) · Jason M. C., Han。

## 合成与时间模型

本地公历提供日期和时刻，八个固定季节锚点按年循环插值，闰日连续映射。日照按北纬 48°、本地 12 点太阳正午估算。月亮采用与太阳相对的艺术化轨迹。这些值不依赖定位，也不代表所在地的天文预报。

CoreGraphics 绘制透明林岸或载入画作，Metal 按需合成山体、雪线和明暗并缓存为纹理。正常实时模式约每分钟更新一次底图，旧纹理在四秒内淡出。实时着色器负责天体、云气、星光、水面、岸灯、微粒与纸纹。桌面、菜单栏和 CLI 共用合成器。

## 无界面导出

```sh
swift run -c release Solstice --export-samples /tmp/solstice-samples-v2
```

CLI 入口跳过 App、桌面窗口与壁纸写入。输出 spring_morning、summer_golden_hour、summer_night_fireflies、autumn_dusk、winter_midday_snow 和 winter_starry_night 六张四季样图，另有 special_christmas_night、special_newyear_night 和 special_anniversary_dusk 三张特别场景。另有两张北欧海岸。已下载莫奈画作时会增加三张欧洲画廊样图，共十四张 5120 × 2880 PNG，会覆盖该目录下的同名文件。


![Winter snow](docs/images/winter_midday_snow.jpg)

## 发布构建

在项目根目录运行 `./scripts/release.sh`，脚本会分别构建 arm64 和 x86_64、合并通用二进制、签名、打包并验证解压后的应用。压缩包和 SHA-256 校验文件保存在 `dist/`。

## License

Copyright © 2026 Wjl-99. Solstice is distributed under the [GNU General Public License, version 3 only](LICENSE) (GPL-3.0-only), without warranty.
