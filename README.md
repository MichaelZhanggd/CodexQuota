# Codex Quota

**在 Codex 窗口右侧，一眼看清剩余额度。**

Codex Quota 是一个原生 macOS 浮窗。三行分别显示短周期额度（Session）、每周额度（Weekly）和上下文用量。浮窗默认吸附在 Codex 窗口右侧，支持浅色、深色和跟随系统。

<p align="center">
  <img src="docs/images/sidebar-light.png" width="296" alt="浅色浮窗：Session 74%，Weekly 86%，上下文 145k / 475k">
  <img src="docs/images/sidebar-dark.png" width="296" alt="深色浮窗">
</p>

*截图为界面预览，数字是样例。*

## 快速开始

需要 **macOS 13 或更新版本**、**Swift 5.9 或更新版本**，以及本机已安装并登录的 Codex 桌面应用。Codex Quota 无第三方依赖，不需要 API Key。

```sh
git clone https://github.com/MichaelZhanggd/CodexQuota.git
cd CodexQuota
./scripts/build.sh
open "dist/Codex Quota.app"
```

脚本默认编译本机架构。使用完整 Xcode 时，运行 `./scripts/build.sh --universal` 可同时构建 Apple 芯片和 Intel 版本。产物是本地签名的应用，没有 Apple 公证。升级时先从菜单栏退出旧版，再打开或替换 App。

## 看懂三行数值

| 指标 | 含义 |
| --- | --- |
| **Session** | 短周期的剩余额度。鼠标悬停可看具体周期和重置倒计时。 |
| **Weekly** | 每周剩余额度。两行的短竖线是周期剩余时间的比例，不是另一项额度。 |
| **上下文** | 已用 token / 模型上下文容量。这里的进度条是**已用**比例，不是账户剩余额度。 |

Session 低于 30%、Weekly 低于 20% 时会变为橙色。小圆点表示数据过期或连接异常。「—」表示未知，不等于 0；到达重置时间后等待 Codex 返回新额度。

## 移动和设置

- **拖动 Session 或 Weekly** 移动浮窗。初始位置在窗口右侧；外侧放不下时贴右侧内沿。靠近任一边缘可吸附，拖离可解除。重新点击「吸附当前 Codex」时，会根据浮窗当前位置贴到最近的可用边缘，并尽量保留沿边坐标。
- **点击「上下文」** 打开组件设置。在顶部的「主题」中选择跟随系统、浅色或深色。还可设置刷新间隔和登录启动，或查看重置卡数量。Codex 返回多种额度时，可在这里选择额度类型。
- **菜单栏终端图标** 显示短周期剩余额度。单击唤回浮窗；右键可打开设置、切换显示模式、手动刷新或退出。

| 显示模式 | 行为 |
| --- | --- |
| **始终置顶** | 新安装默认。切换应用、隐藏或最小化 Codex 后仍显示。 |
| **跟随 Codex** | 仅在 Codex 在前台且选定窗口可见时显示。 |
| **普通窗口** | 不置顶，可以被其他窗口盖住。 |

## 数据从哪里来

- **额度**来自本机 Codex 的 `app-server`，默认每 60 秒刷新，也接收额度变更通知。查询不会创建对话或调用模型；失败时保留上次数据并标记为过期。
- **上下文**优先采用 Codex 推送的当前一轮用量，不使用整个对话的累计消耗。如果没有实时读数，可在设置中开启「读取最近本地会话的上下文」。此选项**默认关闭**。启用后只在本机读取最近更新的会话日志末尾（最多 512 KiB）提取 token 统计，不保存或上传日志。最近更新的会话不一定是前台对话。
- **窗口吸附**只使用系统提供的窗口 ID、位置和可见状态，不截屏。Codex Quota 不直接读取或保存认证令牌，也不向第三方服务发送数据。

## 开发与排查

```sh
swift test
exe="./dist/Codex Quota.app/Contents/MacOS/CodexQuota"
"$exe" --check-windows                         # 检查窗口识别
"$exe" --check-quota                           # 查询当前登录账号的额度
"$exe" --render-previews "$PWD/dist/previews"   # 渲染样例，不查询实际额度
```

如果菜单栏显示「—」，先检查 Codex 是否已登录，再点击「立即刷新」。卸载时先关闭「登录后自动启动」，退出组件，再删除 `Codex Quota.app`。

## 许可

[MIT](LICENSE)
