# 独立 QA｜第 1 轮
产品提交 5b6ce8dc65e8ba1e0ef53e63c76e336de36dc782。结论 **FAIL：1 项阻断（P1），退回 Dev。** 主视图及抽屉基本行为通过；右键菜单入口在展开区域存在事件坐标回归。

## QA-01（AC-2、AC-4）在打开的抽屉上方右键，先折叠再转发旧事件，可能无法打开右键菜单
- 普通非屏顶夹紧场景：Session 展开后，右键点击其中心，事件 locationInWindow=(148,165)，NSHostingView.bounds=(0,0,296,188)，真实 hitTest 为 Session 的 QuotaHitView。
- ResetDrawerMonitor.sync 的本地 .rightMouseDown 分支立即 model.receiveDrawerInput(.menu)，回调同步经 syncDrawer → renderFrame 缩窗为 116pt，再按原样返回 event。其原位置 (148,165) 已不在窗口内；相同点的真实 NSHostingView.hitTest 在缩窗后立即、布局稳定后均为 nil。
- 独立临时副本（未改产品），于实际合成入口打开 Session、调用与生产右键分支相同的 receiveDrawerInput(.menu)，记录 before/after 命中及边界。打印：
  QA-MENU before (148.0,165.0) (0.0,0.0,296.0,188.0) true
  QA-MENU after sync (148.0,165.0) (0.0,0.0,296.0,116.0) nil false
  QA-MENU after settle nil false
- 这是视图真实命中和生产关闭路径的合成复现，未模拟系统全局右键/未在真实桌面打开菜单；原事件已失有效命中，不应把该路径判为可用。展开的 Weekly 上方行也受影响。建议将折叠时机调整到菜单完成命中/已开始追踪（仍须按 AC-2 收起），或显式消费该次右击、正确打开原菜单；不把旧位置事件转交到已折叠的视图。补实际事件分派/命中回归，而不仅是 DrawerInput.shouldClose 断言。外部右击仍应收起且不截获外部输入。

## 已独立验证
- swift test：38/38，0 failures。./scripts/build.sh --universal 成功；lipo x86_64 arm64；codesign --verify --strict 成功；git diff 7ceaa74..HEAD --check 通过。编译工具仍有 x86_64 架构弃用警告，不影响本次双架构产出；未在 Intel/旧系统运行。
- --render-previews 自行生成 15 张合成预览，包含浅深两种 Session/Weekly 抽屉、空、到期、过期、设置与收起。肉眼确认同一圆角面板、清晰数字/次级时间、两主题、无截断。原生合成入口通过两行三个命中点、正常上移/底下两行位置、再次关闭、直接切换、AX、锁定越阈一次反馈、顶部夹紧后自由拖动以 116pt 逻辑基准为起点。
- 静态核对 AppDelegate 仅 logicalFrame 参与吸附与持久化，屏幕变化/轮询以当前 target 重算，抽屉几何由其派生，不用展开 frame 反推锚；既有 32 持久化、拖动、额度解码测试仍通过。
- 静态核对焦点与事件生命周期：非激活 NSPanel、行 needsPanelToBecomeKey=false，local/global 鼠标监视器在展开期间注册，切换不重复，关闭移除；仅本地 Esc，无外部键盘监听和输入数据记录；激活变化、Space、睡眠/唤醒、设置、收起与退出均有关闭路径。不读取真实账户，不运行真实 quota 采集，不修改旧偏好、正在运行应用或系统设置。
- AC-1、3、5 的合成/静态检查通过；AC-2、4 待 QA-01 修复，AC-6 最终推送待终验。实际外部事件及焦点尚不能凭合成判定实机通过。

## 本地 AI 验收交接清单（合成账号/隔离环境）
1. 运行 swift test、./scripts/build.sh --universal、codesign/lipo，并以 --render-previews <临时输出目录> 检查 15 状态；勿运行 --check-quota 或会关闭用户当前 App 的脚本。
2. 真正原生非激活面板交互：点击 Session/Weekly 一次开、重复关、直接切另一行、不误闭合详情内部；Codex 保持原输入焦点，点击 Codex 主窗口、其他应用及切换应用/隐藏/Space 后收起；接收本地 Esc 时收起，外部键盘未被截获。真实监视器是否成功收到跨应用事件、实际焦点未实测。
3. 尤其修复后右击展开顶部行和详情区域、收起状态、右键/Control-click；菜单可用且不和抽屉共存。可核对上下文设置入口、菜单栏动作、不挪位置。
4. 四边和屏顶、真实多屏负坐标/缩放、目标移动/重启/切换、重复往返、打开时自由拖动与锁定横摇；确认基准不漂移。检查 0.18s 淡入实际观感、减弱动态时无淡入且静态反馈。
5. 真实 VoiceOver 行状态与 action、详情朗读，系统主题切换和 Intel/macOS 13 未实际验证。继续使用假快照验证时间边界，无需触碰真实账户。

QA 释放同仓业务槽，待同一 Dev 修复 QA-01 再复验。
