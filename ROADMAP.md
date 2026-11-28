# 开发路线图（功能一个一个加）

原则：每个阶段独立交付、可编译可运行、只新增不改坏已有功能。API 全部对照官方文档
（developer.kaihong.com → 开发指南/接口文档）。

---

## ✅ 阶段1（v0.1.0 已交付）
基础框架 + 目录导航（地址栏/前进后退/上级/刷新/侧边栏）+ 列表与图标双视图 + 排序
+ 多选（Ctrl+A 全选可见、Ctrl+单击、Shift+范围选、跨滚动保持选择）+ 状态栏。

## ✅ 阶段2（v0.2.0 已交付）：文件操作（核心 CRUD）
| 功能 | API（@ohos.file.fs） | 快捷键 |
|---|---|---|
| 新建文件夹 | `fs.mkdirSync` | 工具栏「＋新建」 |
| 重命名 | `fs.renameSync` | `F2` |
| 删除（永久删除，带二次确认） | `fs.unlinkSync` / `fs.rmdirSync` | `Delete` / `Shift+Delete` |
| 复制 | `fs.copyFileSync`（目录递归） | `Ctrl+C` / 工具栏「复制」 |
| 剪切 | `fs.renameSync`（同文件系统移动） | `Ctrl+X` / 工具栏「剪切」 |
| 粘贴 | 应用内剪贴板状态 + 上述 API | `Ctrl+V` / 工具栏「粘贴」 |

安全设计：删除弹确认框（不可恢复）、复制同名自动「 - 副本」命名、目录递归复制/删除、
粘贴到自身子目录拦截、失败逐项提示并保留剪贴板便于重试。

实现说明：
- 新增 `utils/FileOps.ets` 封装全部写操作；`Index.ets` 增加工具栏按钮、快捷键与输入对话框。
- **API 修正**：原规划写的 `fs.moveFileSync` 并非官方稳定接口，剪切/移动统一改用 `fs.renameSync`；
  OpenHarmony 无递归删目录 API，`rmdirSync` 只能删空目录，目录递归删除/复制由 FileOps 自行实现。
- 写操作受应用沙箱限制：仅在可写目录（如应用沙箱 filesDir）内可用；只读的 NTFS/系统分区上会提示权限错误。

> ⚠️ 关于 NTFS 分区显示空白（系统层问题，非本 App 可修复）：
> 开鸿 OS 支持 NTFS（内核 ntfs3 + 用户态 ntfs-3g），但「没挂载成功」的分区在文件管理器下显示空白。
> 最常见原因是 Windows 快速启动/休眠：内核会话写进 C 盘的 hiberfil.sys 且文件系统未正常卸载。
> C 盘是 hibernated volume（最严重）；快速启动关机时不卸载文件系统，**任何「正在使用中」的卷随内核会话一起被冻结**。
> 判据是关机瞬间该卷有无未关闭的文件句柄，与数据多少/AppData 位置无关：D 盘装的 exe 是静态只读、无句柄占用 → 可挂；
> E 盘因用户目录（桌面/文档/下载/图片）重定向，Explorer/程序持有这些文件夹的句柄 → 被冻结 → 拒挂。`ntfs3` 见 dirty 即拒。
> 排查：Windows `fsutil dirty query X:` 看各卷脏位；开鸿 `dmesg | grep -i ntfs` 看具体报错。
> 其次是 BitLocker 加密卷无法识别。
> 「PE 能读、开鸿不能」是驱动差异：PE 用微软原厂 ntfs.sys 能重放日志修复 dirty 卷，开鸿的 ntfs3/ntfs-3g 不能。
> 修复须在 Windows 侧：`powercfg /h off` + `shutdown /s /t 0` 彻底关机，或 Shift+关机/重启绕过快速启动；
> 必要时 `chkdsk C: /f`；加密卷需先解密。
> 应用侧无法解决：`volumeManager` 是系统接口（需 STORAGE_MANAGER 权限，三方应用返回 202），
> 且应用沙箱默认隔离 /mnt、/storage 外置卷。

