# Dev 第 1 轮：只调整设置向下展开
基线 6caefaafe3c20609a165b0bd82c5bf020beddddd。按用户两次确认，Session/Weekly 继续向上72pt，仅设置在上下文下方向下延展。先加入绝对几何测试，旧产品在充足、部分、屏边与目标移动场景失败；实现后全通过。

- AC-1：DrawerGeometry 对 settings 用 F=max(0,B.minY−S.minY)、P=min(448,max(0,S.height−B.height))、M=min(160,P)、H=min(P,max(F,M))；显示 y=B.minY−H 后按原屏幕适配，x 保留。正常/部分空间时 maxY 与 B 完全相等；F50 时只上移110pt，F0只160pt。短屏 C=0 不声称设置可用，生产关闭空抽屉。原 reset 分支 72pt 和向上/顶部 clamp 未变，原 UI 与主题/淡入/控件未改。
- AC-2：保留唯一逻辑 B 及既有 AttachmentMemory、持久化键、拖动/四边/偏移和跟随。高度与 NSPanel 同步；原位置菜单回调仍在 B 上运行。单元覆盖 F600/448/250/160/159/50/0、短/无空间、负坐标、4边和目标移动、多轮开闭、两种 reset 和恢复。
- AC-3：实际生产视图离屏合成事件通过：设置正常/部分高度时三行绝对 screen-space bounds 完全相等；底缘最小退让三行只 +110pt；直接切 Session/Weekly 分别按旧行位置向上72pt、关闭回 B；设置打开后自由拖动/底缘自由拖动均从 B+鼠标位移开始，锁定时只收起/一次摇动。原生下拉/取消/Esc保护、主题/位置切换、右键原点捕获、短屏 ScrollView 到退出、固定完成、假登录和退出、原偏好读回均复验。
- AC-4：Mac `swift test` 45 XCTest，0 failures（42 旧+3 新，旧设置期望更新为新的方向）。`./scripts/build.sh --universal`、`codesign --verify --strict`、lipo x86_64 arm64 通过；`--render-previews` 17 张纯合成原生预览和三组入口 PASS，输出 `PASS: downward settings (fixed heads/full/partial, minimal bottom retreat), upward Session/Weekly unchanged, drag from B and native controls/menu/scroll/footer/fixtures`。人工看到浅色设置、短屏与 Session 原图；README 明示方向并附用原生合成图以同一 B 边界排列的方向对照。git diff --check 通过。

本地 AI 仍需实际鼠标/落点、底部滚轮、系统选择器 tracking/外部焦点、减弱动态观感、VoiceOver、多屏/Intel/macOS13；此次只作离屏合成测试与构建，不读取真实 quota，不触碰真实安装应用或真实系统行为。独立 QA/PM 第1轮通过（产品 bab9ca3）；执行 `git push -u origin fix/settings-drawer-downward` 且远端 refs/heads/fix/settings-drawer-downward 与本地 HEAD 一致方可确认交付。当前安装版不动、不合 main 或旧分支。
