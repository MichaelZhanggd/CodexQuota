# 独立 QA｜第 1 轮
候选产品提交 0c9921fdd2dba0ce5222d1ce293decaab0c551b6。**PASS（开发分支交付门禁）；0 项已证实阻断。** 真实桌面未做接管式验证，仍按本地 AI 清单验收。

## 分类检查
- AC-1：独立执行生产预览，常态仍为三行 296×116，重置详情 72pt，设置优选 448pt 展开区，单一 DrawerSection。检查原生浅深、325pt 合成短屏及多额度/长警告预览；标题和完成键在滚动容器外固定，界面宽度一致、文字层级与短抽屉协调。合成真实 NSHostingView 命中及上下文点击/AX、Session/Weekly/设置直接切换、重复关闭均通过。
- AC-2：合成实际 NSSegmentedControl/NSSwitch/NSPopUpButton/NSButton 的 NSApp.sendAction 测试：主题/显示模式/间隔旧键持久化、上下文开关与假读取、条件额度类型、位置附着/自由切换、无目标禁用、刷新忙态、完成、收起菜单栏、登录与系统设置/退出假动作均通过；没有启动真实服务或读取真实用户设置。合成打开与重新构造模型后值符合预期。
- AC-3：源码检查单一 local/global 监视生命周期、内部菜单 routeLocal、外部鼠标和应用切换延迟关闭、临时失焦保护、嵌套菜单计数和 epoch。独立临时副本新增三组检查：实际原生主题/本地开关/显示 Picker/登录开关/刷新控件的 acceptsFirstMouse 均为 true、needsPanelToBecomeKey 均为 false；在旧菜单结束后排队的 cleanup 到来前，切换 Session→设置并开启新追踪，迟到回调未清除新追踪；追踪中 configure 更新期望选项未改动实际打开的菜单项。三组均通过，原生 callback/target-action 仅模拟，未真的弹出/追踪系统菜单。
- AC-4：复核生产 renderFrame 只由 B 和当前屏幕派生展示高度，设置中位置变更调用旧 AttachmentMemory，收起/切换不反推 B；持久化仅 B，重启 section 默认 nil。已有四边、屏幕负坐标、顶部 clamp、目标移动、旧锚点等全部单测仍正常。合成设置内解除/再附着未关闭，锚点不变；短屏滚动原生 NSScrollView 到底后退出键与 documentVisibleRect 相交，完成键不随滚动。
- AC-5：两额度抽屉状态、真实 hitTest/4pt手势/上下/原生右键坐标捕获/控制点和 AX 回归均通过。源码中的设置淡入使用系统 accessibilityReduceMotion，旧锁定静态反馈及减少动态分支未变。未声称真实 VoiceOver、实际滚轮或动效实测。
- AC-6：README 更新且附真实离屏图；最新 swift test 42/42（38旧+4新），0 failures；./scripts/build.sh --universal 成功，lipo x86_64 arm64；codesign --verify --strict 通过，git diff 322919c7..HEAD --check 通过。实际生产 --render-previews 独立输出17个合成状态，三组日志 PASS：原生菜单/外部路由；额度抽屉命中/位移/拖动/AX；设置三态/原生控件/菜单保护/锚点/短屏/临时系统动作/持久化。构建工具 x86_64 弃用警告未阻碍产物；Intel/macOS13 尚未运行。最终推送待 PM 终验后 Dev 执行。

## 本地 AI 验收交接清单
1. 在隔离 checkout 使用 swift test、./scripts/build.sh --universal、lipo/codesign；只运行 --render-previews <临时目录> 可复现合成验证。不要运行 --check-quota，或终止/替换真实正在运行的 App，不使用真实额度账号。
2. 在允许的合成桌面中，以实际鼠标点击 Context、Session、Weekly、完成键，依次验证打开、同一项再次关闭与直接切换，右键/Control-click及旧原生菜单组件设置/状态栏入口。实际系统菜单 popup/tracking 未实测；真实点击可否看到菜单并完成各项选择需核验。
3. 在原应用有输入焦点时实际操作设置分段/开关/普通选择器，观察焦点未被面板主动抢占。下拉打开、选中、取消、再次打开、点击菜单外、先 Esc 取消菜单再 Esc 收起、Cmd+Tab/点击外部等；在应用从本进程菜单回原应用后确认没有误关闭，同时检查真正的键盘切换是否关闭（应用激活通知用 drawerOriginPID 区分临时回切，真实行为尚未核验）。无外部键盘记录、权限申请或读取他 app 键盘。
4. 逐项检查设置状态/即时持久化、无目标禁用、绑定原位置，登录与退出以替身/隔离用户验证；实际障碍状态不改用户登录项。短屏、长文本、不同显示器及顶部边缘、实际滚轮到设置底部与完成固定、自由拖动从 B 开始、锁定时一次横摇；开合/睡眠/切换/重启不累积偏移。
5. 检查系统主题切换、减弱动态实际观感、VoiceOver 读出选择器与 Context/详情、Intel/macOS13 与多屏/缩放。以上交接项未在用户真实桌面执行，不计为 PASS 的实机证据。

QA 本轮仅修改文档，释放同仓槽位给 PM 终验；不推送、安装或合 main。
