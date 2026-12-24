# CodexQuota

原生 macOS 13+ 三行额度浮窗：Session、Weekly、上下文。SwiftPM 5.9，AppKit 管理非激活 NSPanel、窗口定位与菜单栏，SwiftUI 负责浮窗/设置，QuotaCore 提供解码、额度窗口与几何计算；Tests/QuotaCoreTests 为核心回归测试。无服务端改动。

基线：main / 1.1.1 / 96ae531。保留三行 T3 风格、跟随系统/浅色/深色主题、设置入口、原窗口跟随策略和旧版持久化位置。额度倒计时源于当前额度类型的服务器 resetsAt；到点并非额度已恢复，不能伪造读数。请仅用合成快照测试，不读取真实账户额度。

进行中：feat/quota-interaction-polish，验收基线见 tasks/quota-interaction-polish/pm.md。本轮只交付 macOS 开发分支，验收前不合并 main、不替换用户已安装 App、不添加常驻第四行或额外服务。暂无 P1/P2。
