# CodexQuota

原生 macOS 13+ 三行额度浮窗：Session、Weekly、上下文。SwiftPM 5.9，AppKit 管理非激活 NSPanel、窗口定位与菜单栏，SwiftUI 负责浮窗/设置，QuotaCore 提供解码、额度窗口与几何计算；Tests/QuotaCoreTests 为核心回归测试。无服务端改动。

基线：main / 1.1.1 / 96ae531。保留三行 T3 风格、跟随系统/浅色/深色主题、设置入口、原窗口跟随策略和旧版持久化位置。额度倒计时源于当前额度类型的服务器 resetsAt；到点并非额度已恢复，不能伪造读数。请仅用合成快照测试，不读取真实账户额度。

当前：feat/quota-interaction-polish，第 2 轮 PM / QA 通过开发分支交付门禁；远端同名分支提交经核对后，即进入本地 AI 验收阶段。优化位置模式下拉、左右吸附下偏且锚点非累积、锁定横摇/减弱动态反馈、Session/Weekly 单击重置详情；产品验收提交 8373aca。32 项 XCTest、双架构构建/签名、12 份合成预览通过。实机焦点/关闭、多屏、VoiceOver、减弱动态、Intel/macOS 13 见 tasks/quota-interaction-polish/qa.md。保留任务目录待合 main 时清理；不合 main、不替换已安装 App、不增加常驻第四行或额外服务。暂无 P1/P2。

新需求：`feat/inline-reset-drawer` 基于远端旧开发分支 `7ceaa74`，第 2 轮 QA/PM 通过开发分支门禁，产品验收提交 `8a8696d`，远端同名分支 SHA 核对一致后，即进入本地 AI 验收阶段。行内重置抽屉向上展开至 188pt，收起精确回到 116pt 基准；单选、外部/失焦关闭、原位置拖动与持久化保留；右键捕获屏幕点后折叠显示原生菜单。38 项 XCTest、双架构构建/签名、15 份原生合成预览、事件/菜单动作通过。真实桌面焦点与跨进程关闭、系统菜单追踪、动画/减少动态、VoiceOver、多屏/Intel/macOS13 等待本地 AI 验收，清单见 tasks/inline-reset-drawer/qa.md。此前两分支任务文档保留至合 main；不推旧分支、不合 main 或替换已安装 App。暂无新增 P1/P2。

新需求：`feat/inline-settings-drawer` 基于 `322919c`，第 1 轮 QA/PM 通过开发分支门禁，产品验收提交 `0c9921f`，远端同名分支 SHA 核对一致后即进入本地 AI 验收阶段。设置从独立 popover 改为上下文下嵌限高滚动抽屉（448pt 优选），与 Session/Weekly 共有单一展开状态，B=296×116pt，原生表单原设置与持久化、原生选择器保护、旧锚点与手势均保留。42 项 XCTest、双架构构建/签名、17 份合成预览与 3 组入口检查、QA 独立额外菜单保护检查通过；真实桌面选择器追踪/外部焦点/滚轮、动画/减少动态、VoiceOver、多屏/Intel/macOS13 见 tasks/inline-settings-drawer/qa.md。用户已明确请求覆盖本机试用；Dev 在分支推送成功后备份原 App、安全替换并验证新 App 启动，保留用户设置。未合 main 的三个任务目录保留，待本地验收后合 main 时清理；不推旧分支、不改 main。暂无新增 P1/P2。

新需求：`fix/settings-drawer-downward` 基于 `6caefaa`，第1轮QA/PM通过开发分支门禁，产品验收提交 `bab9ca3`，远端同名分支SHA核对一致后进入本地AI验收。仅设置向下展开、普通和部分空间三行头部原位；不足最小160pt设置空间仅最少量退让，限高可滚动；Session/Weekly 原72pt向上不变。B=296×116pt、旧表单/状态/原生菜单、拖动/持久化不改。45项XCTest、双架构构建/签名、17份合成图/3组生产入口、6种几何各3轮三态往返通过；README含原生合成方向对照图。实机点击/滚动/系统选择器追踪/跨应用焦点/减少动态/VoiceOver/多屏/Intel/macOS13 等仍待本地AI验收，见 tasks/settings-drawer-downward/qa.md。保留4项未合main需求文档，main/旧分支及当前安装版不动，待用户再次请求试用再部署。暂无新增P1/P2。

新需求：`feat/drawer-motion-polish` 基于已推送/安装的 `fix/settings-drawer-downward` / `c065c23`，第 1 轮动效研究已记录在 tasks/drawer-motion-polish/research.md；保持额度向上、设置向下及 B 锚点，调校连续开合和中断。此前四个未合并任务目录保留。

动效优化 PM AC 已锁：tasks/drawer-motion-polish/pm.md。单一可中断时间线同时驱动真实窗口与内容裁切，退出内容保留至裁完，额度 ↑（开/关约200/150ms）、设置 ↓（245/180ms），无回弹、不缩放，减少动态立即就位。端点仍由 B 与旧 DrawerGeometry 提供，菜单/拖动等安全操作可即时归位，轮询不重启动效；通过确定性时钟与原生合成连续帧、实际交互回归验收。仅独立分支交付，保留此前四个任务目录，待用户明确要求后再安装。
