# 星轨

星轨包含独立的 macOS 动态桌面应用和屏幕保护程序。每台显示器可以单独选择画面。两者共用 Swift 与 Core Animation 绘制的星空、流星和时钟，运行时不需要网络。

![星轨预览](Preview/XingGui.png)

[播放 8 秒动态预览](Preview/XingGui.mp4) · [查看背景原画](Resources/Twilight.png) · [屏保性能记录](PERFORMANCE.md)

从中心沿金色横线读出年、月、日、星期、时、分、秒。使用系统时区、公历和 24 小时制。日期圈按当月天数切换，唤醒后直接对齐当前时间。系统开启「减少动态效果」时，时间直接跳到新刻度，星光停止运动。

## 运行

双击 `dist/星轨.app`。初次打开只显示预览，不会修改系统壁纸或锁屏偏好。1.4 会沿用 1.2 和 1.3 的分屏设置，原来选「数字时钟」的显示器自动切换为「翻页时钟」。升级时请先退出旧版桌面应用。

- **全屏预览**　点击标题栏按钮或按 ⌘F，按 Esc 返回窗口。
- **启用动态桌面**　默认只在主显示器的桌面图标下方显示。菜单栏星光图标可以切换到「动态桌面 · 所有显示器」、打开预览、停止动态桌面或退出。
- **退出**　点击菜单栏星光图标，选择「退出星轨」。应用的桌面窗口随即消失，原壁纸仍会保留。应用不会把自己添加到登录项。

## 多显示器（1.4）

打开「星轨」后，点标题栏的「分屏设置…」或按 ⌘,。每台显示器的下拉菜单都能选择以下三种画面。中文轮盘和纯动态星空使用暮色背景，翻页时钟使用纯黑背景。

- [中文轮盘](Preview/XingGui.png)　显示中文日历和旋转的时间环。
- [翻页时钟](Preview/Digital.png)　黑底白字，按 24 小时制显示时、分、秒。只有读数变化的牌面会翻动。竖屏时从上到下排列，开启「减少动态效果」时直接切换。可[播放 6 秒跨分钟预览](Preview/Digital.mp4)。
- [纯动态星空](Preview/Sky.png)　保留人物、星光和流星，隐藏时钟。

![三块显示器的分屏设置](Preview/Displays.png)

点「保存并启用全部屏幕」即可在所有扩展显示器上启动动态桌面。点「保存」会记住偏好并刷新正在运行的桌面，保留当前启用范围。标题栏中的「预览」下拉菜单只切换预览对象。

初次使用时，主屏显示中文轮盘，其余显示器从左到右依次分配翻页时钟、纯动态星空，超过三屏后循环。点「推荐排列」可按当前排列重新分配，保存后生效。星轨优先按显示器 UUID 保存选择，断开再接入后会自动恢复。系统未提供唯一 UUID 时会借助显示器编号，编号变化后可能需要重新选择。

桌面和屏保都用 `ScreenSaverDefaults` 读取 `local.xinggui.saver` 下的设置。若系统把屏保偏好隔离，打开系统设置中「星轨」的屏保选项，再保存一次。屏保缩略图展示主屏。独立画面需要扩展显示模式，且 macOS 要为每台显示器分别加载可区分的屏保视图。系统镜像或只提供一个画面时，星轨无法独立控制其他屏幕。

## 屏保和锁屏

1. 在预览窗口点击「安装屏保…」，也可双击 `dist/星轨.saver`。按 macOS 提示安装，建议只为当前用户安装。
2. 在系统设置中搜索「屏幕保护程序」，选择「星轨」并预览。若列表暂未更新，可重新打开系统设置。
3. 在系统设置的「锁定屏幕」里设置闲置多久后启动屏保。让屏保启动时间早于关闭显示器的时间。希望启动屏保后需要密码时，可把要求密码的时间设为「立即」。
4. 想主动触发时，可以在系统设置的「触发角」中为一个角指定「启动屏幕保护程序」。

屏保由 macOS 启动和停止。安装后，桌面应用无须常驻。此项目不接管密码输入、开机登录、FileVault 解锁或手动锁屏界面。按 ⌃⌘Q 时看到的画面由系统决定。应用内的全屏预览只用于看效果，不会锁定电脑。

