// 文件系统工具类
// 全部基于官方开发者文档「核心文件 Kit → @ohos.file.fs」：
//   developer.kaihong.com → 接口文档 → API 接口 → 文件管理（@ohos.file.fs）
// 阶段1 只做「只读」操作（列目录 / 读属性），保证稳定，不涉及任何删改。
import fs from '@ohos.file.fs';
import { BusinessError } from '@ohos.base';
import { FileEntry } from '../model/FileEntry';

// 目录加载结果
export interface DirResult {
  ok: boolean;
  entries: FileEntry[];
  error: string;
}

export class FileUtils {
  // ---------- 路径处理（不依赖额外 Kit，纯字符串处理最稳） ----------

  static join(dir: string, name: string): string {
    if (dir.endsWith('/')) {
      return dir + name;
    }
    return dir + '/' + name;
  }

  // 上级目录
  static parentOf(path: string): string {
    let p: string = path;
    if (p.length > 1 && p.endsWith('/')) {
      p = p.slice(0, p.length - 1);
    }
    const i: number = p.lastIndexOf('/');
    if (i <= 0) {
      return '/';
    }
    return p.slice(0, i);
  }

  // 小写扩展名（不含点）
  static extOf(name: string): string {
    const i: number = name.lastIndexOf('.');
    if (i <= 0 || i === name.length - 1) {
      return '';
    }
    return name.slice(i + 1).toLowerCase();
  }

  // ---------- 目录读取（fs.listFileSync + fs.statSync） ----------

  // 测试某路径是否可列出（用于侧边栏候选位置探测）
  static canList(path: string): boolean {
    try {
      fs.listFileSync(path);
      return true;
    } catch (e) {
      return false;
    }
  }

  // 加载目录：失败返回 ok=false（例如无权限、路径不存在）
  static loadDirectory(path: string, sortKey: string, sortAsc: boolean): DirResult {
    const entries: FileEntry[] = [];
    try {
      const names: string[] = fs.listFileSync(path);
      for (const name of names) {
        const full: string = FileUtils.join(path, name);
        try {
          const st: fs.Stat = fs.statSync(full);
          entries.push({
            name: name,
            path: full,
            isDir: st.isDirectory(),
            // API 12+ 的 Stat.size 是 bigint，必须 Number() 转换，否则类型不匹配
            size: st.isDirectory() ? 0 : Number(st.size),
            // Stat.mtime 是 bigint 且单位为秒，转 number 后乘 1000 得到毫秒
            mtime: st.isDirectory() ? 0 : Number(st.mtime) * 1000,
            ext: FileUtils.extOf(name)
          });
        } catch (e) {
          // 单个条目读取失败（如损坏的符号链接）直接跳过，不影响整个目录
        }
      }
    } catch (e) {
      const be: BusinessError = e as BusinessError;
      const msg: string = be.message !== undefined ? be.message : '未知错误';
      return { ok: false, entries: [], error: `无法读取「${path}」：${msg}` };
    }
    FileUtils.sortEntries(entries, sortKey, sortAsc);
    return { ok: true, entries: entries, error: '' };
  }

  // ---------- 排序（文件夹始终排在前，与 Windows 资源管理器一致） ----------

  static sortEntries(list: FileEntry[], sortKey: string, sortAsc: boolean): FileEntry[] {
    const arr: FileEntry[] = list.slice();
    arr.sort((a: FileEntry, b: FileEntry): number => {
      if (a.isDir !== b.isDir) {
        return a.isDir ? -1 : 1;
      }
      let r: number = 0;
      if (sortKey === 'size') {
        r = a.size - b.size;
      } else if (sortKey === 'time') {
        r = a.mtime - b.mtime;
      } else if (sortKey === 'type') {
        r = FileUtils.cmpStr(a.ext, b.ext);
      }
      if (r === 0) {
        r = FileUtils.cmpName(a.name, b.name);
      }
      return sortAsc ? r : -r;
    });
    return arr;
  }

  static cmpName(a: string, b: string): number {
    return FileUtils.cmpStr(a.toLowerCase(), b.toLowerCase());
  }

