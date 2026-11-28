// 预览工具（阶段5）
// 图片预览：沙箱路径经 fileUri 转 file:// URI；FAF 路径本就是 URI，直接用
// 文本预览：fs.readTextSync，限长防止大文件卡顿
// 复制路径：系统剪贴板 pasteboard
import fs from '@ohos.file.fs';
import { fileUri } from '@kit.CoreFileKit';
import pasteboard from '@ohos.pasteboard';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { FileEntry } from '../model/FileEntry';
import { FafEngine } from './FafEngine';

// 文本预览最大读取字节数（512KB）
const MAX_TEXT_BYTES: number = 512 * 1024;

export interface TextPreview {
  ok: boolean;
  content: string;
  error: string;
  truncated: boolean;
}

export class PreviewHelper {
  static IMAGE_EXTS: string[] = ['jpg', 'jpeg', 'png', 'gif', 'bmp', 'webp', 'svg', 'ico', 'heic'];
  static TEXT_EXTS: string[] = ['txt', 'md', 'log', 'json', 'xml', 'js', 'ts', 'html', 'htm',
    'css', 'py', 'c', 'cpp', 'h', 'java', 'sh', 'csv', 'yaml', 'yml', 'sql', 'bat', 'cmd', 'ets'];

  static isImage(entry: FileEntry): boolean {
    if (entry.isDir) {
      return false;
    }
    return PreviewHelper.IMAGE_EXTS.indexOf(entry.ext) >= 0;
  }

  // HTML/SVG 用图片预览会失败，归为文本更合适
  static isText(entry: FileEntry): boolean {
    if (entry.isDir) {
      return false;
    }
    if (entry.ext === 'svg' || entry.ext === 'html' || entry.ext === 'htm') {
      return true;
    }
    return PreviewHelper.TEXT_EXTS.indexOf(entry.ext) >= 0;
  }

  // 把条目路径转成 Image 组件可加载的 URI
  static imageUri(path: string): string {
    if (FafEngine.isFafPath(path)) {
      return path;
    }
    try {
      return fileUri.getUriFromPath(path);
    } catch (e) {
      return path;
    }
  }

  // 读取文本预览（限长），FAF URI 无法用 fs 读，明确报错
  static readText(path: string): TextPreview {
    if (FafEngine.isFafPath(path)) {
      return { ok: false, content: '', error: '提权视图的文件请用系统应用打开', truncated: false };
    }
    try {
      const st: fs.Stat = fs.statSync(path);
      const truncated: boolean = Number(st.size) > MAX_TEXT_BYTES;
      let content: string = '';
      if (truncated) {
        // 只读前 MAX_TEXT_BYTES 字节：用 open + readSync，避免整文件读入
        const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
        try {
          const buf: ArrayBuffer = new ArrayBuffer(MAX_TEXT_BYTES);
          const n: number = fs.readSync(file.fd, buf);
          const decoder: util.TextDecoder = new util.TextDecoder('utf-8');
          content = decoder.decodeToString(new Uint8Array(buf, 0, n));
        } finally {
          fs.closeSync(file.fd);
        }
      } else {
        content = fs.readTextSync(path);
      }
      // 去 UTF-8 BOM
      if (content.length > 0 && content.charCodeAt(0) === 0xFEFF) {
        content = content.substring(1);
      }
      return { ok: true, content: content, error: '', truncated: truncated };
    } catch (e) {
      const be: BusinessError = e as BusinessError;
      const msg: string = be.message !== undefined ? be.message : '未知错误';
      return { ok: false, content: '', error: `读取失败：${msg}`, truncated: false };
    }
  }

  // 复制文本到系统剪贴板
  static copyToClipboard(text: string): boolean {
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setDataSync(data);
      return true;
    } catch (e) {
      return false;
    }
  }
}
