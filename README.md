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
| **Session** | 短周期的剩余额度。单击可看距本次重置还剩多久；悬停仍有简短提示。 |
| **Weekly** | 每周剩余额度，单击可看独立的每周重置时间。两行的短竖线是周期剩余时间的比例，不是另一项额度。 |
| **上下文** | 已用 token / 模型上下文容量。这里的进度条是**已用**比例，不是账户剩余额度。 |

Session 低于 30%、Weekly 低于 20% 时会变为橙色。小圆点表示数据过期或连接异常。「—」表示未知，不等于 0；到达重置时间后等待 Codex 返回新额度。

<p>
  <img src="docs/images/drawer-session-light.png" width="296" alt="浅色 Session 行内抽屉，展示剩余时间和本地重置时刻">
  <img src="docs/images/drawer-weekly-dark.png" width="296" alt="深色 Weekly 行内抽屉，展示每周额度时刻">
</p>

## 移动和设置

- **单击 Session 或 Weekly**：在面板内、对应额度行的下方展开重置时间抽屉。浮窗向上增加一小段高度、保持其他底部行原位（屏幕边缘空间不足时自动退让）。点击另一行直接切换；再次点击本行、点击外部、切换应用或拖动时收起；面板收到 Esc 也会收起，不抢其他应用的键盘输入。显示「等待额度更新」并不表示已恢复；五小时与每周额度独立。
- **设置 → 窗口位置**：选择「吸附当前 Codex」或「自由移动」。初始吸附在窗口右侧略低于中线；外侧放不下时退到内沿。重新吸附取最近边，左右边稍向下留出空间，不会每次切换都往下挪。
- **移动面板**：自由移动时拖住 Session 或 Weekly，靠近 Codex 边缘后松手可重新吸附。锁定后试拖只在原位轻摇；开启「减少动态效果」时改为短暂描边。先选「自由移动」即可拖走。
- **点击「上下文」**：组件设置在同一面板内**向下**展开，三行原位置保持不动。Session / Weekly 的倒计时仍然**向上**展开。下面空间不足时，设置优先缩短为内部滚动区；只有接近屏幕底边才最小幅度上移，保证顶部「完成」可用。再次点击上下文、「完成」或点击外部收起，也可直接点击另外两行切换。设置全部立即生效，无需另存；正常原生下拉选择不会误折叠。
- **菜单栏终端图标** 显示短周期剩余额度。单击唤回浮窗；右键可打开设置、切换显示模式、手动刷新或退出。

<p>
  <img src="docs/images/settings-drawer-light.png" width="296" alt="浅色行内设置抽屉">
  <img src="docs/images/settings-drawer-dark.png" width="296" alt="深色行内设置抽屉">
</p>

[查看同一收起位置的向上 / 向下展开对照（合成示例）](docs/images/settings-direction-guide.png)

**抽屉动效**：真实窗框与内容同步伸缩，额度开 / 合约 200 / 150ms，设置约 245 / 180ms。连点、反向和切换时从当前画面续接，文字不缩放，无回弹；开启系统「减少动态效果」时即刻完成。

[额度开合连续帧](docs/images/motion-session-frames.png) · [设置开合连续帧](docs/images/motion-settings-frames.png)（合成原生视图的时间采样，非实机帧率测量）

| 显示模式 | 行为 |
| --- | --- |
| **始终置顶** | 新安装默认。切换应用、隐藏或最小化 Codex 后仍显示。 |
| **跟随 Codex** | 仅在 Codex 在前台且选定窗口可见时显示。 |
| **普通窗口** | 不置顶，可以被其他窗口盖住。 |

## 数据从哪里来

- **额度**来自本机 Codex 的 `app-server`，默认每 60 秒刷新，也接收额度变更通知。查询不会创建对话或调用模型；失败时保留上次数据并标记为过期。
- **上下文**优先采用 Codex 推送的当前一轮用量，不使用整个对话的累计消耗。如果没有实时读数，可在设置中开启「读取最近本地会话的上下文」。此选项**默认关闭**。启用后只在本机读取最近更新的会话日志末尾（最多 512 KiB）提取 token 统计，不保存或上传日志。最近更新的会话不一定是前台对话。
- **窗口吸附**只使用系统提供的窗口 ID、位置和可见状态，不截屏。详情及设置抽屉仅在打开期间观察外部鼠标按下，以便及时收起；不记录鼠标位置或内容，不监听其他应用的键盘。Codex Quota 不直接读取或保存认证令牌，也不向第三方服务发送数据。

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
