// KaihongOS 文件管理器 - 主页面
// 阶段1（v0.1.0）：基础框架 + 目录导航 + 文件列表 + 多选
// 阶段3（v0.4.0）：修复双击进入文件夹 + 右键菜单 + 双击打开 + 鼠标框选 + 属性对话框
//
// 设计目标（对齐 Windows 资源管理器的基础交互，重点修复原生管理器两大痛点）：
//   1. Ctrl+A 可全选「当前可见目录」的全部条目
//   2. 选择状态独立于滚动 —— Ctrl+点选后翻页/滚动，已选项不会丢失，Shift 可跨屏范围选
//
// UI 组件：List / Grid / TextInput / Button / Menu（ArkUI，官方文档「UI开发 → ArkTS组件」）
// 文件 API：@ohos.file.fs（只读操作，保证阶段1零风险）
import promptAction from '@ohos.promptAction';
import common from '@ohos.app.ability.common';
import fs from '@ohos.file.fs';
import { Want } from '@kit.AbilityKit';
import { fileUri } from '@kit.CoreFileKit';
import { KeyCode } from '@kit.InputKit';
import { componentUtils } from '@kit.ArkUI';
import { FileEntry } from '../model/FileEntry';
import { FileUtils, DirResult } from '../utils/FileUtils';
import { FileOps, OpResult } from '../utils/FileOps';
import { PickerHelper, PickDirResult } from '../utils/PickerHelper';
import { FafEngine, FafVolume } from '../utils/FafEngine';
import { SearchHelper, FILTER_ALL, FILTER_IMAGE, FILTER_DOC, FILTER_MEDIA,
  FILTER_ARCHIVE, FILTER_CODE, FILTER_FOLDER } from '../utils/SearchHelper';
import { PreviewHelper } from '../utils/PreviewHelper';
import { FavoritesStore, Favorite } from '../utils/FavoritesStore';
import { TabState } from '../model/TabState';
import { FileDataSource } from '../utils/FileDataSource';
import { RecycleBin, RecycleResult } from '../utils/RecycleBin';

// 侧边栏快捷位置
interface QuickLink {
  name: string;
  path: string;
  icon: string;
}

const COLOR_SELECTED: string = '#CCE4FF';
const COLOR_TEXT_SECONDARY: string = '#666666';
const COLOR_BG_LIST: string = '#FAFAFA';
const COLOR_BG_STATUS: string = '#F0F0F0';

@Entry
@Component
struct Index {
  // ---------- 导航状态 ----------
  @State currentPath: string = '';
  @State addressInput: string = '';
  historyStack: string[] = [];      // 后退/前进历史栈
  @State historyIndex: number = -1; // @State 以驱动按钮可用态刷新

  // ---------- 列表状态 ----------
  // allEntries = 原始完整数据（导航加载结果）；entries = 经过搜索/筛选后的展示数据
  // 这样搜索只在展示层过滤，不破坏原始目录数据，清空搜索即可完全还原
  allEntries: FileEntry[] = [];
  @State entries: FileEntry[] = [];
  @State loadError: string = '';

  // ---------- 阶段5：预览 / 收藏 / 多标签 ----------
  @State previewVisible: boolean = false;
  @State previewKind: string = '';             // image | text
  @State previewTitle: string = '';
  @State previewImageUri: string = '';
  @State previewText: string = '';
  @State previewNote: string = '';
  previewEntryPath: string = '';               // 当前预览条目的路径
  @State favorites: Favorite[] = [];           // 收藏列表（侧边栏展示）
  @State favoritePathsKey: number = 0;         // 驱动收藏高可用态刷新

  // ---------- 阶段5：多标签页 ----------
  @State tabs: TabState[] = [];
  @State activeTabId: number = 0;
  private nextTabId: number = 1;

  // ---------- 阶段6：性能 / 主题 / 回收站 ----------
  FileData: FileDataSource = new FileDataSource();  // LazyForEach 数据源
  @State isDark: boolean = false;                   // 深色主题开关
  @State recycleCount: number = 0;                  // 回收站条目数
  @State inRecycleBin: boolean = false;             // 当前是否在回收站视图

  // ---------- 阶段4：搜索与筛选 ----------
  @State searchVisible: boolean = false;       // 搜索栏是否展开
  @State searchKeyword: string = '';           // 关键字
  @State searchFilter: string = FILTER_ALL;    // 类型筛选
  @State showHidden: boolean = false;          // 显示隐藏文件开关
  @State searchingRecursive: boolean = false;  // 是否正在递归搜索
  @State recursiveMode: boolean = false;       // 当前展示的是递归搜索结果
  @State searchResultNote: string = '';        // 结果提示（如截断）

  // ---------- 选择状态（整体替换数组以触发 UI 刷新） ----------
  @State selectedPaths: string[] = [];
  selectedSet: Set<string> = new Set<string>(); // 查询用镜像，选中判断 O(1)
  @State anchorIndex: number = -1;              // Shift 范围选择的锚点

  // ---------- 视图 / 排序 ----------
  @State isListView: boolean = true;            // true=列表视图 false=图标视图
  @State sortKey: string = 'name';              // name | size | time | type
  @State sortAsc: boolean = true;

  // ---------- 侧边栏 ----------
  @State quickLinks: QuickLink[] = [];

  // ---------- 提权 / 双视图 ----------
  // browseMode: 'normal' 普通沙箱模式；'friendly' 用户文件夹模式；'linux' 传统卷视图（FAF）
  @State browseMode: string = 'normal';
  @State fafVolumes: FafVolume[] = [];
  @State fafReady: boolean = false;   // FAF（提权通道）是否可用
  @State showModeHint: boolean = false;

  // ---------- 阶段2：文件操作 ----------
  // 剪贴板（应用内状态，退出即失效）；isCut=true 表示剪切，粘贴后清空
  clipboardPaths: string[] = [];
  clipboardCut: boolean = false;
  @State clipboardCount: number = 0; // 驱动「粘贴」按钮可用态

  // 新建文件夹 / 重命名 共用的输入对话框
  @State dialogVisible: boolean = false;
  @State dialogTitle: string = '';
  @State dialogInput: string = '';
  dialogTargetPath: string = '';       // 重命名目标，新建时为空
  dialogMode: 'newFolder' | 'rename' = 'newFolder';

  // ---------- 阶段3：右键菜单 / 属性对话框 / 框选 ----------
  @State contextMenuVisible: boolean = false;  // 右键菜单（bindContextMenu 控制开关）
  contextEntry: FileEntry | null = null;       // 右键/属性目标条目
  @State propsVisible: boolean = false;        // 属性对话框
  @State propsLines: string[] = [];            // 属性内容（每行一条）
  // 框选：拖拽矩形（相对内容区坐标）；@State 驱动矩形重绘
  @State marqueeVisible: boolean = false;
  @State marqueeX: number = 0;
  @State marqueeY: number = 0;
  @State marqueeW: number = 0;
  @State marqueeH: number = 0;
  marqueeAnchorX: number = 0;
  marqueeAnchorY: number = 0;
  // 窗口坐标系下的矩形（与 getRectangleById 的 windowOffset 同系，用于求交）
  marqueeWinX: number = 0;
  marqueeWinY: number = 0;
  marqueeWinW: number = 0;
  marqueeWinH: number = 0;
  marqueeAnchorWinX: number = 0;
  marqueeAnchorWinY: number = 0;
  // 自建双击检测：记录上一次单击的路径与时间（毫秒），窗口 350ms
  lastTapPath: string = '';
  lastTapTime: number = 0;

  // ---------- 键盘修饰键状态（用于 Ctrl+点击 / Shift+点击 / Ctrl+A） ----------
  // 修饰键状态统一从事件的 getModifierKeyState() 实时读取，不再依赖 KeyEvent 的收尾配对
  // （点击类事件 ClickEvent 与按键类事件 KeyEvent 都支持 getModifierKeyState，API 12+）

  // ==================================================================
  // 生命周期
  // ==================================================================

  aboutToAppear(): void {
    // 优先读 EntryAbility 放入 AppStorage 的沙箱目录；读不到再走 getContext 兜底
    let filesDir: string = AppStorage.get<string>('filesDir') ?? '';
    let cacheDir: string = AppStorage.get<string>('cacheDir') ?? '';
    if (filesDir === '') {
      try {
        // UIAbility 的 context 有 filesDir；用 as 断言避免基类 Context 类型告警
        const ctx = getContext(this) as common.UIAbilityContext;
        filesDir = ctx.filesDir;
      } catch (e) {
        filesDir = '/';
      }
    }
    if (cacheDir === '') {
      try {
        const ctx = getContext(this) as common.UIAbilityContext;
        cacheDir = ctx.cacheDir;
      } catch (e) {
        cacheDir = '';
      }
    }
    this.initQuickLinks(filesDir, cacheDir);
    // 阶段5：初始化第一个标签
    this.tabs = [this.makeTab(filesDir !== '' ? filesDir : '/')];
    this.activeTabId = this.tabs[0].id;
    this.enterDirectory(filesDir !== '' ? filesDir : '/', true);
    // 异步探测提权通道（FAF）：成功则解锁「用户文件夹 / 传统视图」双模式
    this.initFaf();
    // 阶段5：初始化收藏夹持久化
    try {
      const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      FavoritesStore.init(ctx).then(() => this.refreshFavorites());
      // 阶段6：初始化回收站
      RecycleBin.init(ctx).then(() => {
        this.recycleCount = RecycleBin.count();
      });
    } catch (e) {
      // 忽略：收藏/回收站功能降级为不可用，不影响主流程
    }
  }

  refreshRecycleCount(): void {
    this.recycleCount = RecycleBin.count();
  }

  // 进入回收站视图
  enterRecycleBin(): void {
    if (!RecycleBin.isReady()) {
      this.toast('回收站尚未就绪');
      return;
    }
    this.saveActiveTab();
    this.inRecycleBin = true;
    this.currentPath = 'recycle://bin';
    this.addressInput = '回收站';
    this.allEntries = RecycleBin.list();
    this.applyFilterToView();
    this.loadError = '';
    this.clearSelection();
    this.toast('回收站：选中项目后点工具栏「还原」或「彻底删除」');
  }

  // 退出回收站（回到沙箱主目录）
  exitRecycleBin(): void {
    this.inRecycleBin = false;
    this.enterDirectory(this.sandboxHome() !== '' ? this.sandboxHome() : '/', false);
  }

  refreshFavorites(): void {
    this.favorites = FavoritesStore.list();
    this.favoritePathsKey = this.favoritePathsKey + 1;
  }

  isFavorite(path: string): boolean {
    for (const f of this.favorites) {
      if (f.path === path) {
        return true;
      }
    }
    return false;
  }

  // ==================================================================
  // 阶段5：多标签页（快照式：切换时保存当前页、恢复目标页）
  // ==================================================================