  static cmpStr(a: string, b: string): number {
    if (a < b) {
      return -1;
    }
    if (a > b) {
      return 1;
    }
    return 0;
  }

  // ---------- 展示格式化 ----------

  static formatSize(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`;
    }
    const kb: number = bytes / 1024;
    if (kb < 1024) {
      return `${kb.toFixed(1)} KB`;
    }
    const mb: number = kb / 1024;
    if (mb < 1024) {
      return `${mb.toFixed(1)} MB`;
    }
    const gb: number = mb / 1024;
    return `${gb.toFixed(2)} GB`;
  }

  static formatTime(ms: number): string {
    if (ms <= 0) {
      return '—';
    }
    const d: Date = new Date(ms);
    const p = (n: number): string => {
      return n < 10 ? `0${n}` : `${n}`;
    };
    return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`;
  }

  // ---------- 文件类型图标与标签（纯文本字符，无需图片资源，最稳） ----------

  static iconOf(entry: FileEntry): string {
    if (entry.isDir) {
      return '📁';
    }
    switch (entry.ext) {
      case 'mp3': case 'wav': case 'flac': case 'ogg': case 'aac': case 'm4a':
        return '🎵';
      case 'mp4': case 'mkv': case 'avi': case 'mov': case 'wmv': case 'flv': case 'webm':
        return '🎬';
      case 'jpg': case 'jpeg': case 'png': case 'gif': case 'bmp': case 'webp': case 'svg': case 'ico':
        return '🖼️';
      case 'md': case 'txt': case 'log':
        return '📄';
      case 'pdf':
        return '📕';
      case 'doc': case 'docx': case 'wps':
        return '📘';
      case 'xls': case 'xlsx': case 'et':
        return '📗';
      case 'csv':
        return '📊';
      case 'ppt': case 'pptx': case 'dps':
        return '📙';
      case 'zip': case 'rar': case '7z': case 'tar': case 'gz': case 'bz2': case 'xz':
        return '🗜️';
      case 'apk': case 'hap':
        return '📦';
      case 'exe': case 'bin': case 'so':
        return '⚙️';
      case 'html': case 'htm': case 'js': case 'ts': case 'py': case 'c': case 'cpp': case 'java':
      case 'sh': case 'json': case 'xml':
        return '📜';
      default:
        return '📄';
    }
  }

  static extLabel(ext: string): string {
    if (ext === '') {
      return '文件';
    }
    return `${ext.toUpperCase()} 文件`;
  }

  // 阶段3：按扩展名推断 MIME 类型，供 Want.startAbility 打开文件时指定 type
  // UNIFORM_DATA_TYPE 常量在部分 SDK 未导出，这里直接用官方标准 MIME 字符串，最稳。
  static mimeOf(ext: string): string {
    const e: string = ext.toLowerCase();
    switch (e) {
      case 'txt': case 'md': case 'log': case 'json': case 'xml': case 'js': case 'ts':
      case 'py': case 'c': case 'cpp': case 'java': case 'sh': case 'html': case 'htm': case 'csv':
        return 'text/plain';
      case 'pdf':
        return 'application/pdf';
      case 'jpg': case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'bmp':
        return 'image/bmp';
      case 'webp':
        return 'image/webp';
      case 'svg':
        return 'image/svg+xml';
      case 'mp3': case 'aac': case 'm4a':
        return 'audio/mpeg';
      case 'wav':
        return 'audio/wav';
      case 'flac':
        return 'audio/flac';
      case 'ogg':
        return 'audio/ogg';
      case 'mp4':
        return 'video/mp4';
      case 'mkv':
        return 'video/x-matroska';
      case 'avi':
        return 'video/x-msvideo';
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case 'zip':
        return 'application/zip';
      case 'rar':
        return 'application/x-rar-compressed';
      case '7z':
        return 'application/x-7z-compressed';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xls':
        return 'application/vnd.ms-excel';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'ppt':
        return 'application/vnd.ms-powerpoint';
      case 'pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      case 'apk':
        return 'application/vnd.android.package-archive';
      case 'hap':
        return 'application/octet-stream';
      default:
        return '*/*';
    }
  }
}
