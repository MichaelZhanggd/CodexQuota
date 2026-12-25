# CodexQuota

## 当前基线

原生 macOS 13+ 独立浮窗 / 1.1.1。发布候选基于经 QA、PM 与本机用户试用通过的 `feat/drawer-motion-polish` / `cbaae4d71c09261a5ed6d6140f0f6e79ef64dde3`（产品提交 `42c81bd`）。用户明确批准整条历史合入 main；本轮为发布集成与项目介绍整理，不改变已验收程序，也不重新安装。发布须以实际推送 main 并核对远端 SHA 为准，保留原开发分支。README.md（简体中文）及 README.en.md（英文）描述当前源码、真实原生合成预览、构建、使用与隐私边界；不声称过往 Release 同步升级，不创建 tag 或 Release。

## 长期架构与约束

- SwiftPM 5.9，无第三方依赖。AppKit 管理非激活 NSPanel、窗口定位、原生菜单/表单和菜单栏；SwiftUI 负责三行浮窗及抽屉；QuotaCore 提供解码、额度窗口、输入状态、定位及动效几何，Tests/QuotaCoreTests 核心回归。
- 三行固定逻辑 B=296×116pt：Session / Weekly 上展72pt、设置下方最高448pt（优先使用下方空间、限制高度并内部滚动，必要时最少量退让以达到160pt最小目标）。仅一项逻辑抽屉；B 独立于展示框，所有跟随、四边吸附、拖动、持久化不得从展开框反推。原位置/主题/显示模式等偏好键保留，设置不另开窗口。
- 仅对新左右边附着施加约12pt下偏；AttachmentMemory 保留未实际拖动时的既有锚点，避免反复解除/吸附累计位移；4pt 手势阈值区分点击与拖动，锁定仅短横摇、Reduce Motion 描边。
- DrawerMotion/DrawerAnimator 使用单调时钟、可中断的真实窗口与 NSHostingView 内容同步裁切（额度约200/150ms、设置245/180ms）。无回弹/缩放，退场保留内容至裁完但禁止输入；同侧切换直接重新分配高度、跨侧经B；轮询不重启动效，减弱动态即时归位。
- 原生菜单必须先捕获屏幕点再同步折叠再显示；禁止将原事件错误转发至缩小窗框。SettingsInputGate 在各真实控件 target/action 检查当前逻辑状态、完整正高度、代际、native enabled 和 clip 输入权限，退出即拒绝旧AX引用、反向重开产生新控件身份保留滚动容器；原生下拉 Tracking / epoch 保护不能误关闭合法操作或影响新菜单。
- QuotaClient 通过本机 Codex app-server 读取额度及通知；短周期和每周各自读取所选 bucket 的 primary/secondary，倒计时基于服务端 resetsAt，不用轮询频率伪造重置。到点等待新的额度；局部更新应保留其他 bucket 真实时间。缺失/过期不是零。上下文实时通知优先、日志 fallback 默认关闭且仅提取最近末尾用量，避免读真实账户数据或隐私记录进行测试。窗口识别仅读几何和状态、不截屏；抽屉期间只观察外部鼠标按下，不添加全局键盘监听或新的隐私授权。

## 已验收的演进历史

| 完成项 | 产品提交 | 独立开发分支交付 | 验收证据 |
| --- | --- | --- | --- |
| 吸附与倒计时优化 | 8373aca | feat/quota-interaction-polish / 7ceaa74 | 32测试，12合成预览；QA修复反复吸附锚点漂移后通过 |
| 额度行内抽屉 | 8a8696d | feat/inline-reset-drawer / 322919c | 38测试，15合成预览；QA修复右键菜单原坐标后通过 |
| 行内设置抽屉 | 0c9921f | feat/inline-settings-drawer / 6caefaa | 42测试，17合成预览；原生控件、短屏滚动、菜单追踪 |
| 设置向下、额度向上 | bab9ca3 | fix/settings-drawer-downward / c065c23 | 45测试，17合成预览；四边与最小退让 |
| 抽屉动效优化 | 42c81bd | feat/drawer-motion-polish / cbaae4d | 49测试，37合成预览；QA修复退场旧原生AX/target动作、代际门禁与独立新旧下拉追踪后通过 |

全部五项历次任务文档已纳入本摘要，历史分支和 Git 提交保留；合并时清理已完成需求目录。展示包号仍为 1.1.1。新增改动使用独立任务目录、PM编号AC、Dev自检、QA独立复验和PM终验。本次用户已在实际 Mac 上试用并授权合入 main；不能把本次试用等同于所有实机系统行为均被覆盖。

## 验证及有效 Backlog

- 首选 `swift test`（现有49 XCTest）、`./scripts/build.sh --universal`、`lipo -archs "dist/Codex Quota.app/Contents/MacOS/CodexQuota"`、`codesign --verify --strict "dist/Codex Quota.app"`；再以产物执行 `--render-previews "$PWD/dist/previews"`，17旧+20动效样图、四组原生产入口以及退场控件回归，均使用合成数据和假系统动作。动效采样可检查0/11/45ms裁切与窗框误差≤1pt、稳定锚点与十次重定向；非实机显示帧率证明。
- Apple Silicon 用户试用已确认；当前不扩大承诺。若后续改交互，复核实际鼠标连点和拖动、系统菜单/下拉追踪与取消、跨应用焦点、滚轮、Reduced Motion动态变化、VoiceOver旧AX引用、真实多屏和缩放、Intel/macOS 13运行。工具链 x86_64 弃用提示未阻止双架构产物。
- 发布或本机覆盖按用户明确授权；严禁强推、改生产配置、密钥、删个人数据。当前无新增 P1/P2 功能需求。