  makeTab(path: string): TabState {
    const id: number = this.nextTabId;
    this.nextTabId = this.nextTabId + 1;
    return {
      id: id,
      title: this.dirLabel(path),
      path: path,
      history: [path],
      historyIndex: 0,
      sortKey: this.sortKey,
      sortAsc: this.sortAsc,
      isListView: this.isListView,
      browseMode: this.browseMode
    };
  }

  activeTab(): TabState | undefined {
    for (const t of this.tabs) {
      if (t.id === this.activeTabId) {
        return t;
      }
    }
    return undefined;
  }

  // 把当前页面状态写回活跃标签（整体替换数组元素以触发刷新）
  saveActiveTab(): void {
    const idx: number = this.tabs.findIndex((t: TabState): boolean => t.id === this.activeTabId);
    if (idx < 0) {
      return;
    }
    const updated: TabState = {
      id: this.activeTabId,
      title: this.currentPath === '' ? '起始页' : this.dirLabel(this.currentPath),
      path: this.currentPath,
      history: this.historyStack.slice(),
      historyIndex: this.historyIndex,
      sortKey: this.sortKey,
      sortAsc: this.sortAsc,
      isListView: this.isListView,
      browseMode: this.browseMode
    };
    const next: TabState[] = this.tabs.slice();
    next[idx] = updated;
    this.tabs = next;
  }

  newTab(): void {
    this.saveActiveTab();
    const home: string = this.sandboxHome() !== '' ? this.sandboxHome() : '/';
    const tab: TabState = this.makeTab(home);
    this.tabs = this.tabs.concat([tab]);
    this.activeTabId = tab.id;
    this.enterDirectory(home, false);
    this.toast(`已新建标签（共 ${this.tabs.length} 个）`);
  }

  closeTab(id: number): void {
    if (this.tabs.length <= 1) {
      this.toast('至少保留一个标签');
      return;
    }
    const idx: number = this.tabs.findIndex((t: TabState): boolean => t.id === id);
    if (idx < 0) {
      return;
    }
    if (id === this.activeTabId) {
      this.saveActiveTab();
      const remaining: TabState[] = this.tabs.filter((t: TabState): boolean => t.id !== id);
      this.tabs = remaining;
      const target: TabState = remaining[idx > 0 ? idx - 1 : 0];
      this.activeTabId = target.id;
      this.restoreTab(target);
    } else {
      this.tabs = this.tabs.filter((t: TabState): boolean => t.id !== id);
    }
  }

  switchTab(id: number): void {
    if (id === this.activeTabId) {
      return;
    }
    this.saveActiveTab();
    const target: TabState | undefined = this.tabs.find((t: TabState): boolean => t.id === id);
    if (target === undefined) {
      return;
    }
    this.activeTabId = id;
    this.restoreTab(target);
  }

  // 恢复标签状态到页面（走 enterDirectory 重新加载该目录内容）
  restoreTab(tab: TabState): void {
    this.sortKey = tab.sortKey;
    this.sortAsc = tab.sortAsc;
    this.isListView = tab.isListView;
    this.browseMode = tab.browseMode;
    this.historyStack = tab.history.slice();
    this.historyIndex = tab.historyIndex;
    this.clearSelection();
    this.searchKeyword = '';
    this.searchFilter = FILTER_ALL;
    this.recursiveMode = false;
    this.searchResultNote = '';
    const path: string = tab.path !== '' ? tab.path : this.sandboxHome();
    if (FafEngine.isFafPath(path)) {
      this.enterFafDirectory(path, false);
    } else {
      this.enterDirectory(path, false);
    }
  }

  // 探测 FAF 通道：需要签名提权到 system_core + FILE_ACCESS_MANAGER 权限
  async initFaf(): Promise<void> {
    try {
      const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      const vols: FafVolume[] = await FafEngine.init(ctx);
      this.fafVolumes = vols;
      this.fafReady = FafEngine.isReady();
    } catch (e) {
      this.fafReady = false;
    }
  }

  // 切换浏览模式
  switchMode(mode: string): void {
    if (mode === 'normal') {
      this.browseMode = 'normal';
      this.rebuildNormalLinks();
      this.enterDirectory(this.sandboxHome(), true);
      return;
    }
    if (!this.fafReady) {
      promptAction.showToast({
        message: '提权通道不可用：请确认已用 system_core 签名重新安装，且设备文件管理服务在线',
        duration: 4000
      });
      return;
    }
    this.browseMode = mode;
    if (mode === 'friendly') {
      // 用户文件夹模式：进入内置存储根，里面就是文档/下载/图片等标准目录
      const local: FafVolume | undefined = this.fafVolumes.find((v: FafVolume): boolean => v.isLocalDisk);
      if (local !== undefined) {
        this.enterFafDirectory(local.uri, true);
      } else {
        // 无本地磁盘卷时，尝试标准用户目录 uri
        this.enterFafDirectory('file://docs/storage/Users/currentUser', true);
      }
    } else {
      // 传统视图：列出所有卷（相当于 Linux 的各挂载点）
      this.enterDirectory('faf://volumes', true);
    }
  }

  sandboxHome(): string {
    return AppStorage.get<string>('filesDir') ?? '/';
  }

  // 恢复普通模式的侧边栏
  rebuildNormalLinks(): void {
    this.initQuickLinks(this.sandboxHome(), AppStorage.get<string>('cacheDir') ?? '');
  }

  // 传统视图：把各卷作为条目展示（伪目录，currentPath 设为特殊标记）
  showVolumeRoots(): void {
    const entries: FileEntry[] = [];
    for (const v of this.fafVolumes) {
      entries.push({
        name: v.name,
        path: v.uri,
        isDir: true,
        size: 0,
        mtime: 0,
        ext: ''
      });
    }
    this.currentPath = 'faf://volumes';
    this.addressInput = '此电脑（各个存储卷）';
    this.syncActiveTabLocation('faf://volumes');
    this.allEntries = entries;
    this.applyFilterToView();
    this.loadError = '';
    this.selectedPaths = [];
    this.selectedSet = new Set<string>();
    this.anchorIndex = -1;
  }

  // 进入一个 FAF 目录（异步确保节点缓存就绪）
  async enterFafDirectory(uri: string, pushHistory: boolean): Promise<void> {
    const ready: boolean = await FafEngine.ensureNode(uri);
    if (!ready) {
      promptAction.showToast({ message: '无法访问该目录（卷未挂载或权限不足）', duration: 4000 });
      return;
    }
    const result: DirResult = FafEngine.listDirectory(uri, this.sortKey, this.sortAsc);
    if (!result.ok) {
      promptAction.showToast({ message: result.error, duration: 4000 });
      return;
    }
    if (pushHistory) {
      if (this.historyIndex < this.historyStack.length - 1) {
        this.historyStack = this.historyStack.slice(0, this.historyIndex + 1);
      }
      this.historyStack.push(uri);
      this.historyIndex = this.historyStack.length - 1;
    }
    this.applyResult(uri, result);
  }

  // ==================================================================
  // 初始化：侧边栏快捷位置（启动时探测哪些路径可访问，按系统实际授权动态显示）
  // ==================================================================

  initQuickLinks(filesDir: string, cacheDir: string): void {
    const candidates: QuickLink[] = [
      { name: '应用文件（沙箱）', path: filesDir, icon: '📁' },
      { name: '应用缓存（沙箱）', path: cacheDir, icon: '🗂️' },
      { name: '存储', path: '/storage', icon: '💾' },
      { name: '数据', path: '/data', icon: '💿' },
      { name: '根目录', path: '/', icon: '🖥️' }
    ];
    const links: QuickLink[] = [];
    for (const c of candidates) {
      if (c.path === '') {
        continue;
      }
      if (c.path === filesDir || FileUtils.canList(c.path)) {
        links.push(c);
      }
    }
    // 兜底：全部探测失败时至少保留应用沙箱目录
    if (links.length === 0 && filesDir !== '') {
      links.push({ name: '应用文件（沙箱）', path: filesDir, icon: '📁' });
    }
    this.quickLinks = links;
  }

  // ==================================================================
  // 导航
  // ==================================================================

  enterDirectory(path: string, pushHistory: boolean): void {
    // 卷根目录伪路径：直接展示各卷，不加载条目
    if (path === 'faf://volumes') {
      this.showVolumeRoots();
      return;
    }
    // FAF 提权路径：异步走系统文件管理服务
    if (FafEngine.isFafPath(path)) {
      this.enterFafDirectory(path, pushHistory);
      return;
    }
    // 普通沙箱路径
    const result: DirResult = FileUtils.loadDirectory(path, this.sortKey, this.sortAsc);
    if (!result.ok) {
      promptAction.showToast({ message: result.error });
      // 首次进入也展示错误态；导航中途失败则保持原视图不跳转
      if (this.historyStack.length === 0) {
        this.applyResult(path, result);
      }
      return;
    }
    if (pushHistory) {
      // 截断「前进」方向的历史，再压栈（与浏览器行为一致）
      if (this.historyIndex < this.historyStack.length - 1) {
        this.historyStack = this.historyStack.slice(0, this.historyIndex + 1);
      }
      this.historyStack.push(path);
      this.historyIndex = this.historyStack.length - 1;
    }
    this.applyResult(path, result);
  }

  // 导航落定后同步活跃标签的标题与路径（轻量，不改历史栈，避免与 goBack/goForward 冲突）
  syncActiveTabLocation(path: string): void {
    const idx: number = this.tabs.findIndex((t: TabState): boolean => t.id === this.activeTabId);
    if (idx < 0) {
      return;
    }
    const t: TabState = this.tabs[idx];
    if (t.path === path) {
      return;
    }
    const updated: TabState = {
      id: t.id,
      title: path === '' ? '起始页' : this.dirLabel(path),
      path: path,
      history: t.history,
      historyIndex: t.historyIndex,
      sortKey: t.sortKey,
      sortAsc: t.sortAsc,
      isListView: t.isListView,
      browseMode: t.browseMode
    };
    const next: TabState[] = this.tabs.slice();
    next[idx] = updated;
    this.tabs = next;
  }

  applyResult(path: string, result: DirResult): void {
    this.currentPath = path;
    this.addressInput = path;
    this.syncActiveTabLocation(path);
    this.allEntries = result.entries;
    this.recursiveMode = false;
    this.applyFilterToView();
    this.loadError = result.error;
    // 换目录后清空选择（Windows 行为）
    this.selectedPaths = [];
    this.selectedSet = new Set<string>();
    this.anchorIndex = -1;
  }

  // ==================================================================
  // 阶段4：搜索与筛选（展示层过滤，原始 allEntries 不受影响）
  // ==================================================================

  // 把 allEntries 按当前关键字/类型/隐藏开关过滤到 entries
  applyFilterToView(): void {
    if (this.recursiveMode) {
      // 递归结果已是命中集合，仅在结果内做类型/隐藏二次过滤
      this.entries = SearchHelper.filterCurrent(
        this.allEntries, '', this.searchFilter, this.showHidden);
      this.FileData.setData(this.entries);
      return;
    }
    this.entries = SearchHelper.filterCurrent(
      this.allEntries, this.searchKeyword, this.searchFilter, this.showHidden);
    this.FileData.setData(this.entries);
  }

