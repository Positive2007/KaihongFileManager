# KaihongOS 文件管理器（x86 · 6.1）

对标 **Windows 文件资源管理器** 的文件管理应用，基于 ArkTS + ArkUI + Stage 模型开发（与 KaihongOS 北向应用开发规范一致），**功能按阶段逐个添加**，每个版本都保持可编译、可安装、可稳定运行。

- 当前版本：**v0.5.0（阶段 1~6 全部完成）**
  - 阶段1/2：目录导航 + 多选 + 文件增删改复制粘贴
  - 阶段3：右键菜单 + 双击打开 + 鼠标框选 + 属性对话框
  - 阶段4：搜索与筛选（关键字即时过滤 / 递归搜索 / 类型筛选 / 隐藏文件开关）
  - 阶段5：图片文本预览 + 收藏夹 + 多标签页（Ctrl+T/Ctrl+W）+ 复制路径
  - 阶段6：LazyForEach 大列表 + 深色主题 + 回收站（还原/清空）
- 后续增强见 [ROADMAP.md](./ROADMAP.md)

> ✅ 本版已用 DevEco hvigor 6.26.4 真实编译，`BUILD SUCCESSFUL`，产物 `entry-default-signed.hap`（约 550KB）。
> 全部阶段 4/5/6 均逐阶段真实编译验证通过。

---

## ⭐ v0.5.0 新增功能速览（阶段 4/5/6）

### 阶段4：搜索与筛选
- 工具栏「🔍 搜索」展开搜索栏；输入文件名即时过滤当前目录（不改动原始数据，清空即还原）
- 「递归搜索」按钮：遍历当前目录所有子目录（上限 5000 条防卡死），回车也可触发
- 类型筛选标签：全部 / 文件夹 / 图片 / 文档 / 音视频 / 压缩包 / 代码
- 「隐藏文件」开关：显示/隐藏以 `.` 开头的文件

### 阶段5：预览 / 收藏 / 多标签
- **内置预览**：双击图片（jpg/png/gif/webp…）直接用内置面板查看；双击文本类（txt/md/json/csv/代码…）只读预览（大文件仅前 512KB）；右键「用系统应用打开」保留原始方式
- **收藏夹**：工具栏 ⭐ 收藏当前目录，侧边栏「⭐ 收藏夹」区一键跳转，点 `×` 取消；偏好设置持久化
- **多标签页**：顶部标签栏 + `＋` 新建，Ctrl+T 新建 / Ctrl+W 关闭，切换保留各自路径与导航历史
- **复制路径**：右键菜单「复制路径」把完整路径复制到系统剪贴板

### 阶段6：性能 / 主题 / 回收站
- **LazyForEach**：列表/图标视图改用懒加载数据源，数万条目录滚动更流畅
- **深色主题**：工具栏 🌙/☀ 一键切换，全局配色自适应
- **回收站**：普通「删除」移入回收站（可还原），Shift+Delete 永久删除；工具栏 🗑 进入回收站，支持「还原 / 彻底删除 / 清空」，偏好设置持久化
  - 说明：回收站仅对应用沙箱内的文件有效；FAF 提权视图的文件删除仍是直接永久删除（系统限制）

---

## 一、本版本功能（阶段1）

### 1. 目录导航
| 功能 | 操作 |
|---|---|
| 前进 / 后退 | 工具栏 `←` `→`（或快捷键 `Backspace` 后退） |
| 返回上级 | 工具栏 `↑` |
| 刷新 | 工具栏 `⟳`（或快捷键 `F5`） |
| 地址栏 | 显示当前路径，可手动输入任意路径后回车直达 |
| 侧边栏快捷位置 | 应用文件/缓存（沙箱）+ 启动时自动探测可访问的系统路径（/storage、/data、/ 等） |
| 进入文件夹 | 双击 或 选中单个文件夹后按 `Enter` |

### 2. 文件列表
- **列表视图 / 图标视图** 切换（对齐 Windows「详细信息 / 大图标」）
- **排序**：名称 / 大小 / 修改时间 / 类型，升序降序切换（点表头或「排序」按钮菜单）
- 显示文件大小、修改时间、类型；文件夹始终排在文件前面（Windows 行为）

### 3. 多选（重点解决原生管理器两大痛点 ✅）
| 操作 | 效果 |
|---|---|
| `Ctrl + A` | **全选当前目录全部可见文件**（原生管理器做不到的痛点1） |
| `Ctrl + 单击` | 增选 / 减选，互不影响 |
| `Shift + 单击` | 从上次点击处到当前项的范围选择 |
| 滚动 / 翻页 | **已选中项永不丢失**，可与后续 Ctrl+单击继续组合（原生管理器痛点2） |
| `Esc` | 取消全部选择 |

