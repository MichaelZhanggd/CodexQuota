# CodexQuota

原生 macOS 13+ 三行额度浮窗：Session、Weekly、上下文。SwiftPM 5.9，AppKit 管理非激活 NSPanel、窗口定位与菜单栏，SwiftUI 负责浮窗/设置，QuotaCore 提供解码、额度窗口与几何计算；Tests/QuotaCoreTests 为核心回归测试。无服务端改动。

基线：main / 1.1.1 / 96ae531。保留三行 T3 风格、跟随系统/浅色/深色主题、设置入口、原窗口跟随策略和旧版持久化位置。额度倒计时源于当前额度类型的服务器 resetsAt；到点并非额度已恢复，不能伪造读数。请仅用合成快照测试，不读取真实账户额度。

当前：feat/quota-interaction-polish，第 2 轮 PM / QA 通过开发分支交付门禁；远端同名分支提交经核对后，即进入本地 AI 验收阶段。优化位置模式下拉、左右吸附下偏且锚点非累积、锁定横摇/减弱动态反馈、Session/Weekly 单击重置详情；产品验收提交 8373aca。32 项 XCTest、双架构构建/签名、12 份合成预览通过。实机焦点/关闭、多屏、VoiceOver、减弱动态、Intel/macOS 13 见 tasks/quota-interaction-polish/qa.md。保留任务目录待合 main 时清理；不合 main、不替换已安装 App、不增加常驻第四行或额外服务。暂无 P1/P2。