  // 关键字/筛选变化时即时刷新（当前目录模式）
  onSearchChanged(value: string): void {
    this.searchKeyword = value;
    if (!this.recursiveMode) {
      this.applyFilterToView();
    }
  }

  onFilterChanged(filter: string): void {
    this.searchFilter = filter;
    if (this.recursiveMode) {
      this.runRecursiveSearch();
    } else {
      this.applyFilterToView();
    }
  }

  toggleShowHidden(): void {
    this.showHidden = !this.showHidden;
    this.applyFilterToView();
    this.toast(this.showHidden ? '已显示隐藏文件' : '已隐藏隐藏文件');
  }

  toggleSearchBar(): void {
    this.searchVisible = !this.searchVisible;
    if (!this.searchVisible) {
      this.clearSearch();
    }
  }

  // 清空搜索，完全还原到进入目录时的原始列表
  clearSearch(): void {
    this.searchKeyword = '';
    this.searchFilter = FILTER_ALL;
    this.recursiveMode = false;
    this.searchResultNote = '';
    if (this.currentPath === 'faf://volumes') {
      this.allEntries = this.fafVolumes.map((v: FafVolume): FileEntry => ({
        name: v.name, path: v.uri, isDir: true, size: 0, mtime: 0, ext: ''
      }));
    } else if (FafEngine.isFafPath(this.currentPath)) {
      const r: DirResult = FafEngine.listDirectory(this.currentPath, this.sortKey, this.sortAsc);
      if (r.ok) { this.allEntries = r.entries; }
    } else {
      const r: DirResult = FileUtils.loadDirectory(this.currentPath, this.sortKey, this.sortAsc);
      if (r.ok) { this.allEntries = r.entries; }
    }
    this.applyFilterToView();
  }

  // 递归搜索：仅沙箱路径可用（FAF URI 走系统服务，无 fs 递归接口）
  runRecursiveSearch(): void {
    if (FafEngine.isFafPath(this.currentPath) || this.currentPath === 'faf://volumes') {
      this.toast('递归搜索暂不支持提权视图，请在普通沙箱目录使用');
      return;
    }
    if (this.currentPath === '') {
      return;
    }
    this.searchingRecursive = true;
    const r: DirResult = SearchHelper.searchRecursive(
      this.currentPath, this.searchKeyword, FILTER_ALL, this.showHidden);
    this.searchingRecursive = false;
    if (!r.ok) {
      this.toast(r.error);
      return;
    }
    this.allEntries = r.entries;
    this.recursiveMode = true;
    this.applyFilterToView();
    this.searchResultNote = r.error !== '' ? r.error :
      `递归找到 ${this.entries.length} 项`;
  }

  goBack(): void {
    if (this.inRecycleBin) {
      this.exitRecycleBin();
      return;
    }
    if (this.historyIndex <= 0) {
      return;
    }
    const target: string = this.historyStack[this.historyIndex - 1];
    if (target === 'faf://volumes') {
      this.historyIndex -= 1;
      this.showVolumeRoots();
      return;
    }
    if (FafEngine.isFafPath(target)) {
      this.enterFafDirectoryHistory(target, this.historyIndex - 1, false);
      return;
    }
    const result: DirResult = FileUtils.loadDirectory(target, this.sortKey, this.sortAsc);
    if (!result.ok) {
      promptAction.showToast({ message: result.error });
      return;
    }
    this.historyIndex -= 1;
    this.applyResult(target, result);
  }

  // FAF 历史跳转：成功后再更新 historyIndex
  async enterFafDirectoryHistory(uri: string, targetIndex: number, forward: boolean): Promise<void> {
    const ready: boolean = await FafEngine.ensureNode(uri);
    if (!ready) {
      promptAction.showToast({ message: '历史目录已失效（卷可能已卸载）' });
      return;
    }
    const result: DirResult = FafEngine.listDirectory(uri, this.sortKey, this.sortAsc);
    if (!result.ok) {
      promptAction.showToast({ message: result.error });
      return;
    }
    this.historyIndex = targetIndex;
    this.applyResult(uri, result);
  }

  goForward(): void {
    if (this.historyIndex >= this.historyStack.length - 1) {
      return;
    }
    const target: string = this.historyStack[this.historyIndex + 1];
    if (target === 'faf://volumes') {
      this.historyIndex += 1;
      this.showVolumeRoots();
      return;
    }
    if (FafEngine.isFafPath(target)) {
      this.enterFafDirectoryHistory(target, this.historyIndex + 1, true);
      return;
    }
    const result: DirResult = FileUtils.loadDirectory(target, this.sortKey, this.sortAsc);
    if (!result.ok) {
      promptAction.showToast({ message: result.error });
      return;
    }
    this.historyIndex += 1;
    this.applyResult(target, result);
  }

  goUp(): void {
    if (this.inRecycleBin) {
      this.exitRecycleBin();
      return;
    }
    if (this.currentPath === '' || this.currentPath === '/' || this.currentPath === 'faf://volumes') {
      return;
    }
    // FAF 提权路径：退回到上级 uri；已缓存的上级直接进，否则回卷列表
    if (FafEngine.isFafPath(this.currentPath)) {
      const parent: string = FileUtils.parentOf(this.currentPath);
      if (parent !== this.currentPath && FafEngine.hasNode(parent)) {
        this.enterFafDirectory(parent, true);
      } else {
        this.enterDirectory('faf://volumes', true);
      }
      return;
    }
    const parent: string = FileUtils.parentOf(this.currentPath);
    if (parent === this.currentPath) {
      return;
    }
    const result: DirResult = FileUtils.loadDirectory(parent, this.sortKey, this.sortAsc);
    if (!result.ok) {
      // 沙箱应用无法用 fs 直接访问应用目录之外的路径（如 /data、/storage），
      // 系统是刻意拒绝的。给出可操作的指引，而不是让用户面对裸的 permission denied。
      promptAction.showToast({
        message: '沙箱限制：无法直接访问该上级目录，请点工具栏「打开目录」授权后访问',
        duration: 4000
      });
      return;
    }
    this.historyStack = this.historyStack.slice(0, this.historyIndex + 1);
    this.historyStack.push(parent);
    this.historyIndex = this.historyStack.length - 1;
    this.applyResult(parent, result);
  }

  // 拉起系统目录选择器，让用户授权一个沙箱外的真实目录并进入浏览
  async pickAuthorizedDir(): Promise<void> {
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    const result: PickDirResult = await PickerHelper.pickDirectory(ctx);
    if (result.canceled) {
      return;
    }
    if (!result.ok) {
      promptAction.showToast({ message: `打开目录失败：${result.error}` });
      return;
    }
    // 验证该路径确实可列（授权是否生效）
    const check: DirResult = FileUtils.loadDirectory(result.path, this.sortKey, this.sortAsc);
    if (!check.ok) {
      promptAction.showToast({ message: `已选择但无法读取：${check.error}`, duration: 4000 });
      return;
    }
    // 加入快捷位置（若尚未存在），并进入
    if (!this.quickLinks.some((l: QuickLink): boolean => l.path === result.path)) {
      const newLink: QuickLink = {
        name: this.dirLabel(result.path),
        path: result.path,
        icon: '📂'
      };
      this.quickLinks = this.quickLinks.concat([newLink]);
    }
    this.enterDirectory(result.path, true);
  }

  dirLabel(path: string): string {
    const i: number = path.lastIndexOf('/');
    const name: string = i >= 0 ? path.slice(i + 1) : path;
    return name === '' ? path : name;
  }

  refresh(): void {
    if (this.currentPath === '') {
      return;
    }
    if (this.inRecycleBin) {
      this.allEntries = RecycleBin.list();
      this.applyFilterToView();
      this.refreshRecycleCount();
      return;
    }
    if (this.currentPath === 'faf://volumes') {
      this.initFaf().then(() => this.showVolumeRoots());
      return;
    }
    if (FafEngine.isFafPath(this.currentPath)) {
      this.enterFafDirectory(this.currentPath, false);
      return;
    }
    const result: DirResult = FileUtils.loadDirectory(this.currentPath, this.sortKey, this.sortAsc);
    this.applyResult(this.currentPath, result);
  }

  navigateFromAddress(): void {
    const p: string = this.addressInput.trim();
    if (p === '') {
      return;
    }
    this.enterDirectory(p, true);
    this.focusFileArea();
  }

  // ==================================================================
  // 选择逻辑（核心：解决原生管理器 Ctrl+A / 跨滚动多选失效的痛点）
  // ==================================================================

  isSelected(entry: FileEntry): boolean {
    return this.selectedSet.has(entry.path);
  }

  rebuildSelectedSet(): void {
    const s: Set<string> = new Set<string>();
    for (const p of this.selectedPaths) {
      s.add(p);
    }
    this.selectedSet = s;
  }

  // Ctrl+A：全选「当前可见目录」全部条目
  selectAllVisible(): void {
    const paths: string[] = [];
    for (const e of this.entries) {
      paths.push(e.path);
    }
    this.selectedPaths = paths;
    this.rebuildSelectedSet();
  }

  clearSelection(): void {
    this.selectedPaths = [];
    this.rebuildSelectedSet();
    this.anchorIndex = -1;
  }

  // Ctrl+点击：切换选中（不影响其他已选项）
  toggleSelect(entry: FileEntry, index: number): void {
    const next: string[] = [];
    for (const p of this.selectedPaths) {
      if (p !== entry.path) {
        next.push(p);
      }
    }
    if (!this.selectedSet.has(entry.path)) {
      next.push(entry.path);
    }
    this.selectedPaths = next;
    this.rebuildSelectedSet();
    this.anchorIndex = index;
  }

  // Shift+点击：从锚点到当前项的范围选择（可跨滚动屏）
  selectRange(anchor: number, target: number): void {
    const a: number = anchor < target ? anchor : target;
    const b: number = anchor < target ? target : anchor;
    if (a < 0 || b >= this.entries.length) {
      return;
    }
    const paths: string[] = [];
    for (let i: number = a; i <= b; i++) {
      paths.push(this.entries[i].path);
    }
    this.selectedPaths = paths;
    this.rebuildSelectedSet();
  }

  onItemClick(entry: FileEntry, index: number, event?: ClickEvent): void {
    // 修饰键直接从点击事件读取，事件未带（如键盘触发）时回退为普通单选
    const ctrl: boolean = event?.getModifierKeyState?.(['Ctrl']) ?? false;
    const shift: boolean = event?.getModifierKeyState?.(['Shift']) ?? false;
    if (ctrl) {
      this.toggleSelect(entry, index);
      this.focusFileArea();
      return;
    }
    if (shift && this.anchorIndex >= 0) {
      this.selectRange(this.anchorIndex, index);
      this.focusFileArea();
      return;
    }
    // 普通单击：单选 + 自建双击检测（350ms 内再次点同一项 = 双击）
    // 不再使用 TapGesture({count:2})：它与 onClick 并存时会被单击抢占，双击回调不触发
    this.selectedPaths = [entry.path];
    this.rebuildSelectedSet();
    this.anchorIndex = index;
    const now: number = new Date().getTime();
    if (this.lastTapPath === entry.path && (now - this.lastTapTime) < 350) {
      this.lastTapPath = '';
      this.lastTapTime = 0;
      this.openEntry(entry);
    } else {
      this.lastTapPath = entry.path;
      this.lastTapTime = now;
    }
    // 点击后把焦点收回文件区，保证后续 Ctrl+A 等快捷键可用
    this.focusFileArea();
  }

