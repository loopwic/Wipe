<p align="center">
  <img src="Wipe/Assets.xcassets/AppIcon.appiconset/Wipe-128@2x.png" width="96" alt="">
</p>

<h1 align="center">Wipe</h1>

<p align="center">
  用来清洁键盘和屏幕的原生 macOS 工具<br>
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="docs/wipe-zh-Hans.png" width="552" alt="Wipe 窗口中的笔记本模型、竖向模式切换条和一分钟计时器">
</p>

Wipe 可以临时屏蔽按键，用纯黑窗口覆盖所有显示器，也可以同时启用两者。选好模式和时长，按 **回车键** 开始。按住 **Esc 两秒** 或点按 **结束清洁** 可提前退出。

## 运行

用 Xcode 27 打开 [Wipe.xcodeproj](Wipe.xcodeproj)，选择 **Wipe** 方案和 **My Mac**，按 **⌘R**。工程自带模型和贴图，无需安装第三方运行库。最低运行版本为 macOS 14，开发和测试使用 Xcode 27.2。需要从 [project.yml](project.yml) 重新生成工程时，运行 `xcodegen generate`。

界面跟随系统语言，支持简体中文、繁体中文、英文和日文。翻译集中在 [Localizable.xcstrings](Wipe/Localizable.xcstrings)。macOS 15 及以上使用 RealityKit 和 Metal 预览，macOS 14 或图形资源初始化失败时使用 SceneKit。macOS 26 及以上使用系统液态玻璃控件。

## 使用

| 模式 | 快捷键 | 清洁期间 |
| --- | --- | --- |
| 键盘 | ⌘1 | 屏蔽内建和外接键盘的按键，鼠标和触控板仍可用 |
| 屏幕 | ⌘2 | 所有显示器呈现纯黑，键盘仍可用 |
| 键盘与屏幕 | ⌘3 | 同时屏蔽按键并覆盖所有显示器 |

点按模型上的键盘、屏幕或掌托即可选择对应模式。也可以点按右侧圆点、沿着切换条拖动，或在模型和切换条上滚动。拖动模型可以旋转，松手后恢复当前视角。双指捏合可以缩放，按 **⌘0** 恢复原始大小。

时长可以选 30 秒、1 分钟、2 分钟或 5 分钟。首次打开默认清洁键盘与屏幕 1 分钟，之后会记住上次的选择。黑屏时，指针与控制栏在静止 3 秒后隐藏，移动指针即可唤回。清洁期间显示器亮度保持不变。

## 权限与限制

仅清洁屏幕无需辅助功能权限。需要屏蔽按键时，请在 **系统设置 → 隐私与安全性 → 辅助功能** 中打开 **Wipe**，然后回到应用重新开始。工程使用本机临时签名，重新构建后可能需要再次授权。

Wipe 仅在屏蔽按键期间使用 Core Graphics 事件过滤器，检测 Esc 的按下与释放。应用不会记录输入内容，也不会联网。电源键、触控 ID 和部分系统按键或手势仍可能生效。过滤器不可用时，应用将取消清洁。休眠、切换用户、隐藏或退出应用时也会恢复。黑屏期间切换到其他应用或更改显示器配置会结束本次清洁。

## 深空黑模型

[机身与接口](Design/MacBookPro14.blend) 以 14 英寸 MacBook Pro 为原型独立建模。模型尺寸为 31.08 × 21.63 × 1.50 厘米，显示区域按 3024 × 1986 的比例制作。键盘使用 78 键 ANSI 布局，圆角、转轴、开孔深度和镜头等细节为视觉估算。

[Blender 源文件](Design/MacBookPro14.blend) 保留 129 个对象，包括逐个建模的键帽、接口部件、转轴、触控板、灵动岛及独立的屏幕玻璃。贴图路径相对于工程目录，移动源文件时请保留同级的 `Design` 和 `Wipe` 目录。[USDZ](Wipe/Studio/MacBookPro14.usdz) 按 21 组材质合并网格，内嵌键帽、扬声器和屏幕图案。应用另外加载 [Studio](Wipe/Studio) 内的材质贴图和摄影棚环境，单独查看 USDZ 时光照和反射会有差别。