> 说明：快捷键需焦点在文件区（打开应用即默认如此；点击过地址栏后，点一下文件列表任意处即可恢复）。

### 4. 稳定性设计（阶段1）
- 阶段1 **只做只读操作**（列目录、读属性），不存在误删改风险
- 目录读取失败（无权限/路径不存在）时保留原界面并提示，不会崩溃或白屏
- 单个损坏条目（如失效符号链接）自动跳过，不影响整个目录展示
- 无第三方依赖、无特殊权限申请，安装即用

### 5. 文件操作（阶段2 新增 ✅）
| 操作 | 快捷键 | 工具栏 | 说明 |
|---|---|---|---|
| 新建文件夹 | — | `＋新建` | 输入名称，重名报错 |
| 重命名 | `F2` | `重命名` | 需先选中一项 |
| 删除 | `Delete` / `Shift+Delete` | `删除` | **永久删除 + 二次确认**，不可恢复 |
| 复制 | `Ctrl+C` | `复制` | 支持目录递归复制 |
| 剪切 | `Ctrl+X` | `剪切` | 同文件系统内移动 |
| 粘贴 | `Ctrl+V` | `粘贴` | 同名自动命名「 - 副本」，可跨目录 |

安全与稳定性：
- 删除弹确认框，避免误删；目录递归删除（先删子项再删空目录）
- 复制同名自动加「 - 副本」，不覆盖已有文件
- 禁止把目录粘贴到它自己/子目录（防止无限递归）
- 批量操作逐项反馈；部分失败时保留剪贴板便于重试

> 注意：写操作受**应用沙箱**限制，只能在可写目录（如应用文件沙箱）内成功；
> 系统只读分区或 NTFS 分区上会提示权限错误——这是系统安全机制，非应用缺陷。

### 6. 阶段3 交互（v0.4.0 新增 ✅）
| 功能 | 操作 | 实现 |
|---|---|---|
| 双击进入文件夹（阶段1遗留修复） | 双击文件夹 | 自建 350ms 双击检测，替代与 onClick 冲突的 TapGesture |
| 双击打开文件 | 双击文件 / 选中后回车 | `Want` + `startAbility`，按扩展名推断 MIME，授予 URI 读权限 |
| 右键菜单 | 条目上右键 | `bindContextMenu` + `Menu`：打开/复制/剪切/重命名/删除/属性 |
| 鼠标框选 | 内容区按住左键拖拽 | 半透明矩形 + 组件矩形窗口坐标求交，批量选中 |
| 属性对话框 | 右键→属性 | 名称/类型/路径/大小/修改时间/权限位（沙箱文件 stat） |

> 说明：双击打开沙箱内的文件时，系统其他应用默认无权读取沙箱路径，会给出提示；
> 提权 FAF 视图（`file://` URI）与 picker 授权目录的文件可正常交给系统应用打开。

---

## 二、工程结构

```
KaihongFileManager/
├── build-profile.json5          # 工程构建配置（SDK 版本在这里调）
├── hvigorfile.ts / oh-package.json5
├── AppScope/                    # 应用级配置与资源（图标、应用名）
└── entry/                       # 主模块
    └── src/main/
        ├── module.json5         # 模块配置（Stage 模型，无需任何权限）
        ├── ets/
        │   ├── entryability/EntryAbility.ets   # 入口 UIAbility
        │   ├── model/FileEntry.ets             # 文件条目数据模型
        │   ├── model/TabState.ets              # 标签页状态快照（阶段5）
        │   ├── utils/FileUtils.ets             # 只读文件工具（列目录/属性/排序/格式化）
        │   ├── utils/FileOps.ets               # 写操作工具（增删改复制粘贴，阶段2）
        │   ├── utils/FafEngine.ets             # FAF 提权引擎（双视图，v0.3.x）
        │   ├── utils/PickerHelper.ets          # 系统目录授权选择
        │   ├── utils/SearchHelper.ets          # 搜索与筛选（阶段4）
        │   ├── utils/PreviewHelper.ets         # 图片/文本预览 + 剪贴板（阶段5）
        │   ├── utils/FavoritesStore.ets        # 收藏夹持久化（阶段5）
        │   ├── utils/FileDataSource.ets        # LazyForEach 懒加载数据源（阶段6）
        │   ├── utils/RecycleBin.ets            # 回收站（阶段6）
        │   └── pages/Index.ets                 # 主页面（UI + 交互逻辑，阶段1~6）
        └── resources/           # 字符串/颜色/图标/页面注册
```