  // 双击 / Enter：文件夹进入；图片/文本用内置预览，其余用系统应用打开
  openEntry(entry: FileEntry): void {
    if (this.inRecycleBin) {
      this.toast('回收站中的项目请用工具栏「还原」或「彻底删除」');
      return;
    }
    if (entry.isDir) {
      this.enterDirectory(entry.path, true);
    } else if (PreviewHelper.isImage(entry)) {
      this.openImagePreview(entry);
    } else if (PreviewHelper.isText(entry)) {
      this.openTextPreview(entry);
    } else {
      this.openFileWithSystem(entry);
    }
  }

  // ---------- 阶段5：图片 / 文本预览 ----------
  openImagePreview(entry: FileEntry): void {
    this.previewKind = 'image';
    this.previewTitle = entry.name;
    this.previewImageUri = PreviewHelper.imageUri(entry.path);
    this.previewText = '';
    this.previewNote = '';
    this.previewEntryPath = entry.path;
    this.previewVisible = true;
  }

  openTextPreview(entry: FileEntry): void {
    const r = PreviewHelper.readText(entry.path);
    if (!r.ok) {
      this.toast(r.error);
      return;
    }
    this.previewKind = 'text';
    this.previewTitle = entry.name;
    this.previewText = r.content;
    this.previewNote = r.truncated ? '文件较大，仅预览前 512KB' : '';
    this.previewEntryPath = entry.path;
    this.previewVisible = true;
  }

  // 用系统应用打开（右键菜单保留此入口，便于查看原始格式）
  openFileWithSystemEntry(): void {
    if (this.contextEntry !== null) {
      this.openFileWithSystem(this.contextEntry as FileEntry);
    }
  }

  // 复制当前预览条目的路径到剪贴板
  copyPreviewPath(): void {
    if (this.previewEntryPath === '') {
      return;
    }
    const ok: boolean = PreviewHelper.copyToClipboard(this.previewEntryPath);
    this.toast(ok ? '路径已复制到剪贴板' : '复制失败');
  }

  // 复制选中项路径（右键菜单用）
  copySelectedPath(): void {
    if (this.selectedPaths.length === 0) {
      return;
    }
    const ok: boolean = PreviewHelper.copyToClipboard(this.selectedPaths[0]);
    this.toast(ok ? '路径已复制到剪贴板' : '复制失败');
  }

  // 收藏当前目录 / 取消收藏
  toggleFavorite(path: string, name: string): void {
    const added: boolean = FavoritesStore.toggle(path);
    this.refreshFavorites();
    this.toast(added ? `已收藏「${name}」` : `已取消收藏「${name}」`);
  }

  // 阶段3：双击文件 —— Want + startAbility 交给系统应用打开
  async openFileWithSystem(entry: FileEntry): Promise<void> {
    let uri: string = '';
    if (FafEngine.isFafPath(entry.path)) {
      // 提权视图的条目 path 本身就是 file:// URI
      uri = entry.path;
    } else {
      try {
        uri = fileUri.getUriFromPath(entry.path);
      } catch (e) {
        this.toast(`无法打开「${entry.name}」：路径转换失败`);
        return;
      }
    }
    const want: Want = {
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.default'],
      uri: uri,
      type: FileUtils.mimeOf(entry.ext),
      flags: 0x00000001  // FLAG_AUTH_READ_URI_PERMISSION：授予目标应用读取该 URI 的权限
    };
    try {
      const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      await ctx.startAbility(want);
    } catch (e) {
      // 系统无匹配应用，或沙箱文件未授权给外部应用
      this.toast(`无法打开「${entry.name}」：没有可用的应用，或该文件受沙箱保护`);
    }
  }

  openSelected(): void {
    if (this.selectedPaths.length === 1) {
      for (const e of this.entries) {
        if (e.path === this.selectedPaths[0]) {
          this.openEntry(e);
          break;
        }
      }
    }
  }

  // ==================================================================
  // 排序 / 视图切换
  // ==================================================================

  setSort(key: string): void {
    if (this.sortKey === key) {
      this.sortAsc = !this.sortAsc;
    } else {
      this.sortKey = key;
      this.sortAsc = true;
    }
    this.resort();
  }

  resort(): void {
    this.entries = FileUtils.sortEntries(this.entries, this.sortKey, this.sortAsc);
  }

  sortName(): string {
    if (this.sortKey === 'size') {
      return '大小';
    }
    if (this.sortKey === 'time') {
      return '修改时间';
    }
    if (this.sortKey === 'type') {
      return '类型';
    }
    return '名称';
  }

  sortLabel(): string {
    return `排序：${this.sortName()} ${this.sortAsc ? '↑' : '↓'}`;
  }

  toggleView(): void {
    this.isListView = !this.isListView;
    // 等新视图挂载后再把焦点移过去
    setTimeout(() => {
      this.focusFileArea();
    }, 60);
  }

  // ==================================================================
  // 阶段6：深色主题配色（集中管理，UI 各处调用）
  // ==================================================================
  themeBg(): string { return this.isDark ? '#1C1C1E' : '#FFFFFF'; }
  themeSurface(): string { return this.isDark ? '#2C2C2E' : '#F7F7F7'; }
  themeSurface2(): string { return this.isDark ? '#3A3A3C' : '#F0F0F0'; }
  themeListBg(): string { return this.isDark ? '#1C1C1E' : COLOR_BG_LIST; }
  themeText(): string { return this.isDark ? '#E8E8E8' : '#222222'; }
  themeTextSub(): string { return this.isDark ? '#98989D' : COLOR_TEXT_SECONDARY; }
  themeSelected(): string { return this.isDark ? '#3A5A80' : COLOR_SELECTED; }
  themeDialogBg(): string { return this.isDark ? '#2C2C2E' : '#FFFFFF'; }
  themeBorder(): string { return this.isDark ? '#3A3A3C' : '#E0E0E0'; }

  // 把焦点移到文件列表区（保证键盘事件被本页面捕获）
  focusFileArea(): void {
    try {
      this.getUIContext().getFocusController().requestFocus(this.isListView ? 'listArea' : 'gridArea');
    } catch (e) {
      // 低版本 SDK 无 focusController 时忽略，鼠标操作不受影响
    }
  }

