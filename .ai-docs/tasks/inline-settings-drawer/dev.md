# Dev 第 1 轮：行内设置抽屉
基线 322919c7adf84e569ecc05ee605c47057c5bf521。先读 PROJECT、PM 与上一轮设置/额度抽屉实现及验收基线。新增状态、几何、菜单跟踪和锚点四个单元测试（基线新接口编译失败），实现后重新运行原有测试和生产视图离屏合成入口。未操作用户真实安装版或账号。

| AC | 实现和自检 |
| --- | --- |
| AC-1 | 同一 296pt 宽 QuotaPanel，Context 可点击/AX 展开；三态统一 DrawerSection，重复点关、Session/Weekly/设置任意直接切换，无外悬 popover。设置在上下文下方，448pt 优选高度（总 564pt）与明暗既有卡片配色；屏高不足时延伸区限高并内部滚动，固定「完成」、长态有滚动提示，正常三行 116pt 与 72pt 重置详情不变。 |
| AC-2 | 保留主题分段、隐私开关与说明、多额度类型、显示模式/提示、窗口位置可用性/状态、重置卡/刷新忙态、自动刷新四档、登录开关/批准提示/系统登录项、错误、隐藏/退出/完成。使用原生 NSSegmentedControl、NSSwitch、NSPopUpButton 和 NSButton 的真实 target/action 立即更新原模型；用户偏好旧键不改。真实登录和退出依赖注入，仅合成环境用替身。 |
| AC-3 | 单一监视生命周期。SettingsPopUpButton 在 mouseDown/performClick/keyDown 和自身 NSMenuDelegate 嵌套跟踪中保护临时失焦/本地菜单点击/Esc；外部鼠标/真正应用切换记录延迟关闭，待跟踪结束；下一轮主队列放行及抽屉 epoch 阻止迟到回调破坏新抽屉。应用激活判断忽略自己和刚打开抽屉时的原应用（菜单恢复）；全局仅鼠标按下、不截获别的 App 键盘。Native Context menu 原坐标先捕获后折叠，与 Picker 跟踪不同。 |
| AC-4 | logicalFrame 始终 B=296×116，DrawerGeometry 根据状态和屏幕统一推导附加高度并限制显示框；AppModel.drawerHeight 与 NSPanel 使用同一计算。位置控制沿用既有 AttachmentMemory 与 B，设置内变更不自动关闭；目标移动/屏幕变化用 B，隐藏/退出保存 B。单元回归与合成位置选择往返通过。 |
| AC-5 | 4pt 拖动阈值、锁定摇动/减少动态描边、重置时刻与之前的实际菜单/拖动测试保留；打开设置拖额度行先恢复 B。Context 与 quota 均暴露原生非激活点击/AX，设置自身控件用可访问的 native 控件；淡入 0.18s，减少动态即时。真实 VoiceOver 和肉眼焦点仍待本地验证。 |
| AC-6 | README 同步，原生浅深面板、短屏和长警告状态样图。完整旧测试及三组合成入口。 |

## 自检证据
- `swift test` 42 XCTest，0 failures（38 旧 + 4 新）。
- `./scripts/build.sh --universal` 成功，lipo 显示 x86_64 arm64，codesign --verify --strict 成功。未在 Intel/macOS 13 本体运行。
- `"dist/Codex Quota.app/Contents/MacOS/CodexQuota" --render-previews "$PWD/dist/settings-drawer-previews"`：17 个合成状态全部生成；三组 PASS（原生右键、旧抽屉行命中/拖动/几何/AX；新设置三态、真实原生控件动作、菜单取消/重新选择和保护、外部延迟关闭、原位置回归、短屏滚动至底部和固定完成、登录/退出替身、旧键读回）。无系统全局鼠标/键盘事件发布；实际菜单弹出 tracking 由直接调用生产的 delegate 与路由、target/action 及 popup 记录器验证，未在真实桌面弹出。
- 双主题实图、短屏与合成长错误/多额度实图人工核对；高亮上下文、标题/完成清楚、行宽对齐、固定高度，短屏留滚动提示。
- `git diff --check` 通过。
- 未进行：真实跨进程鼠标关闭、键盘焦点/系统原生菜单跟踪（选中、取消、再次打开、先 Esc 取消菜单再 Esc 收起）、实机滚轮和拖动、真实减弱动态及 VoiceOver/多屏/Intel/macOS 13；请 QA 独立核对后按本地 AI 清单续验。没有读取实际额度或真实偏好域；预览使用临时 UserDefaults、合成 quota、假本地读取和假登录/系统设置/退出。
- QA 与 PM 第 1 轮终验通过（产品 0c9921f，见 qa.md/pm.md），允许进入开发分支交付。执行 `git push -u origin feat/inline-settings-drawer`，核对远端 refs/heads/feat/inline-settings-drawer 与 HEAD 一致后才确认交付。用户已明确授权在远端交付成功后备份上一版并安全安装本版；保留应用 ID/设置及可回滚性，不改 main 或其他开发分支。
