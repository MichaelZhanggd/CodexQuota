# 独立 QA｜第 1 轮
候选产品 6dd92ca2fb2a805aff1a891521db1b45e26c2e2e。**FAIL，1 项已证实阻断（QA-01，AC-4），退回 Dev。** 新动效及几何主路径通过；退场存活的原生控件仍可经已持有的 AX 引用执行动作。

## QA-01：退场期间原生控件的旧辅助功能引用仍触发动作
- 合成设置正常全开后，开始收起：逻辑 drawer.section=nil、视觉设置仍保留至裁完（符合设计），此时 ClippedDrawerHost.clipAcceptsInput=false。独立临时源码副本在真实生产 MotionPreviewChecks 的关闭入口（try click(.settings) 之后、第一帧裁切前）查找仍在 host 中的 NSButton“收起到菜单栏”，只设置假 model.onDismiss 计数器，然后调用该真实原生对象的 accessibilityPerformPress()。
- 实际日志：QA RETIRED AX false 1 true。三个值分别为 accessibilityPerformPress 的 Boolean 返回值 false、假 dismiss 回调执行次数1、button.isEnabled=true。虽 API 返回 false，原生 target/action 已发生。外围 hitTest 拒绝和 accessibilityChildren 空数组只能防从树获取新命中，不能使已被辅助技术持有/已获焦的原生引用停止执行。未真收起用户面板，假回调无外部操作；没有执行真实系统动作、VoiceOver 或跨进程 AX。
- AC-4 与设计明确要求退出内容从开始退出即不接受输入或辅助表单操作；这种滞留动作会让本应关闭的设置继续改配置/触发隐藏甚至其他动作。建议实际原生 Coordinator/target-action 入口同步检查其所属设置 section 仍为逻辑目标、呈现可交互且未退场（同时更新 native disabled/AX；仅等 SwiftUI 下一轮渲染禁用不够）。确保合法已完全展开动作及菜单 tracking 后的选择不被误拦截。补旧 AX 引用在关闭起点、中间帧、切到另一 section 时不会触发假副作用的回归，正常全开对应动作须仍成功。

## 已独立复验
- AC-1：实际 swift test 49/49，0 failures，./scripts/build.sh --universal、lipo x86_64 arm64、codesign --verify --strict 成功；x86_64 架构弃用警告未影响产物。独立生产 --render-previews 完成17份既有+20份动效合成图，4组原生入口 PASS。开帧实际高度 Session 和 Weekly 为116/131/156/178/188pt，设置116/209/360/502/564pt，关帧采样保留内容直至0；肉眼复核方向/帧图，原字形与控件比例稳定。
- 另在隔离临时源码副本给生产 tick 后增加无等待的 layoutSubtreeIfNeeded/displayIfNeeded、11ms后测量，再执行原45ms稳定采样。该路径所有测试采样中实际 clip 可见总高与 window.frame 增高均未超出1pt，四组通过。此为离屏真实视图同步证据，不是显示器帧率或实际桌面手感测量。
- AC-2：核对真实 frame 端点由当前逻辑 B 与旧 DrawerGeometry 推导。原生 screen-space 行锚点/72pt 上展/448pt 下展、底缘限高和最小退让/目标移动/负坐标测试通过。持久化键、AttachmentMemory、旧偏移、设置回调仍不用展开框反推或保存。
- AC-3：确定性单调时钟、逆向从上一呈现值开始、十次快速重定向、同侧保持72pt总高、跨侧经B、重复请求不重启/更新目标位置、减弱动态中途立即归位、真实 RunLoop timer 结束释放状态均通过。静态核对隐藏/睡眠/退出/屏变即时路径；未宣称实际系统事件实测。
- AC-4 除 QA-01：真实离屏四点拖动阈值及按压分流、动画退出过程中自由拖动从 B+鼠标 delta、锁定一次反馈、原坐标右键/Control-click、外部透传、三态/原生控件、菜单保护、短屏滚动到页脚、完成与假登录/退出及旧偏好回归通过；新剪裁容器禁用 hitTest 成立，但原生旧 AX 引用仍见上述缺陷。
- AC-5：README 含合成帧图；git diff c065c23..HEAD --check 通过。未推送；待修复 QA-01、再次独立验收及 PM 终验。未读真实额度、现有 App 偏好或操作实际安装版。