  // 排序菜单（bindMenu）
  buildSortMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    items.push({ value: '按名称排序', action: () => { this.setSort('name'); } });
    items.push({ value: '按大小排序', action: () => { this.setSort('size'); } });
    items.push({ value: '按修改时间排序', action: () => { this.setSort('time'); } });
    items.push({ value: '按类型排序', action: () => { this.setSort('type'); } });
    items.push({
      value: this.sortAsc ? '切换为降序' : '切换为升序',
      action: () => {
        this.sortAsc = !this.sortAsc;
        this.resort();
      }
    });
    return items;
  }

  // ==================================================================
  // 键盘事件（onKeyEvent，冒泡到页面根节点统一处理）
  // 修饰键状态用官方 getModifierKeyState() 实时读取（API 12+），
  // 不再自己维护 ctrlDown/shiftDown —— 老写法在 PC 上漏 Up 事件会卡死状态位。
  // ==================================================================

  onKey(event: KeyEvent): boolean {
    // 注意：KeyEvent 没有 key 属性，只有 keyCode(number) 与 keyText(string)。
    // 一律用 keyCode + KeyCode 枚举判断，避免大小写/输入法差异。
    const code: number = event.keyCode;
    // getModifierKeyState 是可选方法（API 12+），用可选调用兼容低版本
    const ctrl: boolean = event.getModifierKeyState?.(['Ctrl']) ?? false;
    const shift: boolean = event.getModifierKeyState?.(['Shift']) ?? false;

    // 只处理按下事件，避免 KeyUp 时重复触发快捷键
    if (event.type !== KeyType.Down) {
      return false;
    }

    if (ctrl && code === KeyCode.KEYCODE_A) {
      this.selectAllVisible();   // 痛点1：Ctrl+A 全选可见文件
      return true;
    }
    if (code === KeyCode.KEYCODE_ESCAPE) {
      this.clearSelection();
      return true;
    }
    if (code === KeyCode.KEYCODE_F5) {
      this.refresh();
      return true;
    }
    // 退格键是 KEYCODE_DEL(2055)，不是 SPACE；删除键是 KEYCODE_FORWARD_DEL(2071)
    if (code === KeyCode.KEYCODE_DEL) {
      this.goBack();
      return true;
    }
    if (code === KeyCode.KEYCODE_ENTER) {
      this.openSelected();
      return true;
    }

    // ---------- 阶段2：文件操作快捷键 ----------
    if (code === KeyCode.KEYCODE_F2) {
      this.requestRename();
      return true;
    }
    if (ctrl && code === KeyCode.KEYCODE_C) {
      this.copySelection(false);
      return true;
    }
    if (ctrl && code === KeyCode.KEYCODE_X) {
      this.copySelection(true);
      return true;
    }
    if (ctrl && code === KeyCode.KEYCODE_V) {
      this.pasteClipboard();
      return true;
    }
    // 阶段5：Ctrl+T 新建标签 / Ctrl+W 关闭当前标签
    if (ctrl && code === KeyCode.KEYCODE_T) {
      this.newTab();
      return true;
    }
    if (ctrl && code === KeyCode.KEYCODE_W) {
      this.closeTab(this.activeTabId);
      return true;
    }
    if (code === KeyCode.KEYCODE_FORWARD_DEL) {
      // Shift+Delete 与 Delete 统一走二次确认，避免误删（安全设计要求）
      this.requestDelete(shift);
      return true;
    }
    return false;
  }

  // ==================================================================
  // 阶段2：文件操作（新建 / 重命名 / 删除 / 复制 / 剪切 / 粘贴）
  // ==================================================================

  private toast(message: string): void {
    promptAction.showToast({ message: message });
  }

  // ---------- 新建文件夹 ----------
  requestNewFolder(): void {
    if (this.inRecycleBin) {
      this.toast('回收站中不能新建文件夹');
      return;
    }
    this.dialogMode = 'newFolder';
    this.dialogTitle = '新建文件夹';
    this.dialogInput = '';
    this.dialogTargetPath = '';
    this.dialogVisible = true;
  }

  // ---------- 重命名（F2，要求恰好选中一项） ----------
  requestRename(): void {
    if (this.selectedPaths.length !== 1) {
      this.toast('请先选中一个要重命名的项目');
      return;
    }
    this.dialogMode = 'rename';
    this.dialogTitle = '重命名';
    this.dialogInput = FileOps.nameOf(this.selectedPaths[0]);
    this.dialogTargetPath = this.selectedPaths[0];
    this.dialogVisible = true;
  }

  // 对话框「确定」：按模式分派
  confirmDialog(): void {
    const name: string = this.dialogInput.trim();
    if (name === '') {
      this.toast('名称不能为空');
      return;
    }
    if (name === '.' || name === '..' || name.includes('/')) {
      this.toast('名称不能包含 / 或为 . / ..');
      return;
    }
    if (this.dialogMode === 'newFolder') {
      const target: string = FileUtils.join(this.currentPath, name);
      const r: OpResult = FileOps.mkdir(target);
      this.toast(r.ok ? `已新建文件夹「${name}」` : `新建失败：${r.message}`);
      if (r.ok) {
        this.refresh();
      }
    } else {
      const parent: string = FileUtils.parentOf(this.dialogTargetPath);
      const target: string = FileUtils.join(parent, name);
      const r: OpResult = FileOps.rename(this.dialogTargetPath, target);
      this.toast(r.ok ? `已重命名为「${name}」` : `重命名失败：${r.message}`);
      if (r.ok) {
        this.refresh();
      }
    }
    this.dialogVisible = false;
  }

  // ---------- 删除（二次确认；普通删除进回收站，Shift+Delete 永久删除） ----------
  requestDelete(permanent: boolean): void {
    const count: number = this.selectedPaths.length;
    if (count === 0) {
      this.toast('请先选中要删除的项目');
      return;
    }
    // 回收站视图里的删除一律是彻底删除
    const isBin: boolean = this.inRecycleBin;
    promptAction.showDialog({
      title: permanent || isBin ? '永久删除' : '确认删除',
      message: isBin ? `确定彻底删除选中的 ${count} 项吗？不可恢复。`
        : (permanent ? `确定永久删除选中的 ${count} 项吗？此操作不可恢复。`
          : `确定删除选中的 ${count} 项吗？将移入回收站，可还原。`),
      buttons: [
        { text: '取消', color: '#666666' },
        { text: permanent || isBin ? '永久删除' : '删除', color: '#D9381E' }
      ]
    }).then((data: promptAction.ShowDialogSuccessResponse) => {
      if (data.index === 1) {
        this.doDelete(permanent);
      }
    }).catch((err: Error) => {
      // 弹窗被打断，忽略
    });
  }

  doDelete(permanent: boolean): void {
    let okCount: number = 0;
    let fail: string = '';
    const targets: string[] = this.selectedPaths.slice();

    // 回收站视图：选中项即回收站条目，只有彻底删除一种操作
    if (this.inRecycleBin) {
      for (const path of targets) {
        const r: RecycleResult = RecycleBin.purge(path);
        if (r.ok) { okCount++; } else if (fail === '') { fail = r.message; }
      }
      this.refreshRecycleCount();
      this.enterRecycleBin();  // 重新加载回收站列表
      this.toast(fail === '' ? `已彻底删除 ${okCount} 项` : `已删除 ${okCount} 项，${fail}`);
      return;
    }

    for (const path of targets) {
      // 普通删除：优先移入回收站；提权视图不支持则直接永久删除
      if (!permanent && !FafEngine.isFafPath(path) && RecycleBin.isReady()) {
        const r: RecycleResult = RecycleBin.moveToBin(path);
        if (r.ok) { okCount++; } else if (fail === '') { fail = `${FileOps.nameOf(path)}：${r.message}`; }
      } else {
        const r: OpResult = FileOps.removeRecursive(path);
        if (r.ok) { okCount++; } else if (fail === '') { fail = `${FileOps.nameOf(path)}：${r.message}`; }
      }
    }
    this.clearSelection();
    this.refreshRecycleCount();
    this.refresh();
    if (fail !== '') {
      this.toast(`已处理 ${okCount} 项，${fail}`);
    } else {
      this.toast(permanent ? `已永久删除 ${okCount} 项` : `已将 ${okCount} 项移入回收站`);
    }
  }

  // 还原选中项（回收站视图用）
  restoreSelected(): void {
    if (!this.inRecycleBin || this.selectedPaths.length === 0) {
      this.toast('请在回收站中选中要还原的项目');
      return;
    }
    let okCount: number = 0;
    let fail: string = '';
    for (const path of this.selectedPaths.slice()) {
      const r: RecycleResult = RecycleBin.restore(path);
      if (r.ok) { okCount++; } else if (fail === '') { fail = r.message; }
    }
    this.refreshRecycleCount();
    this.enterRecycleBin();
    this.toast(fail === '' ? `已还原 ${okCount} 项` : `已还原 ${okCount} 项，${fail}`);
  }

  emptyRecycleBin(): void {
    const r: RecycleResult = RecycleBin.empty();
    this.refreshRecycleCount();
    this.enterRecycleBin();
    this.toast(r.ok ? '回收站已清空' : `清空失败：${r.message}`);
  }

  // ---------- 复制 / 剪切 ----------
  copySelection(cut: boolean): void {
    if (this.inRecycleBin) {
      this.toast('回收站中请使用「还原」，不支持复制/剪切');
      return;
    }
    if (this.selectedPaths.length === 0) {
      this.toast('请先选中要复制的项目');
      return;
    }
    this.clipboardPaths = this.selectedPaths.slice();
    this.clipboardCut = cut;
    this.clipboardCount = this.clipboardPaths.length;
    this.toast(`已${cut ? '剪切' : '复制'} ${this.clipboardCount} 项，请到目标目录粘贴`);
  }

  // ---------- 粘贴 ----------
  pasteClipboard(): void {
    if (this.inRecycleBin) {
      this.toast('回收站中不能粘贴');
      return;
    }
    if (this.clipboardCount === 0) {
      this.toast('剪贴板为空');
      return;
    }
    let okCount: number = 0;
    let fail: string = '';
    const sources: string[] = this.clipboardPaths.slice();
    for (const src of sources) {
      const r: OpResult = FileOps.pasteInto(src, this.currentPath, this.clipboardCut);
      if (r.ok) {
        okCount++;
      } else if (fail === '') {
        fail = `${FileOps.nameOf(src)}：${r.message}`;
      }
    }
    // 剪切粘贴成功后清空剪贴板；有失败则保留，便于重试
    if (this.clipboardCut && fail === '') {
      this.clearClipboard();
    }
    this.refresh();
    if (fail !== '') {
      this.toast(`已${this.clipboardCut ? '移动' : '复制'} ${okCount} 项，${fail}`);
    } else {
      this.toast(`已${this.clipboardCut ? '移动' : '复制'} ${okCount} 项`);
    }
  }

  clearClipboard(): void {
    this.clipboardPaths = [];
    this.clipboardCut = false;
    this.clipboardCount = 0;
  }

  pasteLabel(): string {
    if (this.clipboardCount > 0) {
      return `粘贴(${this.clipboardCount})`;
    }
    return '粘贴';
  }

  // ==================================================================
  // 阶段3：右键菜单 / 属性对话框 / 鼠标框选
  // ==================================================================

  // ---------- 右键菜单：先选中目标项，再弹出上下文菜单 ----------
  onContextMenu(entry: FileEntry, index: number): void {
    // 若右键的项目不在当前选区里，则改为单选它（与 Windows 一致）
    if (!this.selectedSet.has(entry.path)) {
      this.selectedPaths = [entry.path];
      this.rebuildSelectedSet();
      this.anchorIndex = index;
    }
    this.contextEntry = entry;
  }

  // bindContextMenu 要求 CustomBuilder，用 @Builder 装配 Menu（MenuItem.onClick 响应）
  @Builder
  ContextMenuBuilder() {
    Menu() {
      MenuItem({ content: '打开' })
        .onClick(() => {
          if (this.contextEntry !== null) {
            this.openEntry(this.contextEntry as FileEntry);
          }
        })
      MenuItem({ content: '用系统应用打开' })
        .onClick(() => this.openFileWithSystemEntry())
      MenuItem({ content: '复制' })
        .onClick(() => this.copySelection(false))
      MenuItem({ content: '剪切' })
        .onClick(() => this.copySelection(true))
      MenuItem({ content: '复制路径' })
        .onClick(() => this.copySelectedPath())
      MenuItem({ content: '重命名' })
        .onClick(() => this.requestRename())
      MenuItem({ content: '删除' })
        .onClick(() => this.requestDelete(false))
      MenuItem({ content: '属性' })
        .onClick(() => this.showProperties())
    }
  }

  // ---------- 属性对话框 ----------
  showProperties(): void {
    if (this.contextEntry === null) {
      return;
    }
    const entry: FileEntry = this.contextEntry as FileEntry;
    const lines: string[] = [];
    lines.push(`名称：${entry.name}`);
    lines.push(`类型：${entry.isDir ? '文件夹' : (entry.ext !== '' ? FileUtils.extLabel(entry.ext) : '文件')}`);
    lines.push(`路径：${entry.path}`);
    lines.push(`大小：${entry.isDir ? '—（文件夹）' : FileUtils.formatSize(entry.size)}`);
    lines.push(`修改时间：${entry.isDir ? '—' : FileUtils.formatTime(entry.mtime)}`);
    // 沙箱普通文件补充 stat 信息（FAF URI 不可直接 stat，忽略即可）
    if (!FafEngine.isFafPath(entry.path)) {
      try {
        const st: fs.Stat = fs.statSync(entry.path);
        lines.push(`权限位：${String(st.mode)}`);
      } catch (e) {
        // 提权路径 / 授权目录 stat 失败不影响属性展示
      }
    }
    this.propsLines = lines;
    this.propsVisible = true;
  }

  // ---------- 鼠标框选：按下记录锚点，移动更新矩形，松开求交批量选中 ----------
  onContentMouse(event: MouseEvent): void {
    // 右键（以及中键等）一律不参与框选；同时清掉可能残留的框选矩形，
    // 避免右键菜单弹出时旁边多出一个方框。
    if (event.button === MouseButton.Right) {
      this.marqueeVisible = false;
      return;
    }
    if (this.entries.length === 0) {
      return;
    }
    // 只响应左键按下/移动/松开
    if (event.button !== MouseButton.Left) {
      return;
    }
    if (event.action === MouseAction.Press) {
      this.marqueeAnchorX = event.x;
      this.marqueeAnchorY = event.y;
      this.marqueeAnchorWinX = event.windowX;
      this.marqueeAnchorWinY = event.windowY;
      this.marqueeWinX = event.windowX;
      this.marqueeWinY = event.windowY;
      this.marqueeWinW = 0;
      this.marqueeWinH = 0;
      this.marqueeX = event.x;
      this.marqueeY = event.y;
      this.marqueeW = 0;
      this.marqueeH = 0;
      this.marqueeVisible = true;
    } else if (event.action === MouseAction.Move) {
      if (!this.marqueeVisible) {
        return;
      }
      this.marqueeX = Math.min(this.marqueeAnchorX, event.x);
      this.marqueeY = Math.min(this.marqueeAnchorY, event.y);
      this.marqueeW = Math.abs(event.x - this.marqueeAnchorX);
      this.marqueeH = Math.abs(event.y - this.marqueeAnchorY);
      this.marqueeWinX = Math.min(this.marqueeAnchorWinX, event.windowX);
      this.marqueeWinY = Math.min(this.marqueeAnchorWinY, event.windowY);
      this.marqueeWinW = Math.abs(event.windowX - this.marqueeAnchorWinX);
      this.marqueeWinH = Math.abs(event.windowY - this.marqueeAnchorWinY);
    } else if (event.action === MouseAction.Release) {
      if (!this.marqueeVisible) {
        return;
      }
      this.marqueeVisible = false;
      // 太小的拖拽视为单击，不做框选（避免清空用户刚点的选中项）
      if (this.marqueeW < 6 && this.marqueeH < 6) {
        return;
      }
      this.applyMarqueeSelection();
    }
  }

  // 把每个条目的组件矩形（localOffset/size，相对内容区父容器）与框选矩形求交
  applyMarqueeSelection(): void {
    // 全部使用窗口坐标系：onMouse 的 windowX/Y 与 getRectangleById 的 windowOffset 同系
    const x0: number = this.marqueeWinX;
    const y0: number = this.marqueeWinY;
    const x1: number = x0 + this.marqueeWinW;
    const y1: number = y0 + this.marqueeWinH;
    const selected: string[] = [];
    for (let i: number = 0; i < this.entries.length; i++) {
      const id: string = 'filecell_' + i.toString();
      try {
        const info: componentUtils.ComponentInfo = this.getUIContext().getComponentUtils().getRectangleById(id);
        const rx: number = info.windowOffset.x;
        const ry: number = info.windowOffset.y;
        const rw: number = Number(info.size.width);
        const rh: number = Number(info.size.height);
        const noOverlap: boolean = rx > x1 || (rx + rw) < x0 || ry > y1 || (ry + rh) < y0;
        if (!noOverlap && rw > 0 && rh > 0) {
          selected.push(this.entries[i].path);
        }
      } catch (e) {
        // 条目尚未挂载（滚动出可视区）时取不到矩形，忽略即可
      }
    }
    if (selected.length > 0) {
      this.selectedPaths = selected;
      this.rebuildSelectedSet();
      this.toast(`框选 ${selected.length} 项`);
    }
  }

  // 状态栏摘要
  summaryText(): string {
    let dirs: number = 0;
    for (const e of this.entries) {
      if (e.isDir) {
        dirs++;
      }
    }
    const files: number = this.entries.length - dirs;
    let s: string = `共 ${this.entries.length} 项（${dirs} 个文件夹，${files} 个文件）`;
    if (this.selectedPaths.length > 0) {
      s += ` · 已选择 ${this.selectedPaths.length} 项`;
    }
    return s;
  }

  // ==================================================================
  // UI
  // ==================================================================

  build() {
    Stack() {
      Column() {
        // 阶段5：标签栏
        this.TabBarBuilder()
        this.ToolbarBuilder()
        Row() {
          this.SidebarBuilder()
          Divider().vertical(true).height('100%')
          Column() {
            this.ContentBuilder()
          }
          .layoutWeight(1)
          .height('100%')
        }
        .layoutWeight(1)

        this.StatusBarBuilder()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.themeBg())
      .focusable(true)
      .onKeyEvent((event: KeyEvent) => this.onKey(event))

      // 阶段2：新建 / 重命名 输入对话框（模态覆盖层）
      if (this.dialogVisible) {
        Column() {
          this.InputDialogBuilder()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }

      // 阶段3：属性对话框（模态覆盖层）
      if (this.propsVisible) {
        Column() {
          this.PropertiesDialogBuilder()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }

      // 阶段5：预览对话框（模态覆盖层）
      if (this.previewVisible) {
        Column() {
          this.PreviewDialogBuilder()
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#99000000')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
  }

  // ---------- 新建 / 重命名 输入对话框 ----------
  @Builder
  InputDialogBuilder() {
    Column({ space: 12 }) {
      Text(this.dialogTitle)
        .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.themeText())
      TextInput({ text: this.dialogInput, placeholder: '请输入名称' })
        .width('100%').height(36).fontSize(14)
        .onChange((v: string) => {
          this.dialogInput = v;
        })
        .onKeyEvent((event: KeyEvent) => {
          if (event.type === KeyType.Down && event.keyCode === KeyCode.KEYCODE_ENTER) {
            this.confirmDialog();
            return true;
          }
          return false;
        })
      Row({ space: 12 }) {
        Button('取消', { type: ButtonType.Normal })
          .layoutWeight(1).height(34).fontSize(13)
          .backgroundColor('#EFEFEF').fontColor('#333')
          .onClick(() => {
            this.dialogVisible = false;
          })
        Button('确定', { type: ButtonType.Normal })
          .layoutWeight(1).height(34).fontSize(13)
          .backgroundColor('#2F54EB').fontColor('#FFFFFF')
          .onClick(() => this.confirmDialog())
      }
      .width('100%')
    }
    .width(320)
    .padding(20)
    .backgroundColor(this.themeDialogBg())
    .borderRadius(10)
  }

  // ---------- 阶段3：属性对话框 ----------
  @Builder
  PropertiesDialogBuilder() {
    Column({ space: 10 }) {
      Text('文件属性')
        .fontSize(16).fontWeight(FontWeight.Bold).fontColor(this.themeText())
      Column({ space: 6 }) {
        ForEach(this.propsLines, (line: string) => {
          Text(line)
            .fontSize(13)
            .fontColor(this.themeText())
            .maxLines(3)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }, (line: string) => line)
      }
      .width('100%')
      .padding(10)
      .backgroundColor(this.themeSurface2())
      .borderRadius(6)

      Button('关闭', { type: ButtonType.Normal })
        .width('100%').height(34).fontSize(13)
        .backgroundColor('#2F54EB').fontColor('#FFFFFF')
        .onClick(() => {
          this.propsVisible = false;
        })
    }
    .width(420)
    .padding(20)
    .backgroundColor(this.themeDialogBg())
    .borderRadius(10)
  }

  // ---------- 阶段5：预览对话框 ----------
  @Builder
  PreviewDialogBuilder() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text(this.previewTitle)
          .fontSize(15).fontWeight(FontWeight.Bold).fontColor(this.themeText())
          .layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        Button('复制路径', { type: ButtonType.Normal })
          .height(28).fontSize(11).padding({ left: 8, right: 8 })
          .backgroundColor('#F0F0F0').fontColor('#333')
          .onClick(() => this.copyPreviewPath())
        Button('系统打开', { type: ButtonType.Normal })
          .height(28).fontSize(11).padding({ left: 8, right: 8 })
          .backgroundColor('#F0F0F0').fontColor('#333')
          .onClick(() => {
            this.previewVisible = false;
            if (this.contextEntry === null) {
              // 从双击进来的预览，构造临时条目交给系统应用
              const st: fs.Stat | null = this.statOrNull(this.previewEntryPath);
              const temp: FileEntry = {
                name: this.previewTitle,
                path: this.previewEntryPath,
                isDir: false,
                size: st !== null ? Number(st.size) : 0,
                mtime: st !== null ? Number(st.mtime) * 1000 : 0,
                ext: FileUtils.extOf(this.previewTitle)
              };
              this.openFileWithSystem(temp);
            } else {
              this.openFileWithSystem(this.contextEntry as FileEntry);
            }
          })
        Button('关闭', { type: ButtonType.Normal })
          .height(28).fontSize(11).padding({ left: 8, right: 8 })
          .backgroundColor('#2F54EB').fontColor('#FFFFFF')
          .onClick(() => { this.previewVisible = false; })
      }
      .width('100%')

      if (this.previewNote !== '') {
        Text(this.previewNote).fontSize(11).fontColor('#B35C00')
      }

      if (this.previewKind === 'image') {
        Image(this.previewImageUri)
          .objectFit(ImageFit.Contain)
          .width('100%')
          .layoutWeight(1)
          .backgroundColor('#E8E8E8')
          .borderRadius(6)
      } else {
        Scroll() {
          Text(this.previewText)
            .fontSize(13).fontColor(this.themeText())
            .textAlign(TextAlign.Start)
            .width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .padding(12)
        .backgroundColor(this.themeSurface2())
        .borderRadius(6)
      }
    }
    .width('80%')
    .height('80%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(10)
  }

  statOrNull(path: string): fs.Stat | null {
    if (FafEngine.isFafPath(path)) {
      return null;
    }
    try {
      return fs.statSync(path);
    } catch (e) {
      return null;
    }
  }

  // ---------- 阶段5：标签栏 ----------
  @Builder
  TabBarBuilder() {
    Row({ space: 4 }) {
      Scroll() {
        Row({ space: 4 }) {
          ForEach(this.tabs, (tab: TabState) => {
            Row({ space: 6 }) {
              Text('📁').fontSize(12)
              Text(tab.title)
                .fontSize(12)
                .fontColor(tab.id === this.activeTabId ? '#2F54EB' : '#555555')
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: 120 })
              if (this.tabs.length > 1) {
                Text('×').fontSize(14).fontColor('#999999')
                  .onClick(() => this.closeTab(tab.id))
              }
            }
            .height(30)
            .padding({ left: 8, right: 8 })
            .borderRadius(5)
            .backgroundColor(tab.id === this.activeTabId
              ? (this.isDark ? '#3A3A3C' : '#FFFFFF')
              : (this.isDark ? '#2C2C2E' : '#E8E8E8'))
            .onClick(() => this.switchTab(tab.id))
          }, (tab: TabState) => tab.id.toString())
        }
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)

      Button('＋', { type: ButtonType.Normal })
        .width(28).height(28).fontSize(16).padding(0)
        .borderRadius(5).backgroundColor('#F0F0F0').fontColor('#333')
        .onClick(() => this.newTab())
    }
    .width('100%')
    .height(38)
    .padding({ left: 6, right: 6, top: 4 })
    .backgroundColor(this.themeSurface2())
  }

  // ---------- 工具栏：导航按钮 + 地址栏 + 视图/排序 ----------
  @Builder
  ToolbarBuilder() {
    Row({ space: 6 }) {
      Button('←', { type: ButtonType.Normal })
        .borderRadius(6).width(34).height(32).fontSize(15).padding(0)
        .backgroundColor('#EFEFEF').fontColor('#333')
        .enabled(this.historyIndex > 0)
        .opacity(this.historyIndex > 0 ? 1 : 0.35)
        .onClick(() => this.goBack())

      Button('→', { type: ButtonType.Normal })
        .borderRadius(6).width(34).height(32).fontSize(15).padding(0)
        .backgroundColor('#EFEFEF').fontColor('#333')
        .enabled(this.historyIndex < this.historyStack.length - 1)
        .opacity(this.historyIndex < this.historyStack.length - 1 ? 1 : 0.35)
        .onClick(() => this.goForward())

      Button('↑', { type: ButtonType.Normal })
        .borderRadius(6).width(34).height(32).fontSize(15).padding(0)
        .backgroundColor('#EFEFEF').fontColor('#333')
        .enabled(this.currentPath !== '/')
        .opacity(this.currentPath !== '/' ? 1 : 0.35)
        .onClick(() => this.goUp())

      Button('⟳', { type: ButtonType.Normal })
        .borderRadius(6).width(34).height(32).fontSize(15).padding(0)
        .backgroundColor('#EFEFEF').fontColor('#333')
        .onClick(() => this.refresh())

      Divider().vertical(true).height(24).margin({ left: 2, right: 2 })

      // 沙箱外目录：通过系统 picker 授权后访问（替代直接输入 /storage、/mnt 路径）
      Button('📂 打开目录', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 10, right: 10 })
        .backgroundColor('#FFF4E0').fontColor('#B35C00')
        .onClick(() => this.pickAuthorizedDir())

      Divider().vertical(true).height(24).margin({ left: 2, right: 2 })

      // 双视图模式切换（提权通道 FAF）
      Button('普通', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(12).padding({ left: 8, right: 8 })
        .backgroundColor(this.browseMode === 'normal' ? '#D6E4FF' : '#F0F0F0')
        .fontColor(this.browseMode === 'normal' ? '#2F54EB' : '#888')
        .onClick(() => this.switchMode('normal'))

      Button('用户文件夹', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(12).padding({ left: 8, right: 8 })
        .backgroundColor(this.browseMode === 'friendly' ? '#D6E4FF' : '#F0F0F0')
        .fontColor(this.fafReady ? (this.browseMode === 'friendly' ? '#2F54EB' : '#333') : '#BBB')
        .onClick(() => this.switchMode('friendly'))

      Button('Linux视图', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(12).padding({ left: 8, right: 8 })
        .backgroundColor(this.browseMode === 'linux' ? '#D6E4FF' : '#F0F0F0')
        .fontColor(this.fafReady ? (this.browseMode === 'linux' ? '#2F54EB' : '#333') : '#BBB')
        .onClick(() => this.switchMode('linux'))

      Divider().vertical(true).height(24).margin({ left: 2, right: 2 })

      // 阶段4：搜索开关
      Button('🔍 搜索', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 9, right: 9 })
        .backgroundColor(this.searchVisible ? '#D6E4FF' : '#F0F0F0')
        .fontColor(this.searchVisible ? '#2F54EB' : '#333')
        .onClick(() => this.toggleSearchBar())

      Button('⭐', { type: ButtonType.Normal })
        .borderRadius(6).height(32).width(32).fontSize(15).padding(0)
        .backgroundColor(this.isFavorite(this.currentPath) ? '#FFF4C0' : '#F0F0F0')
        .onClick(() => {
          if (this.currentPath === '') {
            this.toast('请先进入一个目录');
            return;
          }
          this.toggleFavorite(this.currentPath, this.dirLabel(this.currentPath));
        })

      // 阶段6：回收站 / 退出回收站
      if (this.inRecycleBin) {
        Button('↩ 返回', { type: ButtonType.Normal })
          .borderRadius(6).height(32).fontSize(12).padding({ left: 8, right: 8 })
          .backgroundColor('#D6E4FF').fontColor('#2F54EB')
          .onClick(() => this.exitRecycleBin())
        Button('还原', { type: ButtonType.Normal })
          .borderRadius(6).height(32).fontSize(12).padding({ left: 8, right: 8 })
          .backgroundColor('#E8F3E8').fontColor('#237804')
          .onClick(() => this.restoreSelected())
        Button('清空', { type: ButtonType.Normal })
          .borderRadius(6).height(32).fontSize(12).padding({ left: 8, right: 8 })
          .backgroundColor('#FDECEA').fontColor('#D9381E')
          .onClick(() => this.emptyRecycleBin())
      } else {
        Button(`🗑 回收站(${this.recycleCount})`, { type: ButtonType.Normal })
          .borderRadius(6).height(32).fontSize(12).padding({ left: 8, right: 8 })
          .backgroundColor('#F0F0F0').fontColor('#555')
          .onClick(() => this.enterRecycleBin())
      }

      // 阶段6：深色主题切换
      Button(this.isDark ? '☀' : '🌙', { type: ButtonType.Normal })
        .borderRadius(6).height(32).width(32).fontSize(14).padding(0)
        .backgroundColor('#F0F0F0').fontColor('#333')
        .onClick(() => {
          this.isDark = !this.isDark;
          this.toast(this.isDark ? '已切换深色主题' : '已切换浅色主题');
        })

      Divider().vertical(true).height(24).margin({ left: 2, right: 2 })

      // 阶段2 文件操作按钮
      Button('＋新建', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 9, right: 9 })
        .backgroundColor('#E8F3E8').fontColor('#237804')
        .onClick(() => this.requestNewFolder())

      Button('重命名', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 9, right: 9 })
        .backgroundColor('#F0F0F0').fontColor('#333')
        .enabled(this.selectedPaths.length === 1)
        .opacity(this.selectedPaths.length === 1 ? 1 : 0.4)
        .onClick(() => this.requestRename())

      Button('复制', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 9, right: 9 })
        .backgroundColor('#F0F0F0').fontColor('#333')
        .enabled(this.selectedPaths.length > 0)
        .opacity(this.selectedPaths.length > 0 ? 1 : 0.4)
        .onClick(() => this.copySelection(false))

      Button('剪切', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 9, right: 9 })
        .backgroundColor('#F0F0F0').fontColor('#333')
        .enabled(this.selectedPaths.length > 0)
        .opacity(this.selectedPaths.length > 0 ? 1 : 0.4)
        .onClick(() => this.copySelection(true))

      Button(this.pasteLabel(), { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 9, right: 9 })
        .backgroundColor('#E6F0FF').fontColor('#2F54EB')
        .enabled(this.clipboardCount > 0)
        .opacity(this.clipboardCount > 0 ? 1 : 0.4)
        .onClick(() => this.pasteClipboard())

      Button('删除', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 9, right: 9 })
        .backgroundColor('#FDECEA').fontColor('#D9381E')
        .enabled(this.selectedPaths.length > 0)
        .opacity(this.selectedPaths.length > 0 ? 1 : 0.4)
        .onClick(() => this.requestDelete(false))

      Divider().vertical(true).height(24).margin({ left: 2, right: 2 })

      // 地址栏：显示当前路径，可手动输入任意路径回车跳转
      TextInput({ text: this.addressInput, placeholder: '输入目录路径后按回车' })
        .layoutWeight(1)
        .height(34)
        .fontSize(13)
        .backgroundColor(this.isDark ? '#3A3A3C' : '#FFFFFF')
        .fontColor(this.themeText())
        .borderRadius(6)
        .onChange((v: string) => {
          this.addressInput = v;
        })
        .onSubmit((enterKey: EnterKeyType) => {
          this.navigateFromAddress();
        })
        .onBlur(() => {
          // 修饰键状态由系统实时维护，无需手动重置
        })

      // 视图切换：列表 / 图标
      Button('列表', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 10, right: 10 })
        .backgroundColor(this.isListView ? '#D6E4FF' : '#F0F0F0')
        .fontColor(this.isListView ? '#2F54EB' : '#333')
        .onClick(() => {
          if (!this.isListView) {
            this.toggleView();
          }
        })

      Button('图标', { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 10, right: 10 })
        .backgroundColor(!this.isListView ? '#D6E4FF' : '#F0F0F0')
        .fontColor(!this.isListView ? '#2F54EB' : '#333')
        .onClick(() => {
          if (this.isListView) {
            this.toggleView();
          }
        })

      // 排序菜单
      Button(this.sortLabel(), { type: ButtonType.Normal })
        .borderRadius(6).height(32).fontSize(13).padding({ left: 10, right: 10 })
        .backgroundColor('#F0F0F0').fontColor('#333')
        .bindMenu(this.buildSortMenu())
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
    .backgroundColor(this.themeSurface())
  }

  // ---------- 侧边栏 ----------
  @Builder
  SidebarBuilder() {
    Column({ space: 2 }) {
      Text(this.browseMode === 'linux' ? '存储卷' : (this.browseMode === 'friendly' ? '用户文件夹' : '快捷位置'))
        .fontSize(11)
        .fontColor(this.themeTextSub())
        .padding({ left: 12, top: 8, bottom: 6 })

      // 传统视图：各卷 ROOT（点击回到卷列表）
      if (this.browseMode === 'linux') {
        Row({ space: 8 }) {
          Row().width(3).height(20).borderRadius(2)
            .backgroundColor(this.currentPath === 'faf://volumes' ? '#4A90E2' : Color.Transparent)
          Text('🖥️').fontSize(16)
          Text('此电脑（各卷）').fontSize(13).fontColor(this.themeText())
        }
        .width('100%').height(38).padding({ left: 8, right: 8 })
        .onClick(() => this.showVolumeRoots())

        ForEach(this.fafVolumes, (v: FafVolume) => {
          Row({ space: 8 }) {
            Row().width(3).height(20).borderRadius(2)
              .backgroundColor(this.currentPath === v.uri ? '#4A90E2' : Color.Transparent)
            Text(v.isLocalDisk ? '💽' : '🔌').fontSize(16)
            Text(v.name).fontSize(13).fontColor(this.themeText())
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%').height(38).padding({ left: 8, right: 8 })
          .onClick(() => this.enterFafDirectory(v.uri, true))
        }, (v: FafVolume) => v.uri)
      } else if (this.browseMode === 'friendly') {
        // 用户文件夹模式：文档/下载/图片/音频/视频/相机
        ForEach(FafEngine.userFolderUris(), (v: FafVolume) => {
          Row({ space: 8 }) {
            Row().width(3).height(20).borderRadius(2)
              .backgroundColor(this.currentPath === v.uri ? '#4A90E2' : Color.Transparent)
            Text('📁').fontSize(16)
            Text(v.name).fontSize(13).fontColor(this.themeText())
          }
          .width('100%').height(38).padding({ left: 8, right: 8 })
          .onClick(() => this.enterFafDirectory(v.uri, true))
        }, (v: FafVolume) => v.uri)
      } else {
        // 普通沙箱模式
        ForEach(this.quickLinks, (link: QuickLink) => {
          Row({ space: 8 }) {
            Row().width(3).height(20).borderRadius(2)
              .backgroundColor(this.currentPath === link.path ? '#4A90E2' : Color.Transparent)
            Text(link.icon).fontSize(16)
            Text(link.name)
              .fontSize(13)
              .fontColor(this.themeText())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .height(38)
          .padding({ left: 8, right: 8 })
          .onClick(() => this.enterDirectory(link.path, true))
        }, (link: QuickLink) => link.path)
      }

      // 阶段5：收藏夹（普通沙箱模式下显示）
      if (this.browseMode === 'normal' && this.favorites.length > 0) {
        Text('⭐ 收藏夹')
          .fontSize(11).fontColor(this.themeTextSub())
          .padding({ left: 12, top: 12, bottom: 6 })
        ForEach(this.favorites, (fav: Favorite) => {
          Row({ space: 6 }) {
            Row().width(3).height(20).borderRadius(2)
              .backgroundColor(this.currentPath === fav.path ? '#4A90E2' : Color.Transparent)
            Text('⭐').fontSize(13)
            Text(fav.name).fontSize(12).fontColor(this.themeText())
              .layoutWeight(1)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('×').fontSize(14).fontColor('#BBBBBB')
              .onClick(() => {
                FavoritesStore.remove(fav.path);
                this.refreshFavorites();
                this.toast(`已取消收藏「${fav.name}」`);
              })
          }
          .width('100%').height(34).padding({ left: 8, right: 8 })
          .onClick(() => this.enterDirectory(fav.path, true))
        }, (fav: Favorite) => fav.path)
      }
    }
    .width(170)
    .height('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(4)
    .backgroundColor(this.themeSurface())
  }

  // ---------- 阶段4：搜索栏 ----------
  @Builder
  SearchBarBuilder() {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        TextInput({ text: this.searchKeyword, placeholder: '输入文件名搜索（即时过滤当前目录）' })
          .layoutWeight(1)
          .height(34)
          .fontSize(13)
          .backgroundColor(this.isDark ? '#3A3A3C' : '#FFFFFF')
          .fontColor(this.themeText())
          .borderRadius(6)
          .onChange((v: string) => this.onSearchChanged(v))
          .onSubmit((enterKey: EnterKeyType) => {
            this.runRecursiveSearch();
          })

        Button('当前目录', { type: ButtonType.Normal })
          .height(32).fontSize(12).padding({ left: 8, right: 8 })
          .backgroundColor(this.recursiveMode ? '#F0F0F0' : '#D6E4FF')
          .fontColor(this.recursiveMode ? '#666' : '#2F54EB')
          .onClick(() => {
            this.recursiveMode = false;
            this.applyFilterToView();
            this.searchResultNote = '';
          })

        Button('递归搜索', { type: ButtonType.Normal })
          .height(32).fontSize(12).padding({ left: 8, right: 8 })
          .backgroundColor(this.recursiveMode ? '#D6E4FF' : '#F0F0F0')
          .fontColor(this.recursiveMode ? '#2F54EB' : '#666')
          .onClick(() => this.runRecursiveSearch())

        Button('清空', { type: ButtonType.Normal })
          .height(32).fontSize(12).padding({ left: 8, right: 8 })
          .backgroundColor('#F0F0F0').fontColor('#333')
          .onClick(() => this.clearSearch())
      }
      .width('100%')

      Row({ space: 6 }) {
        Text('类型：').fontSize(12).fontColor('#666')
        ForEach(this.buildFilterOptions(), (opt: string[], i: number) => {
          Button(SearchHelper.filterLabel(opt[0]), { type: ButtonType.Normal })
            .height(26).fontSize(11).padding({ left: 7, right: 7 })
            .backgroundColor(this.searchFilter === opt[0] ? '#2F54EB' : '#EFEFEF')
            .fontColor(this.searchFilter === opt[0] ? '#FFFFFF' : '#555')
            .onClick(() => this.onFilterChanged(opt[0]))
        }, (opt: string[], i: number) => opt[0])

        Blank()

        Text('隐藏文件').fontSize(12).fontColor('#666')
        Toggle({ type: ToggleType.Switch, isOn: this.showHidden })
          .width(34).height(18)
          .onChange((on: boolean) => this.toggleShowHidden())
      }
      .width('100%')

      if (this.searchResultNote !== '') {
        Text(this.searchResultNote).fontSize(11).fontColor('#B35C00')
      }
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 8, bottom: 8 })
    .backgroundColor(this.isDark ? '#242830' : '#F5F8FF')
    .borderRadius(6)
    .margin({ bottom: 4 })
  }

  buildFilterOptions(): string[][] {
    return [
      [FILTER_ALL], [FILTER_FOLDER], [FILTER_IMAGE], [FILTER_DOC],
      [FILTER_MEDIA], [FILTER_ARCHIVE], [FILTER_CODE]
    ];
  }

  // ---------- 内容区：错误态 / 空目录 / 列表视图 / 图标视图 ----------
  @Builder
  ContentBuilder() {
    Column() {
      // 阶段4：搜索栏（展开时显示在内容区顶部）
      if (this.searchVisible) {
        this.SearchBarBuilder()
      }

      if (this.loadError !== '') {
        Column({ space: 10 }) {
          Text('⚠️').fontSize(36)
          Text(this.loadError).fontSize(14).fontColor('#C0392B').textAlign(TextAlign.Center)
          Text('可尝试：检查路径拼写，或点击左侧快捷位置 / 在地址栏输入其他路径')
            .fontSize(12).fontColor(this.themeTextSub())
        }
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .width('100%')
      } else if (this.entries.length === 0) {
        Column() {
          Text('此文件夹为空').fontSize(14).fontColor('#999999')
        }
        .justifyContent(FlexAlign.Center)
        .layoutWeight(1)
        .width('100%')
      } else if (this.isListView) {
        this.ListHeaderBuilder()

        Stack() {
          List({ space: 2 }) {
            LazyForEach(this.FileData, (entry: FileEntry, index: number) => {
              ListItem() {
                this.FileRow(entry, index)
              }
            }, (entry: FileEntry) => entry.path)
          }
          .id('listArea')
          .focusable(true)
          .defaultFocus(true)
          .onKeyEvent((event: KeyEvent) => this.onKey(event))
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.None)
          .width('100%')
          .height('100%')
          .backgroundColor(this.themeListBg())
          .onClick(() => this.focusFileArea())

          // 框选矩形（覆盖在列表上，不拦截鼠标）
          if (this.marqueeVisible) {
            Row()
              .width(this.marqueeW)
              .height(this.marqueeH)
              .position({ x: this.marqueeX, y: this.marqueeY })
              .backgroundColor('#3366CC44')
              .border({ width: 1, color: '#3366CC' })
              .hitTestBehavior(HitTestMode.None)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .onMouse((event: MouseEvent) => this.onContentMouse(event))
      } else {
        Stack() {
          Grid() {
            LazyForEach(this.FileData, (entry: FileEntry, index: number) => {
              GridItem() {
                this.GridCell(entry, index)
              }
            }, (entry: FileEntry) => entry.path)
          }
          .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr 1fr')
          .columnsGap(8)
          .rowsGap(8)
          .padding(8)
          .id('gridArea')
          .focusable(true)
          .onKeyEvent((event: KeyEvent) => this.onKey(event))
          .scrollBar(BarState.Auto)
          .width('100%')
          .height('100%')

          if (this.marqueeVisible) {
            Row()
              .width(this.marqueeW)
              .height(this.marqueeH)
              .position({ x: this.marqueeX, y: this.marqueeY })
              .backgroundColor('#3366CC44')
              .border({ width: 1, color: '#3366CC' })
              .hitTestBehavior(HitTestMode.None)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .onMouse((event: MouseEvent) => this.onContentMouse(event))
      }
    }
    .width('100%')
    .height('100%')
  }

  // ---------- 列表视图表头（可点击切换排序） ----------
  @Builder
  ListHeaderBuilder() {
    Row() {
      Text('名称 ▾')
        .fontSize(12).fontColor(this.themeTextSub())
        .layoutWeight(1)
        .onClick(() => this.setSort('name'))
      Text('大小')
        .fontSize(12).fontColor(this.themeTextSub())
        .width(90).textAlign(TextAlign.End)
        .onClick(() => this.setSort('size'))
      Text('修改时间')
        .fontSize(12).fontColor(this.themeTextSub())
        .width(150).textAlign(TextAlign.End)
        .onClick(() => this.setSort('time'))
      Text('类型')
        .fontSize(12).fontColor(this.themeTextSub())
        .width(80).textAlign(TextAlign.End)
        .onClick(() => this.setSort('type'))
    }
    .width('100%')
    .height(28)
    .padding({ left: 48, right: 10 })
    .backgroundColor(this.themeSurface2())
  }

  // ---------- 列表视图行 ----------
  @Builder
  FileRow(entry: FileEntry, index: number) {
    Row({ space: 8 }) {
      Text(FileUtils.iconOf(entry))
        .fontSize(20).width(30).textAlign(TextAlign.Center)
      Text(entry.name)
        .fontSize(14).fontColor(this.themeText())
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(entry.isDir ? '' : FileUtils.formatSize(entry.size))
        .fontSize(12).fontColor(this.themeTextSub())
        .width(90).textAlign(TextAlign.End)
      Text(FileUtils.formatTime(entry.mtime))
        .fontSize(12).fontColor(this.themeTextSub())
        .width(150).textAlign(TextAlign.End)
      Text(entry.isDir ? '文件夹' : FileUtils.extLabel(entry.ext))
        .fontSize(12).fontColor(this.themeTextSub())
        .width(80).textAlign(TextAlign.End)
    }
    .width('100%')
    .height(38)
    .padding({ left: 10, right: 10 })
    .borderRadius(4)
    .backgroundColor(this.isSelected(entry) ? this.themeSelected() : Color.Transparent)
    .id('filecell_' + index.toString())
    .onClick((event: ClickEvent) => this.onItemClick(entry, index, event))
    .onMouse((event: MouseEvent) => {
      if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
        this.onContextMenu(entry, index);
      }
    })
    .bindContextMenu(this.ContextMenuBuilder(), ResponseType.RightClick)
  }

  // ---------- 图标视图单元格 ----------
  @Builder
  GridCell(entry: FileEntry, index: number) {
    Column({ space: 4 }) {
      Text(FileUtils.iconOf(entry)).fontSize(36)
      Text(entry.name)
        .fontSize(12).fontColor(this.themeText())
        .maxLines(2)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding(8)
    .borderRadius(6)
    .backgroundColor(this.isSelected(entry) ? this.themeSelected() : Color.Transparent)
    .id('filecell_' + index.toString())
    .onClick((event: ClickEvent) => this.onItemClick(entry, index, event))
    .onMouse((event: MouseEvent) => {
      if (event.button === MouseButton.Right && event.action === MouseAction.Press) {
        this.onContextMenu(entry, index);
      }
    })
    .bindContextMenu(this.ContextMenuBuilder(), ResponseType.RightClick)
  }

  // ---------- 状态栏 ----------
  @Builder
  StatusBarBuilder() {
    Row({ space: 12 }) {
      Text(this.summaryText()).fontSize(12).fontColor(this.themeText())
      Blank()
      Text(this.currentPath)
        .fontSize(11).fontColor(this.themeTextSub())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: '45%' })
    }
    .width('100%')
    .height(26)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.themeSurface2())
    .alignItems(VerticalAlign.Center)
  }
}
