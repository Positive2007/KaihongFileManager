// 搜索与筛选工具（阶段4）
// 当前目录即时过滤 + 递归搜索（fs.listFileSync recursion）+ 类型筛选 + 隐藏文件开关
// 全部基于官方 @ohos.file.fs，纯同步实现，不改动任何已有文件操作逻辑。
import fs from '@ohos.file.fs';
import { BusinessError } from '@kit.BasicServicesKit';
import { FileEntry } from '../model/FileEntry';
import { FileUtils, DirResult } from './FileUtils';

// 类型筛选枚举值
export const FILTER_ALL: string = 'all';
export const FILTER_IMAGE: string = 'image';
export const FILTER_DOC: string = 'doc';
export const FILTER_MEDIA: string = 'media';
export const FILTER_ARCHIVE: string = 'archive';
export const FILTER_CODE: string = 'code';
export const FILTER_FOLDER: string = 'folder';

// 递归搜索上限：防止在超大目录上卡死
const MAX_RESULTS: number = 5000;

export class SearchHelper {
  // ---------- 隐藏文件判断（以 . 开头） ----------
  static isHidden(name: string): boolean {
    return name.startsWith('.') && name !== '.' && name !== '..';
  }

  // ---------- 类型匹配 ----------
  static matchType(entry: FileEntry, filter: string): boolean {
    if (filter === FILTER_ALL) {
      return true;
    }
    if (filter === FILTER_FOLDER) {
      return entry.isDir;
    }
    if (entry.isDir) {
      return false;
    }
    const e: string = entry.ext;
    if (filter === FILTER_IMAGE) {
      return ['jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp', 'svg', 'ico', 'heic'].indexOf(e) >= 0;
    }
    if (filter === FILTER_DOC) {
      return ['txt', 'md', 'log', 'pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx',
        'csv', 'wps', 'et', 'dps', 'rtf', 'html', 'htm'].indexOf(e) >= 0;
    }
    if (filter === FILTER_MEDIA) {
      return ['mp3', 'wav', 'flac', 'ogg', 'aac', 'm4a', 'mp4', 'mkv', 'avi',
        'mov', 'wmv', 'flv', 'webm'].indexOf(e) >= 0;
    }
    if (filter === FILTER_ARCHIVE) {
      return ['zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz', 'iso'].indexOf(e) >= 0;
    }
    if (filter === FILTER_CODE) {
      return ['js', 'ts', 'py', 'c', 'cpp', 'h', 'java', 'sh', 'json', 'xml',
        'yaml', 'yml', 'ets', 'html', 'css', 'sql', 'bat', 'cmd'].indexOf(e) >= 0;
    }
    return true;
  }

  // ---------- 关键字匹配（名称，忽略大小写） ----------
  static matchKeyword(name: string, keyword: string): boolean {
    if (keyword === '') {
      return true;
    }
    return name.toLowerCase().indexOf(keyword.toLowerCase()) >= 0;
  }

  // ---------- 当前目录即时过滤（不改数据源，返回新数组） ----------
  static filterCurrent(entries: FileEntry[], keyword: string, filter: string,
    showHidden: boolean): FileEntry[] {
    const out: FileEntry[] = [];
    for (const e of entries) {
      if (!showHidden && SearchHelper.isHidden(e.name)) {
        continue;
      }
      if (!SearchHelper.matchType(e, filter)) {
        continue;
      }
      if (!SearchHelper.matchKeyword(e.name, keyword)) {
        continue;
      }
      out.push(e);
    }
    return out;
  }

  // ---------- 递归搜索（沙箱路径） ----------
  // fs.listFileSync(path, { recursion: true }) 返回相对路径（以 / 开头），
  // 需要拼回完整路径再 stat 拿大小/时间。命中上限即停止，避免卡死。
  static searchRecursive(root: string, keyword: string, filter: string,
    showHidden: boolean): DirResult {
    try {
      const relatives: string[] = fs.listFileSync(root, { recursion: true });
      const out: FileEntry[] = [];
      for (const rel of relatives) {
        if (out.length >= MAX_RESULTS) {
          break;
        }
        // 去掉开头的 '/'，统一拼路径
        const clean: string = rel.startsWith('/') ? rel.slice(1) : rel;
        const name: string = FileOpsName(clean);
        if (!showHidden && SearchHelper.isHidden(name)) {
          continue;
        }
        const full: string = FileUtils.join(root, clean);
        let st: fs.Stat;
        try {
          st = fs.statSync(full);
        } catch (e) {
          continue;
        }
        const isDir: boolean = st.isDirectory();
        const entry: FileEntry = {
          name: name,
          path: full,
          isDir: isDir,
          size: isDir ? 0 : Number(st.size),
          mtime: isDir ? 0 : Number(st.mtime) * 1000,
          ext: isDir ? '' : FileUtils.extOf(name)
        };
        if (!SearchHelper.matchType(entry, filter)) {
          continue;
        }
        if (!SearchHelper.matchKeyword(name, keyword)) {
          continue;
        }
        out.push(entry);
      }
      return { ok: true, entries: out, error: out.length >= MAX_RESULTS ? `结果超过 ${MAX_RESULTS} 条，仅显示前 ${MAX_RESULTS} 条` : '' };
    } catch (e) {
      const be: BusinessError = e as BusinessError;
      const msg: string = be.message !== undefined ? be.message : '未知错误';
      return { ok: false, entries: [], error: `递归搜索失败：${msg}` };
    }
  }

  // ---------- 筛选标签文案 ----------
  static filterLabel(filter: string): string {
    if (filter === FILTER_IMAGE) { return '图片'; }
    if (filter === FILTER_DOC) { return '文档'; }
    if (filter === FILTER_MEDIA) { return '音视频'; }
    if (filter === FILTER_ARCHIVE) { return '压缩包'; }
    if (filter === FILTER_CODE) { return '代码'; }
    if (filter === FILTER_FOLDER) { return '文件夹'; }
    return '全部';
  }
}

// 从相对路径（可能含多级）取最后一段名称
function FileOpsName(path: string): string {
  const i: number = path.lastIndexOf('/');
  return i >= 0 ? path.slice(i + 1) : path;
}