## 本地 AI 验收交接清单
1. 先 swift test、./scripts/build.sh --universal、lipo/codesign，以 --render-previews <临时目录> 复现17+20合成图及4组入口；勿启动 --check-quota 或干扰已安装 App。
2. 在允许的隔离桌面真实点击观察 Session/Weekly 向上、设置向下的开合/反向/连点/跨侧与底边退让，收起回逻辑 B，视觉手感/真实显示器掉帧、实际屏幕刷新率未测。用户启用减少动态后即时稳定，动态开关中断与滚动/固定完成保持。
3. 用真实鼠标及键盘验证过渡中的按压/拖动/锁定反馈、实际菜单 popup/原生选择器跟踪与取消/外部焦点、睡眠和多屏移动；未测试真实跨进程事件。修复后重点用已聚焦的设置控件尝试退出中 AX 操作，必须无真实副作用；完整 VoiceOver、Intel/macOS 13、缩放尚待本地 AI 验收。
4. 只用假额度与替身系统动作/临时偏好，不申请额外隐私权限，不测试真实登录项或实际退出。

QA 释放仓库槽给 Dev 修复；本轮仅写 QA 文档，不安装/推送/合 main。

# 独立 QA｜第 2 轮
复验产品提交 42c81bdff91c986b43e4f473121e0b8f3303801f。**PASS（开发分支交付门禁）；QA-01 关闭，0 项已确认阻断。**

- 静态核对实际 SettingsInputGate：Coordinator 在原生 action 入口同步检查当前 settings section、完整正高度呈现、所属 settingsGeneration、native enabled 及实际 clip 祖先的输入状态；所有按钮、分段、开关和选择器均覆盖；Picker 的 mouseDown/performClick/keyDown/menuWillOpen 也门禁。退场不等待布局即拒绝 action，布局后原生控件禁用；重开使原生控件身份及代际更新，旧引用不能借反向重开获得权限，ScrollView 身份保持不变。
- 独立执行当前生产原生预览入口，原 QA-01 确切 retained NSButton.accessibilityPerformPress 路径和9个真实存活 NSControl/原 target 经 NSApp.sendAction 检查均通过：设置关闭第一刻、60ms中途、快速反向/重新全开、切到 Weekly 首刻/中途无假 dismiss、主题/间隔/登录/上下文/系统动作副作用；原控件已禁用，新 Done 的原生 AX 动作仍正常，旧菜单关闭回调无污染。日志 PASS: retired original AX and native targets, reverse/reopen and cross-section input guard。
- 另在隔离临时副本独立加强同一生产路径：重新全开后先让新的原生自动刷新 NSPopUpButton 开始 menuWillOpen 保护，再调用旧 popup 延迟 menuDidClose；结算后新追踪仍有效，实际新 control 通过 NSApp.sendAction 选择另一个刷新档位成功，恢复临时值并正常关闭新追踪/无保护泄漏。日志 QA PASS: stale popup release cannot end fresh tracking; fresh native action accepted；进程退出0，未在真实桌面打开菜单。
- 独立复跑 swift test 49/49，0 failures；./scripts/build.sh --universal、lipo x86_64 arm64、codesign --verify --strict 通过，git diff c065c23..HEAD --check 成功；--render-previews 确认全部37图（17+20）生成，4组原有入口加退场回归 PASS。每一确定性 tick 在0/11/45ms的原生窗口与裁切检查通过，三组开帧高度保持旧结果，原方向/锚点/重定向/同侧切换/跨侧/拖动/减弱动态以及原设置功能通过合成回归。x86_64工具链弃用提示未影响双架构产物，Intel本机未实测。
- 上轮本地AI验收清单依然适用，新增重点：真实辅助技术在设置退场时已获焦的旧原生控件不得产生动作，快速反向后只允许新视图操作；真实系统 Picker 追踪、跨应用焦点/鼠标、动画观感/实际刷新率、滚轮/减弱动态、多屏/VoiceOver/Intel/macOS13 未在正在使用的桌面验证。未读真实额度或已有应用偏好，不执行真实登录项、退出或安装。

QA 释放仓库槽给 PM 终验；本轮仅更新本文件，Dev 最终提交、推送和按用户明确授权另行安全安装。
