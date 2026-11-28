# 提权版使用指南（system_core + FAF 双视图）

> 本工程为**个人自用**配置，已尽量申请高级权限。不保证上架合规。

## 一、先说清楚能做什么、不能做什么

OpenHarmony 的文件访问是**四层**控制，提权只动最后一层：

| 层 | 机制 | 提权能否绕过 |
|---|---|---|
| 1 | 应用沙箱（mount namespace） | ❌ 不能 |
| 2 | 文件 DAC 权限（uid/gid） | ❌ 不能 |
| 3 | SELinux MAC | ❌ 不能 |
| 4 | 应用权限 / APL | ✅ 本版已提到最高 |

所以：
- **不能**靠改 APL 让 `fs.listFileSync('/')` 直接读到真实根目录——前三层会拦。
- **能**用 FAF（File Access Framework，系统原生文件管理器同款通道）访问各个卷和真实目录——这是系统服务**代表你**去读，绕开了沙箱，属于官方设计的合法路径。

两种视图模式：
- **用户文件夹**：开鸿友好的「文档 / 下载 / 图片 / 音频 / 视频 / 相机」
- **Linux 视图**：列出所有存储卷（相当于 `/`、`/home`、各盘符的挂载点），逐层下钻

## 二、关键限制（务必先读）

1. **FAF 依赖设备上的文件管理服务在线**。开鸿 6.1 原生文件管理器能列出你的 4 个卷，说明服务在——所以本方案可行。若换到裁剪版系统可能失效。
2. **NTFS 卷显示空白的根因未变**：FAF 能列卷、能读**已成功挂载**的卷。如果某个 NTFS 卷在开鸿侧根本没挂载成功（之前关快速启动后仍空白），FAF 也读不出内容——这是系统挂载层问题，应用侧无解。
3. **写操作（复制/删除/重命名）在 FAF 卷路径下不生效**：阶段2 的 FileOps 基于 `fs` 路径 API，只在你自己的沙箱目录里可写。在 FAF 卷里请以**只读浏览**为主；写操作请切回「普通」模式在沙箱内使用。

## 三、编译前必须确认的一件事（SDK 声明补丁）

API 23 起官方把 `@ohos.file.fileAccess` 的 `.d.ts` 掏空了（空 namespace），
但设备实现还在。本工程已把本机 SDK 的这个文件**补回最小可用声明**：

每个 SDK 版本有 **两份** 副本需要补（`ets\api` 与 `js\api`），共 4 个文件：

- `E:\Users\iGame16\AppData\Local\26.0.0\ets\api\@ohos.file.fileAccess.d.ts`
- `E:\Users\iGame16\AppData\Local\26.0.0\js\api\@ohos.file.fileAccess.d.ts`
- `E:\Users\iGame16\AppData\Local\23\ets\api\@ohos.file.fileAccess.d.ts`
- `E:\Users\iGame16\AppData\Local\23\js\api\@ohos.file.fileAccess.d.ts`

原始空文件已备份为 `*.d.ts.bak_empty`。**换机器 / 重装 SDK 后需重新打这个补丁**，
否则 `fileAccess.*` 类型会报错。补丁内容就用本工程 `SDK补丁\@ohos.file.fileAccess.d.ts`。

> ⚠️ 只补 `ets\api` 不够：`arkts_check` 等静态检查工具会解析 `js\api` 下的空声明，
> 报「Namespace fileAccess has no exported member」之类的假错。真实编译链 hvigor 以
> `ets\api` 为准，但为消除检查器误报，两处都必须补。若已补齐仍报类型缺失，
> 多为检查器缓存，重启 DevEco Studio / 清 `.cache` 后再验。

> 如果你不放心改 SDK，也可以不改：删掉 FafEngine.ets 里对 `fileAccess.` 的类型引用会很麻烦，
> 建议保持补丁。

## 四、提权签名步骤（每次重新签名都要做）

签名模板已改好（两个 SDK 版本都改了），位置：

- `...\26.0.0\toolchains\lib\UnsgnedReleasedProfileTemplate.json`
- `...\23\toolchains\lib\UnsgnedReleasedProfileTemplate.json`

改动内容：
- `"apl": "system_core"`
- `"app-feature": "hos_system_app"`
- `"allowed-acls"` 里加入 `FILE_ACCESS_MANAGER`、`STORAGE_MANAGER`、`MOUNT_UNMOUNT_MANAGER` 等

原始模板备份为 `*.bak_before_root`。

**步骤：**
1. 用 DevEco Studio 打开工程，等同步完成
2. `File → Project Structure → Signing Configs` → 点 **Automatically generate signature**
   （会自动登录账号、用改好的模板重新生成 .p12/.cer/.p7b）
3. **确认** `build-profile.json5` 的 `products.default` 里有 `"signingConfig": "default"`
   （上次踩过的坑：没有这行就只产 unsigned 包）
4. `Build → Rebuild Project`
5. 装 `entry-default-signed.hap`（带 unsigned 的不要装）
6. 验证权限是否生效：`hdc shell bm dump -n com.kaihong.testmanager | grep -i apl`

## 五、使用方法

1. 打开 App，工具栏有三个模式按钮：**普通 / 用户文件夹 / Linux视图**
2. 默认「普通」= 沙箱模式（原来的行为）
3. 点「用户文件夹」→ 进入内置存储，侧边栏有文档/下载/图片等快捷项
4. 点「Linux视图」→ 列出所有存储卷，点任意卷逐层下钻
5. 两个按钮变灰 = 提权通道不可用，检查第四步签名和权限

## 六、验证 / 排错

- 模式按钮灰色 → 提权没生效：`bm dump` 看 apl 是不是 system_core
- 能进模式但卷为空 → 设备文件管理服务未注册该卷，或卷未挂载
- 某卷点进去空白 → 该 NTFS 卷在开鸿侧未成功挂载（系统层问题）
- 编译报 `fileAccess` 相关类型错 → 第三节的 SDK 声明补丁没打上
