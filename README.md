<p align="center">
  <img src="docs/images/sidebar-light.png" width="296" alt="浅色 Codex Quota 浮窗">
  <img src="docs/images/sidebar-dark.png" width="296" alt="深色 Codex Quota 浮窗">
</p>

<h1 align="center">Codex Quota</h1>

<p align="center"><strong>让剩余额度始终在视线之内。</strong></p>

<p align="center">原生 macOS · Codex 浮窗 · 轻量无第三方依赖</p>

<p align="center">简体中文 · <a href="README.en.md">English</a> · <a href="LICENSE">MIT License</a></p>

Codex Quota 是专为 Codex 桌面应用设计的独立 macOS 小工具。它用一个紧凑的三行浮窗显示短周期额度、每周额度和当前上下文用量。不必频繁打开 Codex 的设置，也无需额外配置 API Key。

> 本项目为独立开源工具，并非 OpenAI 官方应用。所有预览均取自原生组件，使用合成示例数据，不包含真实账户额度。

## 核心体验

- **三行即全览**：Session、Weekly 和上下文，读数清晰、低额度醒目。
- **重置倒计时**：单击 Session / Weekly，面板向上展开，在所选行下面显示距离重置的时间和本地时刻。
- **行内设置**：单击「上下文」，设置向下展开。明暗主题、窗口位置、显示模式、刷新频率及登录后自动启动都在这里调整，无需另开窗口。
- **贴合工作流**：默认吸附在 Codex 窗口右侧，可自由拖动、靠边重新吸附，并记住原位置。
- **自然的交互**：开合动画让真实窗口和内容同步伸缩，连点可打断并从当前画面继续；尊重系统「减少动态效果」设置。
- **菜单栏入口**：查看短周期剩余额度、唤回浮窗、打开设置或立即刷新。

<p align="center">
  <img src="docs/images/drawer-session-light.png" width="296" alt="浅色主题的 Session 行内重置详情">
  <img src="docs/images/drawer-weekly-dark.png" width="296" alt="深色主题的 Weekly 行内重置详情">
</p>

[额度抽屉开合连续帧](docs/images/motion-session-frames.png) · [设置抽屉开合连续帧](docs/images/motion-settings-frames.png)

*图片展示的是合成时钟采样，不是实机显示帧率。*

## 从源码安装

当前 main 分支可从源码构建。需要：

- macOS 13 或更新版本（项目最低部署目标）。
- Swift 5.9 或更新版本及 Xcode Command Line Tools。跨架构构建请使用完整 Xcode。
- 已安装并登录的 Codex 桌面应用，且账号具有可读取的额度数据。

```sh
git clone https://github.com/MichaelZhanggd/CodexQuota.git
cd CodexQuota
./scripts/build.sh
open "dist/Codex Quota.app"
```

默认构建本机架构。需要同时包含 Apple Silicon / Intel 的应用包时，运行：

```sh
./scripts/build.sh --universal
```

构建产物位于 `dist/Codex Quota.app`，采用本地签名，未经过 Apple 公证。可将 App 复制到「应用程序」目录。升级时先从菜单栏退出旧版，再替换原 App；不需要重新配置额度账号。当前功能以 main 源码为准，未发布对应的预编译安装包。

## 使用指南

| 浮窗指标 | 含义 |
| --- | --- |
| **Session** | Codex 返回的短周期剩余额度，通常为五小时窗口。单击查看重置详情。 |
| **Weekly** | 返回的每周剩余额度，与短周期分别显示。单击查看本周期重置详情。 |
| **上下文** | 当前一轮已用 token / 模型上下文容量。进度条表示已用比例，不是账户剩余额度。 |

Session 低于 30%、Weekly 低于 20% 时会显示橙色提示。额度条上的短竖线表示该周期剩余时间比例；小圆点表示读数已过期或连接异常。「—」是未知读数，不等于零。到达预计重置时刻后，组件会等待 Codex 返回新额度，不自行推定已恢复。

### 窗口与偏好

<p align="center">
  <img src="docs/images/settings-drawer-light.png" width="296" alt="浅色设置抽屉">
  <img src="docs/images/settings-drawer-dark.png" width="296" alt="深色设置抽屉">
</p>

- **吸附或自由移动**：在「窗口位置」切换；自由模式下拖动 Session / Weekly，接近可见 Codex 窗口边缘时松手可重新吸附。锁定时试拖，会在原位轻摇提示；减少动态效果开启时使用短暂描边。
- **展开或收起**：重复点击同一行、点击外部或切换应用可收起；切换另一行直接显示对应抽屉。设置以下方空间优先，空间不足时使用内部滚动和必要的屏边退让。
- **菜单栏**：单击终端图标唤回浮窗，右键打开菜单。所有设置即时生效，不需要额外保存。

| 显示模式 | 行为 |
| --- | --- |
| 始终置顶 | 默认模式，Codex 最小化、隐藏或切换应用后仍可显示。 |
| 跟随 Codex | 随选定 Codex 窗口显隐，只在 Codex 前台且窗口可见时显示。 |
| 普通窗口 | 不置顶，可被其他窗口覆盖。 |

## 数据与隐私

- **额度**：通过本机 Codex 的 `app-server` 读取已登录账号的额度及重置时刻，接收变更通知，默认每 60 秒刷新。查询不创建对话或发起模型调用；失败时保留已有读数并标记过期。
- **上下文**：优先使用 Codex 推送的当前一轮 token 用量。缺少实时读数时，可选开启「读取最近本地会话的上下文」；默认关闭。开启后仅提取最近更新日志末尾最多 512 KiB 的用量信息，不保存或上传日志；该会话可能不是前台会话。
- **窗口定位**：只读取系统提供的窗口 ID、几何位置与可见状态，不截取屏幕。抽屉打开期间观察外部鼠标按下以便收起，不记录鼠标输入内容，不监听其他应用的键盘。
- **认证与联网**：登录与额度查询由已安装的 Codex 负责。Codex Quota 不要求单独的账号、API Key，也不直接读取或保存认证令牌，不向第三方服务发送数据。偏好保存在本机。

## 开发与验证

```sh
swift test
./scripts/build.sh --universal
codesign --verify --strict "dist/Codex Quota.app"
"dist/Codex Quota.app/Contents/MacOS/CodexQuota" --render-previews "$PWD/dist/previews"
```

最后一项使用合成数据生成原生预览和交互回归，不查询真实账号。Apple Silicon 已完成构建与试用；Intel 架构已构建和验证签名，尚未在 Intel 真机或 macOS 13 上运行验证。

如果额度始终显示「—」，确认 Codex 已登录且网络可用，再尝试菜单「立即刷新」。卸载前可关闭「登录后自动启动」，从菜单退出，再移除 App。

## License

[MIT](LICENSE)