## ✅ 阶段3（v0.4.0 已交付）：右键菜单 + 打开 + 框选
| 功能 | API | 实现说明 |
|---|---|---|
| 右键上下文菜单（打开/复制/剪切/删除/重命名/属性） | ArkUI `bindContextMenu` + `Menu` | 用 @Builder 构建 CustomBuilder（bindContextMenu 不接受 MenuElement[]）；右键按下先选中目标项 |
| 双击用系统应用打开文件 | `Want` + `startAbility` | 按扩展名推断 MIME，带 FLAG_AUTH_READ_URI_PERMISSION；沙箱文件外部应用无权读取会提示 |
| 鼠标框选（拖拽矩形批量选中） | ArkUI `onMouse` + 组件矩形求交 | 框选与条目矩形统一用窗口坐标（windowX/Y ↔ windowOffset），避免坐标系不一致导致错位 |
| 文件属性对话框（大小/路径/时间/权限） | `fs.statSync` + 自定义 Dialog | 名称/类型/路径/大小/时间/权限位；FAF 路径不可 stat 时忽略 |

**附带修复**：阶段1 遗留的「双击进文件夹不生效」——根因是 `onClick` 与 `TapGesture({count:2})` 并存时单击抢占双击回调；改为在 onClick 内自建 350ms 双击检测，列表/图标双视图均已覆盖。
**编译验证**：DevEco hvigor 6.26.4 `assembleHap`，BUILD SUCCESSFUL，`entry-default-signed.hap` 已生成。

## ✅ 阶段4（v0.5.0 已交付）：搜索与筛选
| 功能 | API | 实现说明 |
|---|---|---|
| 当前目录即时过滤 | 前端过滤（SearchHelper.filterCurrent） | 只过滤展示层 allEntries，清空即还原，不破坏原始数据 |
| 递归搜索（含子目录） | `fs.listFileSync(path, { recursion: true })` | 返回相对路径，拼回完整路径 stat；上限 5000 条防卡死 |
| 类型筛选（图片/文档/音视频/压缩包/代码/文件夹） | SearchHelper.matchType 按扩展名分组 | 7 个筛选标签 |
| 隐藏文件显示开关 | `name.startsWith('.')` 过滤 | Toggle 开关，实时生效 |

## ✅ 阶段5（v0.5.0 已交付）：预览与体验增强
| 功能 | API | 实现说明 |
|---|---|---|
| 图片预览面板 | ArkUI `Image` + `fileUri.getUriFromPath` | 沙箱路径转 file:// URI；FAF URI 直接用；双击图片进入 |
| 文本文件预览（前 512KB） | `fs.readTextSync` / 大文件 `fs.readSync` + TextDecoder | 只读，BOM 自动去除；HTML/SVG 归文本类 |
| 与系统剪贴板互通（复制路径） | `@ohos.pasteboard.createData` + `setDataSync` | 右键菜单「复制路径」 |
| 收藏/书签栏 | `@ohos.data.preferences` 持久化 | 侧边栏收藏区，⭐ 收藏当前目录，点 × 取消 |
| 多标签页 | 快照式 TabState[] + 保存/恢复导航状态 | 顶部标签栏 + Ctrl+T 新建 / Ctrl+W 关闭 |

## ✅ 阶段6（v0.5.0 已交付）：性能与系统能力
| 功能 | 方案 | 实现说明 |
|---|---|---|
| 大目录（数万条）流畅滚动 | `LazyForEach` + `IDataSource`（FileDataSource） | 列表/图标双视图均改懒加载；数据变更通知 reload |
| 深色主题 / 界面美化 | 集中式配色方法 + 🌙/☀ 切换 | themeBg/themeText 等方法统一适配主页面各区域 |
| 跨用户目录完整访问 | FAF 提权 + 系统 picker 授权（v0.3.x 已实现） | 原生 fs 无法访问应用沙箱外，改用 fileAccess 系统服务转发；三方应用无法绕过 |
| 回收站（可恢复删除） | 沙箱 `.recycle_bin` 目录 + preferences 记录原路径 | 普通删除移入回收站可还原；Shift+Delete 永久删除；FAF 视图直接永久删除 |

**编译验证**：阶段 4/5/6 每阶段均 DevEco hvigor `assembleHap`，全程 `BUILD SUCCESSFUL`，最终签名产物 `entry-default-signed.hap`（约 550KB）。

## 📌 后续可选增强（非 ROADMAP 范围）
- 回收站跨会话大文件保留优化、归档压缩/解压、全文搜索、递归搜索扩展至 FAF 视图

---

## 升级方式
每个阶段是一次小的增量改动（主要动 `Index.ets` + 新增 util/组件文件）。
对 AI 说「**加阶段2**」（或任选具体功能，如「先加右键菜单」）即可，无需重做工程。
