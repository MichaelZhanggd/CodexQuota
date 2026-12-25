# 独立 QA｜第 1 轮
复验候选产品 bab9ca332215977dc72a49393d0ef01bb2e9fee2。**PASS（开发分支交付门禁），0 项已证实阻断。** 本次聚焦用户纠正的方向，不扩大旧设置功能或实际系统权限范围。

- AC-1：代码仅修改设置几何：有 448pt 完整下方空间时原三行绝对位置不变；部分下方空间 250pt 时缩短设置高度，三行仍在原位；下缘剩50pt，仅暂时上移110pt以容纳160pt最小设置区。实跑生产离屏 NSHostingView/NSPanel 合成入口，比较三行实际 screen-space bounds，断言完整、部分、底缘位移及再次关闭全部正确。Session/Weekly 仍原72pt向上，直接三态切换、行位置和闭合还原通过。核对方向对照图中同一 B 的上下虚线，方向清晰；未改变原内部控件、主题或淡入。
- AC-2：独立临时 Swift 驱动编译实际 ResetDrawer/Attachment/Quota，6 组给定期望的整框几何（充足、部分、正好不足最低高、负坐标、自身高度受限、零新增空间），每组重复3轮 settings→Weekly→Session→关闭，共18轮，所有框、额外高度和旧 reset 几何等式通过。检查最新 AppDelegate 的零空间守卫关闭设置并重新渲染逻辑 B，当下没有可用空间时不伪造打开；逻辑 B、位置持久化、AttachmentMemory 与跟随路径仍用原接口。既有四边、多屏负坐标和目标移动单测全通过。
- AC-3：通过原生合成入口复验原位置回调、设置主题/开关/条件额度/刷新/菜单保护/偏好、短屏滚动到退出及固定完成；部分空间及底部夹紧下自由拖动从 B+实际指针 delta 起步，锁定拖动先关闭且只一次反馈；原生菜单捕获、Control-click、外部透传、AX 与旧额度详情仍通过。系统动作采用假模型/回调；实际跨应用焦点与系统菜单弹出、真实滚轮、减弱动态均未在正在使用的桌面操作。
- AC-4：独立重跑 swift test 45/45，0 failures；./scripts/build.sh --universal、lipo（x86_64 arm64）、codesign --verify --strict 成功；--render-previews 17份纯合成图全部生成，三组合成入口输出 PASS，包含“downward settings (fixed heads/full/partial, minimal bottom retreat), upward Session/Weekly unchanged, drag from B and native controls/menu/scroll/footer/fixtures”。git diff 6caefaa..HEAD --check 通过。x86_64 架构弃用警告未影响双架构产出，未在 Intel/macOS13 真机运行。README 准确描述两种方向及底部必要退让；最终推送待 PM/Dev。

## 本地 AI 验收交接清单
1. 独立 checkout 跑 swift test、./scripts/build.sh --universal、lipo/codesign，使用 --render-previews <临时目录>。不启动 --check-quota、不读真实账户、不终止/替换现有安装。
2. 在已获授权且与真实工作隔离的桌面，实际点 Session/Weekly 向上，Context 设置向下，确认原三行绝对位置不动；底部部分空间优先缩短滚动区，仅极靠近底端才必要最少上移，关闭精确回 B；实机滚动及完成可触达。
3. 实际三态直接切换、拖动/锁定、右键与原生菜单选择/取消、外部失焦、设置中的位置/主题即时生效，以及多屏、目标移动和减弱动态。真实系统菜单、跨进程焦点、VoiceOver、真实滚轮、多屏/缩放与 Intel/macOS13 继续沿用旧 qa.md 清单，尚未实测；不能把原生合成入口当作真桌面证据。

本轮仅更新 QA 文档，释放仓库槽给 PM；不推送/安装、不合main。
