// FAF（File Access Framework）数据引擎 —— 提权模式核心
// ---------------------------------------------------------------------------
// 这是开鸿/OpenHarmony 原生文件管理器访问「各个卷 / 真实目录」的官方通道。
// 普通 fs API 受应用沙箱限制（fs.listFileSync('/') 必被拒），但 FAF 基于
// fileAccess extension，由系统文件管理服务转发，系统应用（system_core + ACL）可用。
//
// 类型来源：本机 SDK 的 @ohos.file.fileAccess.d.ts 已被官方掏空（@deprecated
//   since 23），本工程已把它补回最小可用声明（见 PRIVILEGED_GUIDE.md），
//   因此这里直接用官方命名空间类型 fileAccess.*，无需任何断言。
//
// 权限：FILE_ACCESS_MANAGER + GET_BUNDLE_INFO_PRIVILEGED
//   （module.json5 已声明，SDK 签名模板 allowed-acls 已 ACL 授权）
// ---------------------------------------------------------------------------
import { fileAccess } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { FileEntry } from '../model/FileEntry';
import { FileUtils, DirResult } from './FileUtils';

// FileInfo.mode 位标志（fileExtensionInfo.DocumentFlag 官方值）
const FLAG_FILE: number = 0b1;
const FLAG_DIR: number = 0b10;
// RootInfo.deviceType（fileExtensionInfo.DeviceType）
export const DEVICE_LOCAL_DISK: number = 1;

// 路径前缀：FAF uri 以 file:// 开头，fs 沙箱路径以 / 开头
export const FAF_URI_HEAD: string = 'file://';

// 可列目录的节点包装类（RootInfo 与 FileInfo 都具备 listFile；ArkTS 禁止结构化类型，
// 故不能用 interface 直接承接这两种 SDK 接口，改为显式包装并转发）
class FafNode {
  private readonly node: fileAccess.RootInfo | fileAccess.FileInfo;

  constructor(node: fileAccess.RootInfo | fileAccess.FileInfo) {
    this.node = node;
  }

  listFile(filter?: fileAccess.Filter): fileAccess.FileIterator {
    return this.node.listFile(filter);
  }
}

// 卷信息（侧边栏 / 传统视图）
export interface FafVolume {
  name: string;
  uri: string;
  deviceType: number;
  deviceFlags: number;
  isLocalDisk: boolean;
}

function errText(e: Object): string {
  const be: BusinessError = e as BusinessError;
  return be !== undefined && be.message !== undefined ? be.message : '未知错误';
}

export class FafEngine {
  private static helper: fileAccess.FileAccessHelper | null = null;
  // uri -> 可 listFile 的节点（root 与遍历过的目录都缓存，供后退/历史导航复用）
  private static nodes: Map<string, FafNode> = new Map<string, FafNode>();

  // 初始化：创建 helper 并列出所有卷，同时缓存 root 节点
  static async init(context: Object): Promise<FafVolume[]> {
    const out: FafVolume[] = [];
    try {
      FafEngine.helper = fileAccess.createFileAccessHelper(context);
      if (FafEngine.helper === null) {
        return out;
      }
      const it: fileAccess.RootIterator = await FafEngine.helper.getRoots();
      let done: boolean = false;
      let guard: number = 0;
      while (!done && guard < 256) {
        guard++;
        const r = it.next();
        done = r.done;
        if (!done && r.value !== undefined) {
          const root: fileAccess.RootInfo = r.value;
          FafEngine.nodes.set(root.uri, new FafNode(root));
          out.push({
            name: root.displayName !== '' ? root.displayName : FafEngine.tailOf(root.uri),
            uri: root.uri,
            deviceType: root.deviceType,
            deviceFlags: root.deviceFlags,
            isLocalDisk: root.deviceType === DEVICE_LOCAL_DISK
          });
        }
      }
    } catch (e) {
      FafEngine.helper = null;
    }
    return out;
  }

  static isReady(): boolean {
    return FafEngine.helper !== null;
  }

  static isFafPath(path: string): boolean {
    return path.startsWith(FAF_URI_HEAD);
  }

  static hasNode(uri: string): boolean {
    return FafEngine.nodes.has(uri);
  }

  // 确保某 uri 的节点可用：优先缓存，否则用 getFileInfoFromUri 获取
  static async ensureNode(uri: string): Promise<boolean> {
    if (FafEngine.nodes.has(uri)) {
      return true;
    }
    const h: fileAccess.FileAccessHelper | null = FafEngine.helper;
    if (h === null) {
      return false;
    }
    try {
      const info: fileAccess.FileInfo = await h.getFileInfoFromUri(uri);
      if (info !== undefined) {
        FafEngine.nodes.set(uri, new FafNode(info));
        return true;
      }
    } catch (e) {
      // uri 不存在或无权限
    }
    return false;
  }

  // 列出某 uri 下的下一级，转成现有 FileEntry
  static listDirectory(uri: string, sortKey: string, sortAsc: boolean): DirResult {
    const entries: FileEntry[] = [];
    const node: FafNode | undefined = FafEngine.nodes.get(uri);
    if (node === undefined) {
      return { ok: false, entries: [], error: 'FAF 节点未就绪，请从侧边栏卷列表进入' };
    }
    try {
      const it: fileAccess.FileIterator = node.listFile();
      let done: boolean = false;
      let guard: number = 0;
      while (!done && guard < 20000) {
        guard++;
        const r = it.next();
        done = r.done;
        if (done || r.value === undefined) {
          continue;
        }
        const info: fileAccess.FileInfo = r.value;
        const isDir: boolean = (info.mode & FLAG_DIR) !== 0 || (info.mode & FLAG_FILE) === 0;
        const name: string = info.fileName !== '' ? info.fileName : FafEngine.tailOf(info.uri);
        if (isDir) {
          FafEngine.nodes.set(info.uri, new FafNode(info));
        }
        entries.push({
          name: name,
          path: info.uri,
          isDir: isDir,
          size: isDir ? 0 : Number(info.size),
          mtime: Number(info.mtime),
          ext: FileUtils.extOf(name)
        });
      }
    } catch (e) {
      return { ok: false, entries: [], error: `FAF 读取失败：${errText(e)}` };
    }
    FileUtils.sortEntries(entries, sortKey, sortAsc);
    return { ok: true, entries: entries, error: '' };
  }

  static tailOf(uri: string): string {
    const i: number = uri.lastIndexOf('/');
    return i >= 0 ? uri.slice(i + 1) : uri;
  }

  // 友好模式：内置存储标准用户目录 uri（官方文档示例：file://docs/storage/Users/currentUser/Download）
  static userFolderUris(): FafVolume[] {
    const items: string[][] = [
      ['文档', 'Documents'],
      ['下载', 'Download'],
      ['图片', 'Pictures'],
      ['音频', 'Audios'],
      ['视频', 'Videos'],
      ['相机', 'Camera']
    ];
    const out: FafVolume[] = [];
    for (const it of items) {
      out.push({
        name: it[0],
        uri: `file://docs/storage/Users/currentUser/${it[1]}`,
        deviceType: DEVICE_LOCAL_DISK,
        deviceFlags: 0,
        isLocalDisk: true
      });
    }
    return out;
  }
}
