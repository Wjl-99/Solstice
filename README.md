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

## 合成与时间模型

本地公历提供日期和时刻，八个固定季节锚点按年循环插值，闰日连续映射。日照按北纬 48°、本地 12 点太阳正午估算。月亮采用与太阳相对的艺术化轨迹。这些值不依赖定位，也不代表所在地的天文预报。

CoreGraphics 绘制透明林岸与教堂，Metal 按需合成山体、雪线和明暗并缓存为纹理。正常实时模式约每分钟更新一次底图，旧纹理在四秒内淡出。实时着色器负责天体、云气、星光、水面、暖窗、微粒与纸纹。桌面、菜单栏和 CLI 共用合成器。

## 无界面导出

```sh
swift run -c release Solstice --export-samples /tmp/solstice-samples-v2
```

CLI 入口跳过 App、桌面窗口与壁纸写入。输出 spring_morning、summer_golden_hour、summer_night_fireflies、autumn_dusk、winter_midday_snow 和 winter_starry_night 六张 PNG，覆盖该目录下的同名文件。


![Winter snow](docs/images/winter_midday_snow.jpg)

## 发布构建

在项目根目录运行 `./scripts/release.sh`，脚本会分别构建 arm64 和 x86_64、合并通用二进制、签名、打包并验证解压后的应用。压缩包和 SHA-256 校验文件保存在 `dist/`。

## License

Copyright © 2026 Wjl-99. Solstice is distributed under the [GNU General Public License, version 3 only](LICENSE) (GPL-3.0-only), without warranty.
