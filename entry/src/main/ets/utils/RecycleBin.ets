// 回收站（阶段6）
// 删除时把条目移动到应用沙箱内的回收站目录，并记录原始路径；
// 支持「还原」到原位置、「彻底删除」。仅对沙箱路径可用（FAF 提权视图直接永久删除）。
import fs from '@ohos.file.fs';
import preferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import { BusinessError } from '@kit.BasicServicesKit';
import { FileUtils } from './FileUtils';
import { FileOps, OpResult } from './FileOps';
import { FileEntry } from '../model/FileEntry';

const STORE_NAME: string = 'kaihong_recycle_bin';
const KEY_RECORDS: string = 'records';
const BIN_DIR_NAME: string = '.recycle_bin';

// 一条回收记录：id 对应回收站内的条目名，origin 是原路径
export interface RecycleRecord {
  id: string;
  name: string;
  origin: string;
  isDir: boolean;
  deletedAt: number;
}

export interface RecycleResult {
  ok: boolean;
  message: string;
}

export class RecycleBin {
  private static prefs: preferences.Preferences | null = null;
  private static binDir: string = '';

  static async init(context: common.UIAbilityContext): Promise<void> {
    try {
      RecycleBin.prefs = await preferences.getPreferences(context, STORE_NAME);
      RecycleBin.binDir = FileUtils.join(context.filesDir, BIN_DIR_NAME);
      if (!FileOps.exists(RecycleBin.binDir)) {
        fs.mkdirSync(RecycleBin.binDir);
      }
    } catch (e) {
      RecycleBin.prefs = null;
    }
  }

  static isReady(): boolean {
    return RecycleBin.prefs !== null;
  }

  static binPath(): string {
    return RecycleBin.binDir;
  }

  private static readRecords(): RecycleRecord[] {
    const out: RecycleRecord[] = [];
    const p: preferences.Preferences | null = RecycleBin.prefs;
    if (p === null) {
      return out;
    }
    try {
      const raw: string = p.getSync(KEY_RECORDS, '') as string;
      if (raw === '') {
        return out;
      }
      // 每条记录用「id\tisDir\tdeletedAt\torigin」编码，origin 不含制表符
      const lines: string[] = raw.split('\n');
      for (const line of lines) {
        if (line === '') {
          continue;
        }
        const parts: string[] = line.split('\t');
        if (parts.length < 4) {
          continue;
        }
        const isDir: boolean = parts[1] === '1';
        const deletedAt: number = Number(parts[2]);
        out.push({
          id: parts[0],
          name: FileOps.nameOf(parts[3]),
          origin: parts[3],
          isDir: isDir,
          deletedAt: deletedAt
        });
      }
    } catch (e) {
      // ignore
    }
    return out;
  }

  private static writeRecords(records: RecycleRecord[]): void {
    const p: preferences.Preferences | null = RecycleBin.prefs;
    if (p === null) {
      return;
    }
    const lines: string[] = [];
    for (const r of records) {
      lines.push(`${r.id}\t${r.isDir ? '1' : '0'}\t${r.deletedAt}\t${r.origin}`);
    }
    try {
      p.putSync(KEY_RECORDS, lines.join('\n'));
      p.flushSync();
    } catch (e) {
      const be: BusinessError = e as BusinessError;
      console.error(`[RecycleBin] write failed: ${be.code} ${be.message}`);
    }
  }

  // 把条目移入回收站（仅沙箱路径）
  static moveToBin(path: string): RecycleResult {
    if (FafPath(path)) {
      return { ok: false, message: '提权视图的项目不支持回收站，将直接永久删除' };
    }
    const records: RecycleRecord[] = RecycleBin.readRecords();
    const id: string = `${new Date().getTime()}_${Math.floor(Math.random() * 100000)}`;
    const target: string = FileUtils.join(RecycleBin.binDir, id);
    const r: OpResult = FileOps.rename(path, target);
    if (!r.ok) {
      return { ok: false, message: r.message };
    }
    records.push({
      id: id,
      name: FileOps.nameOf(path),
      origin: path,
      isDir: FileOps.isDir(target),
      deletedAt: new Date().getTime()
    });
    RecycleBin.writeRecords(records);
    return { ok: true, message: '' };
  }

  // 列出回收站条目（转成 FileEntry，path 为回收站内的实际路径）
  static list(): FileEntry[] {
    const out: FileEntry[] = [];
    const records: RecycleRecord[] = RecycleBin.readRecords();
    for (const r of records) {
      const path: string = FileUtils.join(RecycleBin.binDir, r.id);
      if (!FileOps.exists(path)) {
        continue;
      }
      out.push({
        name: r.name,
        path: path,
        isDir: r.isDir,
        size: 0,
        mtime: r.deletedAt,
        ext: r.isDir ? '' : FileUtils.extOf(r.name)
      });
    }
    return out;
  }

  // 根据回收站内的路径找到记录
  private static findRecord(binPath: string): RecycleRecord | undefined {
    const id: string = FileOps.nameOf(binPath);
    for (const r of RecycleBin.readRecords()) {
      if (r.id === id) {
        return r;
      }
    }
    return undefined;
  }

  // 还原：移回原路径
  static restore(binPath: string): RecycleResult {
    const r: RecycleRecord | undefined = RecycleBin.findRecord(binPath);
    if (r === undefined) {
      return { ok: false, message: '找不到回收记录' };
    }
    if (FileOps.exists(r.origin)) {
      return { ok: false, message: '原位置已存在同名项目，无法还原' };
    }
    const op: OpResult = FileOps.rename(binPath, r.origin);
    if (!op.ok) {
      return { ok: false, message: op.message };
    }
    const remain: RecycleRecord[] = RecycleBin.readRecords()
      .filter((x: RecycleRecord): boolean => x.id !== r.id);
    RecycleBin.writeRecords(remain);
    return { ok: true, message: '' };
  }

  // 彻底删除回收站中的一项
  static purge(binPath: string): RecycleResult {
    const r: RecycleRecord | undefined = RecycleBin.findRecord(binPath);
    const op: OpResult = FileOps.removeRecursive(binPath);
    if (!op.ok) {
      return { ok: false, message: op.message };
    }
    if (r !== undefined) {
      const remain: RecycleRecord[] = RecycleBin.readRecords()
        .filter((x: RecycleRecord): boolean => x.id !== r.id);
      RecycleBin.writeRecords(remain);
    }
    return { ok: true, message: '' };
  }

  // 清空回收站
  static empty(): RecycleResult {
    const records: RecycleRecord[] = RecycleBin.readRecords();
    let fail: string = '';
    for (const r of records) {
      const path: string = FileUtils.join(RecycleBin.binDir, r.id);
      if (!FileOps.exists(path)) {
        continue;
      }
      const op: OpResult = FileOps.removeRecursive(path);
      if (!op.ok && fail === '') {
        fail = op.message;
      }
    }
    RecycleBin.writeRecords([]);
    return fail === '' ? { ok: true, message: '' } : { ok: false, message: fail };
  }

  static count(): number {
    return RecycleBin.readRecords().length;
  }
}

// 局部判断，避免循环依赖 FafEngine
function FafPath(path: string): boolean {
  return path.startsWith('file://');
}