## 三、导入与运行

### DevEco Studio（推荐）
1. `File → Open`，选择 `KaihongFileManager` 目录（不要选到 entry 里面）
2. 首次打开会提示 Sync / 安装工具链，按提示确认即可（会自动生成 hvigor 缓存）
3. `File → Project Structure → Signing Configs`，勾选 **Automatically generate signature** 完成签名
4. 连接 KaihongOS x86 设备（或选择可用模拟器/预览器），点 `Run`
5. 命令行安装：`hdc install entry/build/default/outputs/default/entry-default-signed.hap`（或直接用 IDE 运行）

> ⚠️ **签名必查的坑**：勾选自动签名后，务必打开工程级 `build-profile.json5` 确认两处配对：
> - `app.signingConfigs` 里**有** `name: "default"` 的证书配置；
> - `app.products[default]` 里**有** `"signingConfig": "default"` 这一行。
>
> 有时 IDE 只写了前者、漏写后者，此时编译日志会出现 `No signingConfig found for product default`，
> 产物仍叫 `entry-default-unsigned.hap`（内部无签名，装不上）。手动补上 product 里的 `signingConfig` 后
> **Rebuild**，才会生成 `entry-default-signed.hap`。注意：**带 `unsigned` 字样的产物就是没签名的**，
> 不要拿它安装。签名材料（`C:/Users/<你>/.ohos/config/` 下的 .p12/.cer/.p7b）是本机生成的，
> 不要提交到版本库或硬编码进可分发工程包。

### VS Code（KaihongOS 桌面版预装）
用官方 ArkTS 插件打开本目录，命令面板执行 hvigor 构建后 `hdc install` 安装。

### SDK 版本调整（工程级 build-profile.json5）
本工程按「**26.0.0 IDE 编译 + 兼容 API 23 设备**」配置，三个字段各有分工：

```json5
"compileSdkVersion": "26.0.0",     // 用哪个 SDK 编译：跟 IDE 配套（26.0.0）
"targetSdkVersion": "26.0.0",      // 目标行为版本：跟 IDE 配套
"compatibleSdkVersion": "23"       // 最低可安装版本：开鸿 OS 6.1 = API 23，不要升上去
```

三者须满足 `compatible ≤ target ≤ compile`。**关键点**：迁移助手提示「升级到 26.0.0」时，只让 hvigor / compile / target 升级，**compatibleSdkVersion 必须保留 API 23**，否则应用将无法在开鸿 6.1 设备上安装。

> 版本格式按官方 build-profile 规范：API 26 以下、OpenHarmony 环境这三个字段用**数值**（如 `23`）；API 26 起统一用语义化字符串（如 `"26.0.0"`）。本工程 compile/target 用 `"26.0.0"`、compatible 用 `"23"`（IDE 实测可接受；若较真可去掉引号写成数值 `23`）。

同时 `hvigor/hvigor-config.json5` 与两个 `oh-package.json5` 的 `modelVersion` 均为 `"26.0.0"`；这两个文件缺失或版本过低，会触发「工程结构及配置需要升级后才能使用」的同步失败。

代码使用了 `getModifierKeyState`（API 12+）与 bigint 版 `Stat`，最低需 API 12。

## 四、权限说明（重要）

应用默认启动在**应用沙箱目录**（`应用文件/应用缓存`），保证任何情况下都能用。地址栏输入的系统路径（如 `/storage`）能否访问取决于 KaihongOS 6.1 对普通应用的实际授权：

- 能访问 → 直接使用（启动时侧边栏会自动探测并显示可访问位置）
- 不能访问 → 会提示「无法读取」而不会闪退；真实场景的跨目录访问增强方案见 ROADMAP 阶段6

## 五、API 依据（官方开发者文档）

| 用到的能力 | 官方文档位置 |
|---|---|
| 目录遍历 `fs.listFileSync` | developer.kaihong.com → 接口文档 → API 接口 → `@ohos.file.fs` |
| 文件属性 `fs.statSync`（大小/时间/类型） | 同上 |
| UI 组件 List/Grid/TextInput/Menu | 开发指南 → 北向应用开发 → ArkTS 声明式开发 |
| 页面与 UIAbility 传值 `AppStorage` | 同上（应用模型 Stage） |
| 键盘事件 `onKeyEvent`、手势 `TapGesture` | 同上（事件与手势） |

## 六、下一步

