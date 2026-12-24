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

# 独立 QA｜第 2 轮
复验产品提交 8a8696d3e51ec18098a4159e1bdc5c867e01f640。**PASS（开发分支交付门禁）；QA-01 关闭，0 项未解决的已确认阻断。**

- 复核实际代码链：内部右键与 Control-click 经过本地监视器时保留旧视图几何及同一事件，QuotaPanel.sendEvent 提前捕获当下屏幕坐标并消费原上下文事件；PanelContextMenu.show 再关闭抽屉、构造 native NSMenu 并用已捕获屏幕点 popup。外部按键/点击不截获，收到外部鼠标时抽屉关闭。无外部键盘监控/新增权限。
- 独立重跑最新生产合成入口：展开 Session/Weekly 上方行的原生 hitTest 点超过收起面板高度，经过真实本地事件处理及 QuotaPanel.sendEvent，断言两行均在折叠前正确命中、原屏幕坐标保留、抽屉回 B；Control-click 详情、外部右击透传、收起态、AX ShowMenu、禁用及可用吸附动作状态全部通过。原生菜单构造是真实代码，实际屏幕菜单 popup 仅被换为记录器，未在真实桌面播放。
- 另在独立临时源码副本实际对菜单执行 NSApp.sendAction：7 个非分隔菜单项，解除/吸附回调、普通显示模式切换、立即刷新（假模型无 quota client、localContextEnabled=false）、设置状态及收起回调均成功，恢复临时模型配置，未修改生产代码或用户偏好。此独立检查退出 0。
- 重新运行 swift test：38/38，0 failures。./scripts/build.sh --universal 成功，lipo 返回 x86_64 arm64，codesign --verify --strict 通过；15 图及两组合成事件验收 PASS，git diff 7ceaa74..HEAD --check 成功。此前确认的抽屉/真锚/拖动/时间边界回归仍通过。x86_64 构建弃用警告未影响产出，Intel/macOS 13 实机未验证。
- AC-1 至 AC-5 的可执行合成/静态检查均无已确认阻断；AC-6 余 PM 终验和 Dev 实际分支推送。上方本地 AI 验收清单仍有效：需真实系统菜单 popup/tracking（包括菜单鼠标/键盘选择）、外部点击/焦点、双行开闭、实际动效/减弱动态、VoiceOver、多屏、Intel/macOS 13 验收。不得把合成入口冒充实际桌面交互。未操作正在运行的 App 或读取真实额度。

QA 释放仓库槽位，交 PM 终验；保留本文件待开发分支推送。
