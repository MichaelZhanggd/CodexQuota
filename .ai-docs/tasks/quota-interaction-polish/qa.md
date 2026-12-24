# 独立 QA｜第 1 轮
产品基线 71e655845723f519fa07550abb51986f4953bfc5。结论：**FAIL，1 项阻断验收（P1），退回 Dev。**

## QA-01（AC-2）右上内沿反复切换会改边和下沉
来自隔离临时 Swift 驱动，直接编译产品 Attachment.swift。AppKit 坐标：可见屏幕 (0,0,1440,900)，Codex 窗口 (500,60,940,780)，浮窗 296×116。初始绑定 right(offset:0)，frame.origin=(1136,724)。不点击拖动，仅运行实际 detach / reattach 的几何路径：
1. 解除：detachedFrame 得 (1096,684)，两条相邻内沿都在 snap 阈值范围，沿两个方向退让。
2. 再吸附：reattach(nudgeDown:false) 得 top，(1096,716)，与原 right 不同。
3. 重复操作：下一轮变回 right，(1136,676)，比初始低 48 pt。
AppDelegate.detach 保留旧 attachment，但 attachToCurrent 仅将它当作是否减12pt的标记，仍从已退让的坐标猜最近边。要求：同一目标且没有用户自由拖动时，不因系统退让重算/改变边和 offset；更换目标或实际自由拖动保持新的最近边判定。保留持久化兼容，不让无窗口假报成功。请用上述矩形加至少两轮往返的回归测试，测试应覆盖真实 attach/detach 的决策路径，而非只比较同一 attachment 两次 frame。

## 已独立核实
- macOS 原生 swift test：30/30，0 失败。./scripts/build.sh --universal 成功；lipo 输出 x86_64 arm64；codesign --verify --strict 成功；两切片 minos 均为 13.0。未公证，未在 Intel 实机运行。
- 本次重新生成 12 个离屏合成图；肉眼复核深色设置同行下拉、Session 浅色和 Weekly 深色时间层，无常驻第四行。未启动真实额度进程。
- 原生合成 AppKit 按压/拖动/AX 入口通过；另在独立拷贝中测试两行左/中/右共 6 点真实 NSHostingView.hitTest，均准确命中对应 QuotaHitView。
- 阅读 SwiftUI Picker 与右键回调、4pt 状态机、图层横摇/减少动态时描边、NSPopover 生命周期、按选中 bucket 选窗及实际时间每秒刷新路径。已覆盖服务器响应缺失/时间到点和旧 bucket 合并，未发现第二个已证实缺陷。

## 本地 AI 验收交接清单（仅使用假快照）
1. 先 swift test 再 ./scripts/build.sh --universal；只运行 dist/Codex Quota.app/Contents/MacOS/CodexQuota 的 --render-previews 入口可做非打扰验证；不要启动 --check-quota，不要用会退出当前应用的脚本。
2. 在隔离测试用户或合成宿主中，上/下/左/右、角落内沿、屏幕负坐标与重启各重复切换；确认自由拖动后的新锚点、选中窗口移动后的跟随、无目标禁用。
3. 实体鼠标短按、对角拖动、越 4pt 后返回、跨屏拖动；确认吸附时只一次水平反馈，窗口真实原点始终不变；减少动态效果只出现短暂静态反馈。
4. 测试同一行收起、两行切换、右键/外部点击及 Esc；尤其 Codex 仍有键盘焦点时的 Esc（应用本地事件监听不能直接观察他进程按键）。实际输入不应被浮层截走。开设置、收起、系统睡醒后不得残留详情。
5. 真机 VoiceOver 报读按钮/执行动作、深浅色/系统切换、Intel/macOS 13 和不同缩放尚未验证；不能把离屏事件或构建当成这些环境的实测。