ROADMAP 阶段 1~6 已全部完成并编译通过。可选的后续增强方向：
- 回收站跨会话保留大文件（当前用 preferences 记录映射，文件本身在沙箱 `.recycle_bin`）
- 递归搜索支持 FAF 提权视图（受系统 FAF 接口限制，当前仅沙箱路径可用）
- 归档压缩/解压、文件分享、按内容全文搜索

**直接对 AI 说具体功能即可增量升级，无需改动已有代码结构。**

## 七、关于 NTFS 分区显示空白（系统层问题，非本应用可修复）

开鸿 OS **支持 NTFS**（内核 `ntfs3` 驱动 + 用户态 `ntfs-3g`），但「挂载不成功」的分区在文件管理器下会显示空白。
这与本应用代码无关，也不是给应用加权限能解决的：

- **最常见原因**：Windows 的「快速启动 / 休眠」。Win10/11 默认「关机」并非真正关机，而是把内核会话写进 **C 盘根目录的 `hiberfil.sys`**（休眠文件只存在于系统盘），且**不执行文件系统的正常卸载**。
  - **C 盘**：含 `hiberfil.sys`，被识别为 *hibernated volume*，最严重（`ntfs-3g` 报 `Windows is hibernated, refused to mount`，连只读都拒）。
  - **其他 NTFS 数据盘**：关键在于——**快速启动在关机时不卸载文件系统，任何「正在使用中」的卷会连内核会话一起被冻结**，于是另一系统看到的是「未干净卸载」的卷。判断标准是**关机瞬间该卷有没有被进程占用（持有文件句柄）**，不是盘上数据多不多、也不是 AppData 在哪。
    - **D 盘（装软件）可见**：exe / `Program Files` 是**静态只读**资产，只要关机时没有程序正在执行 D 盘上的文件、没打开 D 盘的文件，D 盘就没有占用句柄，会被正常卸载 → 干净可挂。装了多少 exe 无关。
    - **E 盘（重定向用户目录）不可见**：桌面 / 文档 / 下载 / 图片被重定向到 E，Explorer 和资源管理器一直开着这些目录、各种程序持有这些文件夹里的文件句柄；关机时这些句柄随内核会话一起冻结，E 盘被留在「使用中」状态 → 开鸿视为未干净卸载 / hibernated，拒绝挂载。**冻结的是这些文件夹里的文件句柄，不是 AppData**（AppData 没重定向时仍在 C 盘）。
  - 所以「3 个 NTFS 只看到 1 个」的判据是**关机瞬间哪些卷有未关闭的文件句柄**。开鸿的 `ntfs3` 内核驱动见 dirty 就拒（`volume is dirty and "force" flag is not set`），`ntfs-3g` 略宽容但仍会拒绝 hibernated 卷。
  - 排查：Windows 管理员 CMD 执行 `fsutil dirty query C:` / `E:` / 各盘符，直接看哪个卷是 Dirty；开鸿侧 `dmesg | grep -i ntfs` 看具体是 hibernated 还是 dirty。
- **其次**：BitLocker 加密卷，开鸿识别不出 NTFS 格式。

**为什么 PE 能读、开鸿不能？** 两者驱动不同，不是权限问题：
- WinPE 用的是微软原厂 `ntfs.sys`，NTFS 是微软自家格式，它能**重放 `$LogFile` 日志**把 dirty 卷恢复到一致状态再挂载（微软官方文档：PE 可绕过 ACL/NTFS 权限访问 NTFS）。PE 能明文看到文件，也反证了卷**没有加密**。
- 开鸿的 `ntfs3` / `ntfs-3g` 是逆向实现，无法安全重放微软的专有日志，看到 dirty 位就保守拒绝。这是驱动能力差异，不是开鸿「不支持 NTFS」。
- 本应用跑在这套驱动之上，还额外受应用沙箱隔离，更无能为力。

修复须在 **Windows 侧**操作：
1. 管理员命令提示符执行 `powercfg /h off`（关闭休眠+快速启动，一劳永逸）
2. 再执行 `shutdown /s /t 0`（完全关机，非重启），然后进开鸿
3. 若卷仍 dirty，在 Windows 执行 `chkdsk C: /f` 并重启自检；BitLocker 卷需先解密
4. 临时应急（不改 Windows 设置）：Windows 里按住 **Shift** 点「关机」，或直接点「重启」——这两种都不触发快速启动，卷保持干净

应用侧为何无能为力：`volumeManager`（列卷/挂载）是**系统接口**，需 `ohos.permission.STORAGE_MANAGER` 权限，
三方应用调用直接返回 `202 The caller is not a system application`；且应用沙箱默认隔离 `/mnt`、`/storage` 下的外置卷。