### 屏保资源使用

1.4 让轮盘和星空在同一宿主进程共享背景，纯星空无需文字和表盘资源，翻页时钟无需背景。最后一块使用相应资源的屏幕停止或休眠后，星轨释放图层和图集。唤醒后按当前时间重建。只需锁屏时显示星轨，可以退出动态桌面应用，保留系统壁纸。详见[三屏测试和复测方法](PERFORMANCE.md)。

## 从源码构建

本机产物面向 Apple 芯片。构建脚本使用当前 Mac 的架构、macOS SDK 和本机临时签名，最低部署目标为 macOS 13。准备好 Xcode 或含 Swift 编译器和 macOS SDK 的命令行工具，在本目录执行以下命令。

```sh
./build.command
./Tests/run.sh
```

双击 `build.command` 也可构建。它会重新生成 `dist` 中的应用和屏保，以及 `build` 中的图标和预览工具。发布给其他 Mac 前应单独处理发行签名和公证。源码和插画均包含在项目中。

## GitHub Actions 自动打包

`.github/workflows/package.yml` 会在 `main` 分支推送、Pull Request 和手动运行时构建并上传 ZIP 构件。推送形如 `v1.4.0` 的 Tag 时，还会自动创建 GitHub Release，并附上包含 `星轨.app` 和 `星轨.saver` 的压缩包。工作流使用 macOS Runner 和临时签名，正式发布前仍需按发行要求处理签名与公证。

| 文件 | 用途 |
| --- | --- |
| `Sources/Core/ClockTime.swift` | 中文数字、日历和时区 |
| `Sources/Core/ClockFace.swift` | 六个时间环、金色刻度、进位动画 |
| `Sources/Core/DisplayStyles.swift` 与 `DisplayPanel.swift` | 识别显示器、保存设置和分屏选项面板 |
| `Sources/Core/DigitalClock.swift` | 黑底翻页时钟、上下翻片、转轴和光影 |
| `Sources/Core/Graphics.swift` | 文字纹理与绘图函数 |
| `Sources/Core/TexturePack.swift` 与 `Tools/Bake.swift` | 构建时生成背景、表盘和字形，运行时按需共享 |
| `Sources/Core/NightSky.swift` | 星图、流星、手心光点和粒子 |
| `Sources/Core/Scene.swift` | 按窗口比例适配表盘与背景 |
| `Sources/App` | 预览、菜单栏、桌面窗口与多屏切换 |
| `Sources/Saver` | ScreenSaverView 入口 |
| `Resources/Artwork.md` | 背景生成方式和完整提示词 |
| `Tests` | 时间、尺寸、动画测试及独立屏保加载测试 |

修改图案可替换 `Resources/Twilight.png`，同时在 `NightSky.swift` 中按原画像素更新 `size` 和 `hand`。坐标原点在左下。修改后重新构建，退出旧应用后打开新版本。若已安装屏保，需要再安装更新的屏保。

## 重新导出预览

构建后的 `build/Render` 与应用使用同一套渲染逻辑。示例视频选取跨分钟的固定时间段，应用和屏保实时读取系统时间。

```sh
build/Render 1600 1000 Preview/XingGui.png
XINGGUI_STYLE=digital build/Render 1600 1000 Preview/Digital.png
XINGGUI_STYLE=sky build/Render 1600 1000 Preview/Sky.png
mkdir -p build/flip-frames
XINGGUI_STYLE=digital build/Render 1920 1080 build/flip-frames 180 30
ffmpeg -framerate 30 -i 'build/flip-frames/%05d.png' -frames:v 180 -c:v libx264 -pix_fmt yuv420p -crf 16 -movflags +faststart Preview/Digital.mp4
mkdir -p build/frames
build/Render 1600 1000 build/frames 192 24
ffmpeg -framerate 24 -i 'build/frames/%05d.png' -c:v libx264 -pix_fmt yuv420p -crf 16 -movflags +faststart Preview/XingGui.mp4
```

视频合成需要 FFmpeg。翻页视频使用离屏 Metal 渲染，保留实际运行时的透视、阴影和回弹。