- [StudioModel](Wipe/Rendering/StudioModel.swift) 分别处理阳极氧化铝、微凹键帽、触控板、镜头、玻璃和发光层。机身以深黑色金属为底，叠加一层较弱的表面反射。喷砂法线和粗糙度使用第二套 UV 坐标，576 × 400 的贴图沿两轴各重复四次，机身上的采样密度相当于 2304 × 1600。该数值只描述渲染细度，不代表实际加工目数。接触阴影仍使用整块机身的独立贴图，玻璃触控板保留平滑反射。机身上缘和触控板开槽的倒角使用较暗的金属材质。Touch ID 采用与键帽相同的底色，保留较窄的反光。
- 七个接口由开孔、内衬和暗色内腔组成。HDMI 下部收窄，USB-C 与 HDMI 的舌片位于开口内侧。两边的散热槽沿机身底面圆弧切入，槽壁与底面保持相同曲率。
- Blender Cycles 烘焙掌托、键盘凹槽和接地阴影。环境光使用自制的浮点 HDR 全景图。几组倾斜的柔光箱分别照亮掌托、侧壁和倒角。预览中的金属和玻璃反射随视角变化。表面使用烘焙遮蔽，避免阴影贴图在键缝和掌托产生闪纹。屏幕外壳、密封圈与盖板玻璃沿同一截面衔接。面板、黑边和镜头组件共用轮廓边界。键帽与键盘底板使用相同的黑色基材，键缝明暗来自底板的接触阴影，只有字标发光。一体式转轴盖高出机身 0.35 毫米，低于屏幕下沿。屏幕下沿的金属反射通过随高度变化的遮蔽贴图逐渐减弱。
- [StudioRenderer](Wipe/Rendering/StudioRenderer.swift) 使用 RealityRenderer 输出线性浮点画面。[Metal 着色器](Wipe/Studio/Resolve.msl) 在交互时对每个输出像素进行四次双线性采样，同时过滤颜色和透明度。小窗口渲染宽高最高为原生像素的 1.5 倍，窗口变大后逐步减少额外采样，不低于原生分辨率。停稳时，同一机位的八个亚像素样本在浮点缓冲区合成，避免混入上一帧。屏幕发光层在最后一次采样后单独合成。各视角都将像素反投影到面板平面，按屏幕圆角与灵动岛轮廓计算覆盖率。玻璃反射和镜头由 RealityKit 渲染，壁纸的过滤范围限定在显示区域内。着色器同时处理高光、sRGB 转换和放大时的透明渐隐。着色器在应用内编译。构建应用不需要单独安装 Metal Toolchain。
- [StudioCamera](Wipe/Rendering/StudioCamera.swift) 负责视角、构图和点按命中检测。在“屏幕”模式下，镜头正对屏幕，减少细边跨越像素列造成的明暗跳变。[MetalPreview](Wipe/Views/MetalPreview.swift) 在首次显示、窗口尺寸变化和交互时提交画面。同一刷新周期的指针更新合并处理，目标上限为 60 帧每秒。拖动中停顿 120 毫秒会精细渲染一次当前角度。窗口完全被遮挡时暂停提交，松手或切换模式的过渡完成后停用显示链接。

### 重新制作资产

日常使用 Xcode 直接构建即可。只有修改几何或贴图时才需要 Python 3.13、Blender 的 Python 模块及 [制作依赖](Design/requirements.txt)。从工程根目录运行以下命令会重新生成并覆盖 Blender 源文件、USDZ 和程序生成的贴图。先另存手工调整过的版本。

```sh
python3.13 -m venv build/authoring
build/authoring/bin/python -m pip install -r Design/requirements.txt
build/authoring/bin/python Design/build_model.py build/work
xcrun usdchecker Wipe/Studio/MacBookPro14.usdz
```

在 Apple Silicon Mac 上可以独立导出七张预览图，检查主视角、键盘、屏幕、左右侧面接口、放大渐隐和键帽近景。预览程序复用应用的渲染代码，并在透明区域下方添加深色底。

```sh
mkdir -p build
xcrun swiftc -swift-version 6 -default-isolation MainActor -target arm64-apple-macos15.0 -parse-as-library \
  Wipe/Session/Cleaning.swift Wipe/Rendering/*.swift Design/RenderPreview.swift -o build/RenderPreview
build/RenderPreview build/Previews
```

## 检查

在本目录运行以下命令即可编译并执行测试。

```sh
xcodebuild -project Wipe.xcodeproj -scheme Wipe -destination 'platform=macOS' -configuration Release build
xcodebuild -project Wipe.xcodeproj -scheme Wipe -destination 'platform=macOS' test
```

测试使用替身验证权限失败、计时、Esc 长按、中途取消以及资源释放，另检查按键排布、灵动岛位置、深浅色窗口布局、时长菜单的选项与点击范围、轮播指示器与模型的间距、滚轮连续翻页和触控板惯性处理、USDZ 尺寸、接口方向和三种视角的点击区域。macOS 15 以上有 Metal 设备时还会以不同尺寸渲染画面，验证深空黑掌托的明暗分布、喷砂与玻璃表面细节差异、斜边覆盖率和发光层，并检查两种渲染质量下的放大渐隐、正视图边缘覆盖率、反光均匀度、屏幕内沿过渡宽度和底边在转轴内外的高度差。另检查斜视图屏幕下沿的混色宽度、指纹键亮度、掌托高光、散热槽与 SD 卡槽的暗部，以及键帽与底板的基色和反光参数。测试套件不会自动申请辅助功能权限或屏蔽真实键盘。实机验收还应覆盖物理键盘、触控屏擦拭和多屏插拔。

## 许可证

[MIT](LICENSE) © 2026 loopwic
