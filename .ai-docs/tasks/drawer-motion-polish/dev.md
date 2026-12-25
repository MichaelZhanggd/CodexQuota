# Dev 第 1 轮｜上下抽屉动效优化

基线 c065c237eec7e5073ba9b3cb87cd98b32a4625b9，独立分支 feat/drawer-motion-polish，先阅读 PROJECT、PM/Research 与前四项验收文档，按 AC 实施。替换旧的瞬时窗框跳变＋独立 SwiftUI 淡入，仅调动效，不改变三行、设置及数据采集功能。

- **AC-1**：DrawerMotion 单调缓动（带轻微起步速度、零结束速度，无超调），额度开/合 200/150ms、设置 245/180ms，按剩余距离缩短反向时间。DrawerAnimator 使用主线程、单调 systemUptime 与唯一 60Hz 请求计时器，同一次采样更新真实 NSPanel frame 与 DrawerReveal；DrawerClip 保持内部原生视图正常尺寸，直接以同一采样裁切，而非缩放或独立淡入。退场内容继续呈现到裁尽。独立离屏原生帧证明窗口/内容共拍，不代表实际显示器帧率。Reduce Motion 首次及动画途中切换立即到位。
- **AC-2**：DrawerGeometry 端点公式保持不变，DrawerReveal 从唯一逻辑 B 派生。正常上展 72pt、下展最高448pt；底缘限制 M=160、H 与旧逻辑一致，屏幕空间不足时随窗口高度按比例退让（F=50、H=160 的真窗口中途采样也验证）。原面板的绝对不动行与边缘位置误差≤1pt。B、吸附记忆、持久化键和 12pt 偏移不改。屏幕/目标移动从最新 B 派生，不用展示框反推；可用空间不兼容时即刻安全归位。
- **AC-3**：逻辑目标与呈现状态分离；半途反向直接保留上一呈现采样（无头帧回跳），最近请求胜出，十次快速交替、25%/60% 中断路径验证。同侧直接重新分配72pt，不经过收起框；上下切换先连续归 B 再向另一边展开。普通重复请求/轮询不重启动画；主 RunLoop 真计时器走完并释放；睡眠/隐藏/退出/拖动/屏幕安全路径可取消并归位。
- **AC-4**：DrawerClip 退场或未完全显示时禁用原生命中与辅助表单操作，保留三行入口可随时反向和切换；原四点手势分流、先缩回 B 再自由拖动、锁定一次横摇、菜单先取原始屏幕坐标、Control-click/外部点击/Esc/失焦仍在原路径。设置原生下拉/Tracking/Esc/Cancel/内部滚动/固定完成/假登录与退出/持久化替身均复验，无新增授权。右键、拖动与需要可靠屏幕坐标的路径即时归位；普通开合/外部关闭动画化。
- **AC-5**：Mac 实际自检 `swift test` 49 XCTest / 0 failures（45旧项全保留＋4新增 DrawerMotionTests）；`./scripts/build.sh --universal` 通过，`codesign --verify --strict` 通过，lipo x86_64 arm64。以产物入口 `--render-previews "$PWD/dist/motion-previews"` 运行 17 张既有合成预览＋20 张动效采样图，四组原生合成检查全部 PASS：

```
PASS: expanded Session/Weekly native right-click menu, Control-click drawer, external pass-through, collapsed and AX menu
PASS: inline row hit testing, upward layout/return, direct switch, focus/AX, locked/free drag, monitor lifetime and top clamp
PASS: downward settings (fixed heads/full/partial, minimal bottom retreat), upward Session/Weekly unchanged, drag from B and native controls/menu/scroll/footer/fixtures
MOTION session open frames 116.0,131.0,156.0,178.0,188.0
MOTION weekly open frames 116.0,131.0,156.0,178.0,188.0
MOTION settings open frames 116.0,209.0,360.0,502.0,564.0
PASS: production motion window/clip samples, screen-space row anchors, retiring input, reversal, direct/cross switch, moving target, Reduce Motion, drag and real RunLoop timer
```

0/25/50/75/100% 对应实际离屏 AppKit 窗口和 NSHostingView 真实裁切；各额外可见高度与窗口增高误差≤1pt。对 Session 及设置的开/合连续帧做了图组，README 已附链接并明确合成采样：`docs/images/motion-session-frames.png`、`docs/images/motion-settings-frames.png`。两组已肉眼检查对齐、字形及缩进，使用合成额度与设置数据。

本地 AI 仍需真实鼠标、实际显示器帧率/人眼观感、连点与跨 App 焦点、真实系统下拉跟踪、原生菜单、屏幕多缩放/多显示器、系统 Reduce Motion 与 VoiceOver、Intel/macOS13 运行验证。此次仅隔离离屏合成及编译，不读取真实额度/偏好，不操作真实桌面或正在运行的安装版。待独立 QA、PM 终验通过后执行实际分支 push 并核对远端；保留五个未合 main 的任务文档，不混改旧分支、不安装。
