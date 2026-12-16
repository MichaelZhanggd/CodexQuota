# Codex Quota

原生 macOS 额度浮窗，默认停靠在 Codex 窗口右侧。SwiftUI + AppKit，macOS 13 及以上，无第三方依赖。

<p align="center">
  <img src="docs/images/sidebar-light.png" width="296" alt="浅色侧边栏：短周期和每周剩余额度、上下文用量">
  <img src="docs/images/sidebar-dark.png" width="296" alt="深色侧边栏">
</p>

> 图片由应用原生视图渲染，数字是预览样例，不是实际账号数据。

## 使用

1. 登录 Codex 桌面应用。如果旧版 Codex Quota 正在运行，先从菜单栏右键退出，再打开新版 **Codex Quota.app**。
2. **Session** 和 **Weekly** 的深色条、百分比表示剩余额度；竖线表示到重置时还剩多少比例的时间。悬停查看具体周期与重置倒计时。剩余低于 30% / 20% 时分别变为橙色。小圆点表示数据过期或连接异常，未知额度不当作 0%。
3. **上下文** 显示最近一次报告的用量 / 窗口容量，进度条表示已用比例。点击这行打开设置，可以刷新、切换额度类型、主题、布局和显示模式。
4. **拖动 Session 或 Weekly** 移动浮窗。窗口外侧空间不够时自动贴到右侧内沿；没有 Codex 窗口时首次显示在屏幕右侧。拖离可解除吸附，在设置中点「吸附当前 Codex」恢复默认右侧居中。
5. 菜单栏终端图标显示短周期剩余百分比；单击唤回，右键切换布局、显示模式或退出。原有详情卡片和迷你条仍在，侧边栏单独记忆位置，不覆盖原布局的位置。

<details>
<summary>详情卡片和迷你条</summary>

<p align="center">
  <img src="docs/images/expanded-dark.png" width="304" alt="详情卡片"><br>
  <img src="docs/images/minibar-light.png" width="304" alt="浅色迷你条"><br>
  <img src="docs/images/minibar-dark.png" width="304" alt="深色迷你条">
</p>

详情卡片从左上标题拖动；右上角可切换侧边栏、折叠为迷你条或打开设置。迷你条从左侧终端图标拖动，图钉可切换吸附，右侧按钮展开卡片。

</details>

## 显示与吸附

| 模式 | 行为 |
|---|---|
| 始终置顶（首次使用默认） | 切换其他应用、隐藏或最小化 Codex 后仍显示。已有用户保留原先选定的模式。 |
| 跟随 Codex | 绑定窗口在当前桌面可见且 Codex 在前台时显示；切走或最小化后收起。 |
| 普通窗口 | 不置顶，允许其他窗口覆盖。 |

吸附和显示模式相互独立。四边均可吸附；手动拖到边缘会记住沿边偏移。绑定具体窗口 ID，关闭绑定窗口后不会跳到另一个任务窗口。重启 Codex 后重新识别。窗口跟踪只使用系统提供的位置、可见状态和窗口 ID，不截屏。

从菜单栏主动唤出时，即使处于「跟随 Codex」也会临时显示约 12 秒。「收起到菜单栏」会一直收起到主动唤回。「登录后自动启动」默认关闭，可在设置中打开。

## 数据与隐私

- 额度：使用本机 Codex 自带的 `app-server` 和 `account/rateLimits/read` 查询真实账号额度。兼容 `rateLimitsByLimitId` 和 `rateLimits`。重置卡数量在设置和详情卡片中显示，未知时显示「—」。
- 默认每 60 秒刷新，可选 30 秒、2 分钟、5 分钟，并接收额度变更通知。失败时保留上次数据并标记过期，超时后退避重连。不会因重置时间已到就假定恢复至 100%。
- 上下文：优先使用 `thread/tokenUsage/updated` 提供的 `last.totalTokens` 和 `modelContextWindow`，不使用累计消耗。独立运行的额度组件可能收不到桌面会话通知，此时点击「上下文」可以选择开启「读取最近本地会话的上下文」。
- **可选本地读取默认关闭。** 开启后，仅当侧边栏缺少实时读数时，查找 `$CODEX_HOME/sessions`（默认 `~/.codex/sessions`）下最近修改的 `rollout-*.jsonl`。只在本机检查文件末尾最多 512 KiB，从 `token_count` 事件提取数值，不保存或上传日志。最近更新的会话未必是前台对话；没有可靠读数时显示「—」。
- 查询不创建对话、不调用模型，不需要 API Key。组件不读取、复制或保存认证令牌，不向第三方发送数据。

## 构建与验证

在仓库根目录运行，需要 Swift 5.9+ 和 macOS 开发工具。默认构建本机架构，使用完整 Xcode 可选择通用版本。

```sh
swift test
./scripts/build.sh
# 或同时构建 Apple 芯片 / Intel：
./scripts/build.sh --universal
```

输出为本地临时签名的 `dist/Codex Quota.app`，未做 Apple 公证。可从该目录直接运行，或在退出旧版后拖到「应用程序」。移动已开启登录启动的副本前，请先关闭该选项，移动后再开启。

```sh
exe="./dist/Codex Quota.app/Contents/MacOS/CodexQuota"
"$exe" --render-previews "$PWD/dist/previews"  # 仅样例，不访问真实额度
"$exe" --check-windows                        # 窗口检测
"$exe" --check-quota                          # 使用本机登录状态查询实际额度
```

自动化测试覆盖吸附几何、副屏负坐标、显示策略、额度解析与更新、上下文来源及缺失值。预览命令验证原生视图尺寸、悬停提示、浅深色和边界状态。跨桌面、全屏、拖动、登录启动仍需实机交互检查。

安装到 `~/Applications/Codex Quota.app` 后，可选用 `xcrun swift scripts/check-window-lifecycle.swift` 检查显隐模式。该脚本会重启额度组件并短暂隐藏和恢复 Codex，执行前请保存工作。

## 卸载

关闭「登录后自动启动」，退出组件，删除已安装的 `Codex Quota.app`。源码可按需保留。

## License

[MIT](LICENSE)
