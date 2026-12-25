# 第 1 轮 · 抽屉动效参考 / Research

基线：`fix/settings-drawer-downward` 远端与本地 `c065c237eec7e5073ba9b3cb87cd98b32a4625b9` 一致；工作分支 `feat/drawer-motion-polish`。只调研，不推送、发布或修改安装版。已读 PROJECT、历次抽屉需求和基线实现。

## 问题不是速度，是窗口和内容没有一起走

`AppDelegate.syncDrawer → renderFrame` 计算最终 displayFrame/高度后立即 setFrame；`QuotaView.swift` 与 `ResetDetail.swift` 各自 onAppear 只做 0.18s easeOut 淡入。因此现状是外框先跳大、内容才出现，收起时内容直接卸载。仅调 0.18s 不会改变这个断层。Session/Weekly 共用上方 72pt 空间，设置往下（最高 448pt），折叠锚点 B=296×116pt。保留端点几何和实际控件，不将额度、上下文、设置重新做成两个浮窗。

## 范式及来源（借鉴原则，不复刻代码或声称测量过系统时长）

- [Apple HIG · Disclosure controls](https://developer.apple.com/design/human-interface-guidelines/disclosure-controls)：macOS 存储面板通过 Save As 旁的披露按钮在原处展示更多信息；Keynote 导出面板原地展开高级选项。值得借的是入口与补充内容相邻、动作后仍找得到入口，不是把本产品做成另一个 sheet。
- [Apple WWDC23 · Animate with springs](https://developer.apple.com/videos/play/wwdc2023/10158/)：[Explore SwiftUI animation](https://developer.apple.com/videos/play/wwdc2023/10156/) 对中断时的连续性、零回弹与动感作区分。小浮窗读数字且会贴边，采用无越界回弹、减速到站的观感，不借鉴玩具式弹簧。系统较新的 .smooth 不是满足 macOS 13 的必要条件。
- [AppKit · setFrame(_:display:animate:)](https://developer.apple.com/documentation/appkit/nswindow/setframe(_:display:animate:)) / [animationResizeTime(_:)](https://developer.apple.com/documentation/appkit/nswindow/animationresizetime(_:))：原生窗口可自动插值，但系统有自己的 resize 时长；与 SwiftUI 第二套动画并行，不会自动成为共享的时间线。
- [AppKit · accessibilityDisplayShouldReduceMotion](https://developer.apple.com/documentation/appkit/nsworkspace/accessibilitydisplayshouldreducemotion)：读取用户偏好，并可通过 workspace 通知响应运行中的变化。此项目宁可直接就位，也不要只关文字淡入却仍滑动整个窗口。

## 备选与推荐

1. **推荐：窗口和内容共享一条暂态时间线，按行裁切展开。** 单调无超调曲线，起步即响应、末段轻轻停住；收起动作时间比展开短。Session/Weekly 首选开 200ms、关 150ms；设置面积大，开 245ms、关 180ms。这些是本产品调校起点，不是 Apple 参数。可用无过冲的缓出或限幅临界阻尼；不要把精确复制弹簧曲线当作验收条件。无需增加依赖或永久运行的计时器。
2. **系统窗口自动调整 + 轻淡入。** 代码少，但很难保证外框、裁剪、失焦与半途逆转完全同拍，且不能解决关闭时控件提前卸载。不推荐作为默认。
3. **即刻定位、无平移。** 恰当的“减弱动态效果”路径，默认使用会丢失抽屉滑出的连续感。不要把不动的透明通高窗口当作裁剪技巧：其透明区域可能遮住 Codex 的点击。

### 视觉和交互边界

- 每一帧由同一个已呈现的几何值同时更新 panel frame、抽屉可见高度/裁切。原生字形和控件保持完整比例，不缩放/挤扁文本或逐控件飞入，轻微同步显隐可选。退出内容保留到裁切结束，开始退出即不抢点击和辅助焦点。剩余基础行稳定，只有原设计要让位的行移动。
- 新点击以屏幕上当刻位置为起点，取消旧完成回调，最后一次请求获胜；同一行反向不回到起点重播。Session⇄Weekly 空间相同，避免先全收再弹开；跨上下方向可经 B 换面，不叠两个真实可交互抽屉、不卡一拍。逻辑选中与视觉退场分离，耽搁真实选择器/菜单的风险应靠事件保护而不是动画延时规避。
- 重用 DrawerGeometry 端点：设置有充足下方空间时上边缘和三行不漂移；下方有限时仍须裁切/保留滚动，确实不足 160pt 才最少上移。Session/Weekly 不因美化改方向。B 继续是唯一持久化锚点；拖动/菜单等需要同步坐标的操作可立即终止并归位，再按原屏幕点处理。轮询、倒计时及捕捉目标变化不应重新启动同一个动效。
- 择单调时间驱动；事件追踪不应把应用拖入忙循环。切换 Reduce Motion（含动画中切换）应立即准确就位。不要用“合成帧”声称真实屏幕稳定 60/120fps。

### 给 PM/QA 的可测建议

1. 合成时钟采样 0/25/50/75/100%：至少两个不同中间窗口和内容高度、开关单调、不越端点；窗口裁切与同一帧内容高度误差 ≤1pt，终点恢复到基线几何。正常展开/收起均验证；保留中间帧或短动图供用户看片，可选。
2. 在 25% 与 60% 处反向、快速点击 10 次、同侧和异侧互切、退出/失焦期间切换，确认切换首帧位置跳变 ≤1pt，最后状态/交互与锚点正确，结束无陈旧回调/闲置计时器。设置滚动/下拉追踪、控件裁切后命中、右键原点、自由拖动和锁定反馈分别复测。
3. 充足/部分空间/底边/超小屏/负坐标和移动目标检查；不断切换不写中间持久化位置，不重启更新/倒计时。减少动态走无滑动路径；用隔离合成数据，明确区分自动几何与真实桌面观感、VoiceOver、Intel/macOS13 手验。
