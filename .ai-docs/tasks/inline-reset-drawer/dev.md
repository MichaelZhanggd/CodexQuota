# Dev 第 1 轮：同面板行内抽屉
基线 7ceaa747748583bb2a7eb335bd7edb111b166f05。读取 PROJECT、当前 PM 及历史 PM/Dev/QA，保留 32 项旧回归；先添状态/几何/监视器测试（基线无法编译新接口），再实现，最后用实际视图离屏事件自检。没有安装、操作或退出真实 App，也未读取实际额度。

| AC | 实现、自检 |
| --- | --- |
| AC-1 | 同一 296pt 宽的圆角 QuotaPanel 内插入固定 72pt 高重置详情；收起保持 296×116pt，展开 296×188pt。Session 展开时只将 Session 上移，Weekly 及上下文位置不动；Weekly 展开时前两行让位。高亮触发行，浅深色淡底细边框、文字紧凑层级、每秒文案不变高。去掉独立 NSPopover；详情淡入 0.18 秒，收起直接复原位置，避免动画队列/轮询打断拖动；减少动态时即时显示。 |
| AC-2 | ResetDrawerState 单选，切另一行只有一次状态变更；重复点、点击外部、实际应用切换/失焦、Space 切换、睡醒、菜单、设置、隐藏/退出等收起。仅展开时安装一对 local/global 鼠标监视器；无外部键盘监听或位置记录，local Esc 仅在收到自身事件时处理。点击抽屉内不收起；不激活 App。合成测试直接调用模型真实关闭判定与监听生命周期，未把其算作跨进程监视实测。 |
| AC-3 | AppDelegate 逻辑 B 始终 116pt；渲染框独立由 DrawerGeometry 推导，顶部高度不足仅移动暂时呈现框并 clamp，关闭读取当下 B；附着轮询重算 B，持久化、退出、attach/detach 仅使用 B。测试往返、两种状态、负坐标、四边/目标移动及屏顶约束。 |
| AC-4 | 保留原 4pt 状态机，锁定时先收起再反馈一次横摇、无重写锚点；自由态越阈值先收起，用恢复后的真实基准原点 + 鼠标位移拖动，松手用 116pt 逻辑框匹配边缘。原生离屏流程用两行的左/中/右六个 hitTest 测试开关/切换，确认详情区域不被行覆盖、锁定横摇触发一次、屏顶被 clamp 仍从 B 拖动。上下文与原设置仍保留；真实焦点/减弱动态仍待当地人工核对。 |
| AC-5 | 直接读当前选中 bucket 对应 primary/secondary 的 resetsAt，每秒更新、精简距重置和本地时刻，未知/到期/过期状态明确。AX 行状态（展开/收起）和值同步，执行 action 走同一模型；展开详情有组合标签和值。新增跨额度类型/周期截止测试。 |
| AC-6 | README 改为行下抽屉与外部点击说明，附浅色 Session、深色 Weekly 原生合成图；历史任务文档保留。 |

## 自检证据
- `swift test`：38 个 XCTest，0 failures（32 旧项 + 6 新项）。
- `./scripts/build.sh --universal`：构建成功；lipo 返回 x86_64 arm64，`codesign --verify --strict` 通过；Intel/macOS 13 未实际运行。
- `"dist/Codex Quota.app/Contents/MacOS/CodexQuota" --render-previews "$PWD/dist/drawer-previews"`：15 份合成状态，PASS: inline row hit testing, upward layout/return, direct switch, focus/AX, locked/free drag, monitor lifetime and top clamp。实际 NSHostingView 视图命中、按压、AX 动作、行位置与窗口位移校验均通过；仅模拟真实系统外部输入处理，不向桌面发布事件、不注册合成测试全局监视器。人工看了收起、明暗详情、未知与过期图片。
- `git diff --check` 通过。
- 尚未进行：真实桌面实际跨 App 鼠标监视/键盘焦点、收到 Esc 与无全局键盘监听、实际显示器缩放/多屏移动、减少动态开关与肉眼观感、VoiceOver 全程和真实 Intel/macOS 13。QA 从上述限制出发独立审查；请勿运行会退出用户已安装应用的脚本。
- 仅开发分支提交；不推送，QA/PM 完成才推送。不合 main、不安装。

# Dev 第 2 轮：QA-01 原生菜单坐标回归
第 1 轮 QA-01 已核实：展开后顶部行本地 y≈165，先同步收起为 116pt 再向原 AppKit 目标转发右键，点击位置失效。测试先写真实命中／右键事件分派回归，再修实际路径。

- 同面板右键与 Control-click 交由 QuotaPanel.sendEvent 捕获，先将原始点转换成屏幕坐标、消费此次事件，不向变更后的窗口转发旧坐标。在 PanelContextMenu 中收起抽屉，然后在已保存的屏幕位置弹出 NSMenu；替换原 SwiftUI contextMenu，同菜单项与动作、附着可用状态、显示模式标记均保留；提供额度行 AX ShowMenu 动作。
- 监视器路由同面板内的上下文点击不提前折叠，外部（包括其他本地窗口）右键则收起并不拦截原输入，local Esc 保持仅收到时消费；无新增全局键盘权限。
- 离屏合成测试以实际 NSHostingView 命中展开的 Session、Weekly（两点 y > 116），经过生产 local 路由、QuotaPanel.sendEvent 和实际 native menu 构造，确认入口在折叠前有效、回 B 且菜单用原 screen point。实际 NSMenu 项及可用状态也检查；Control-click 抽屉、外部原事件透传、收起态、AX ShowMenu 均通过。只将实际菜单 popup 调用替换为合成记录器，避免向真实桌面造成干扰，因此真实系统菜单追踪/焦点仍待本地检查。
- 38 个 XCTest 0 failures；双架构 release、codesign/lipo、15 个原生离屏预览和两组合成入口通过。输出 `PASS: expanded Session/Weekly native right-click menu, Control-click drawer, external pass-through, collapsed and AX menu` 及原抽屉测试 PASS。未触及真实账户、安装版及系统设置。第 2 轮 QA 和 PM 终验均通过（见同目录 qa.md 与 pm.md），可进入开发分支交付门禁。不合 main。

## 分支交付
保留新旧需求文档。执行 `git push -u origin feat/inline-reset-drawer`，核对 `git ls-remote origin refs/heads/feat/inline-reset-drawer` 与本地 HEAD 一致才记完成。真实系统菜单追踪、跨应用点击与焦点、动画与减少动态、实际多屏/缩放、VoiceOver、Intel/macOS 13 的本地 AI 验收按 QA 清单继续。
