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
