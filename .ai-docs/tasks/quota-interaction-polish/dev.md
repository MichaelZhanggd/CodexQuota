# Dev 第 1 轮：吸附与重置详情
基线 96ae531；开发分支 feat/quota-interaction-polish。先阅读 PROJECT.md、pm.md 和实际 AppKit 事件、定位与快照处理路径。先新增 InteractionTests 运行确认原版本缺少手势分类和倒计时状态，再实现并复测。没有安装、替换或操作用户的 Codex / Codex Quota，也未读取真实账户数据。

| AC | 实现及自检 |
|---|---|
| 1 | 「窗口位置」使用与显示模式相同的 Picker。只有可见 Codex 窗口可接受新的吸附操作。持久化偏好与“实际锁在可见窗口”分开，保留目标暂时隐藏后的恢复行为；菜单共用状态与回调。设置明暗渲染核对。 |
| 2 | 默认右侧中线减 12pt；重选时先计算最近边，再只给左右边约 12pt 下偏。已有绝对 offset 不迁移。解除后保留上次吸附标记，未拖动时切回不再次下移。边缘退让和屏幕边界沿用 Attachment.fit。 |
| 3 | 不再在按下时 performDrag。按压状态机按屏幕坐标累计位移，4pt 阈值只跨一次。真实锁定时只在图层短摇 0.23 秒，不写窗口或偏好；减弱动态时静态描边 0.25 秒。自由拖动走原吸附判定。单测、离屏原生事件和可访问性 action 通过。 |
| 4 | Session / Weekly 用同一 NSPopover 管理器锚定对应行，点击切换或收起；semitransient 及本地事件监听处理外部/面板空白点击和 Esc。不主动激活 App；打开设置、收起、拖动均关闭。固定三行面板不扩容。 |
| 5 | 由所选 bucket 的 primary/secondary resetsAt 按真实时钟每秒重新计算；无数据/无时间/到点等待分别处理，stale 标记保留。局部更新保留各 bucket 自身的接收时间，不误将其他 bucket 刷新为最新。窗口缺失与过期不伪造剩余额度。 |
| 6 | README 补全操作与原生样图，保留可重复运行的合成测试及预览路径。 |

## 验证（独立临时 Mac checkout）
- `swift test`：30 个 XCTest，0 失败，包括真实 stdio 对接假服务和手势/边界测试。
- `./scripts/build.sh --universal`；`lipo -archs "dist/Codex Quota.app/Contents/MacOS/CodexQuota"`：x86_64 arm64；`codesign --verify --strict "dist/Codex Quota.app"` 通过。本地 ad hoc 签名，非公证。
- `"dist/Codex Quota.app/Contents/MacOS/CodexQuota" --render-previews "$PWD/dist/previews"`：12 个合成状态；PASS: synthetic AppKit row clicks, AX action, locked rejection and free drag。只向离屏测试视图投递鼠标事件，不向系统发布。人工看过输出的设置、Session 浅色、Weekly 深色、到点和无时间视图。
- 尚未在用户的真实桌面试用：实际 Cmd/输入焦点与跨应用点击、原生 popover 的 Esc/第二行切换、完整 VoiceOver、减少动态效果下的肉眼反馈、在不同缩放/屏幕边缘的窗口跟随、Intel 运行。QA 需附相应本地核对步骤。不要运行会退出用户现有 App 的生命周期脚本。
- 本轮只提交开发分支，待 QA/PM 通过才实际推送。

# Dev 第 2 轮：QA-01
根因：旧版仅记“已经下移”的标记，未维护绑定对象；解除时若为了退出两个邻近 snap 区域而退让两个方向，使用临时自由位置重猜边缘会变更原 edge/offset。QA 在 1440×900 内沿角落复现累计下移。改为独立 Codable AttachmentMemory：解除吸附记录真实 Attachment、目标进程 PID/启动时间/窗口 ID；移动后的自由位置仍然独立保存。显式吸附同一目标、期间未发生真实手动拖动时，恢复旧 attachment（包含 centered 和精确 offset）；实际跨阈值拖动清除此绑定，换目标或新进程则重新算最近边，按原规则仅左右边下偏 12pt。新的可选持久化字段兼容旧版偏好；原有吸附 offset 原样读取。

- 先新增 QA 原矩形的回归及实际拖动/目标切换测试（原实现没有正确的记忆状态机）；再接入 AppDelegate 的 detach / endDrag / attachToCurrent 实际决策路径。连续四轮不拖动，每轮自由状态 Codable 序列化恢复后，right(0) 的 (1136,724) 完全不变；真实自由退让 (1096,684) 仍保留，不再误判为 top。拖动后测试 left 的新位置 y338（从 y350 下移 12）；其他窗口及复用 PID 但新启动时间都不返回原锚。
- `swift test`：32 XCTest，0 failures；`./scripts/build.sh --universal`、`codesign --verify --strict` 成功，lipo 显示 x86_64 arm64；`--render-previews` 12 份及真实 AppKit 行离屏合成事件 PASS。`git diff --check` 无错误。
- 无真实账号/已安装 App 操作。本地实机手势、焦点、实际多屏与 Intel 等剩余核对沿用 QA 清单。QA 第 2 轮与 PM 终验均通过（产品 8373aca；见 qa.md、pm.md），具备 macOS 开发分支交付条件。不合并、不安装。

## 分支交付
终验文档和任务目录保留；以 `git push -u origin feat/quota-interaction-polish` 成功且 `git ls-remote origin refs/heads/feat/quota-interaction-polish` 与本地 HEAD 一致作为最终交付证据。远端分支交付后待本地 AI 验收，实际手势、焦点、外部关闭、缩放/多屏、减弱动态、VoiceOver、Intel/macOS 13 按 QA 交接清单验证。
