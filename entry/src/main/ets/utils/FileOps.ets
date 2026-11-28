// 文件操作工具类（阶段2）
// 全部基于官方 @ohos.file.fs 接口：
//   mkdirSync / renameSync / copyFileSync / unlinkSync / rmdirSync / accessSync / statSync
// 说明：OpenHarmony 没有递归删除目录的 API，rmdirSync 只能删空目录，
//       因此目录的删除/复制都由本类自行递归实现。
import fs from '@ohos.file.fs';
import { FileUtils } from './FileUtils';

export interface OpResult {
  ok: boolean;
  message: string;
}

function errMsg(e: Error): string {
  const msg: string = e.message;
  return msg !== undefined && msg !== '' ? msg : '未知错误';
}

export class FileOps {
  // ---------- 基础判断 ----------

  static exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  static isDir(path: string): boolean {
    try {
      return fs.statSync(path).isDirectory();
    } catch (e) {
      return false;
    }
  }

  // 取路径最后一段名称
  static nameOf(path: string): string {
    const i: number = path.lastIndexOf('/');
    return i >= 0 ? path.slice(i + 1) : path;
  }

  // 生成不冲突的目标路径：同名加「 - 副本」，再冲突加「 - 副本2」「 - 副本3」
  static uniquePath(dir: string, name: string): string {
    let candidate: string = FileUtils.join(dir, name);
    if (!FileOps.exists(candidate)) {
      return candidate;
    }
    const dot: number = name.lastIndexOf('.');
    const base: string = dot > 0 ? name.slice(0, dot) : name;
    const ext: string = dot > 0 ? name.slice(dot) : '';
    let n: number = 2;
    while (true) {
      const suffix: string = n === 2 ? ' - 副本' : ` - 副本${n}`;
      candidate = FileUtils.join(dir, `${base}${suffix}${ext}`);
      if (!FileOps.exists(candidate)) {
        return candidate;
      }
      n++;
    }
  }

  // ---------- 单步操作 ----------

  static mkdir(path: string): OpResult {
    try {
      if (FileOps.exists(path)) {
        return { ok: false, message: '同名项目已存在' };
      }
      fs.mkdirSync(path);
      return { ok: true, message: '' };
    } catch (e) {
      return { ok: false, message: errMsg(e as Error) };
    }
  }

  // 重命名 / 同文件系统内移动，统一用官方 renameSync
  static rename(oldPath: string, newPath: string): OpResult {
    try {
      if (oldPath === newPath) {
        return { ok: true, message: '' };
      }
      if (FileOps.exists(newPath)) {
        return { ok: false, message: '目标名称已存在' };
      }
      fs.renameSync(oldPath, newPath);
      return { ok: true, message: '' };
    } catch (e) {
      return { ok: false, message: errMsg(e as Error) };
    }
  }

  // ---------- 递归复制 ----------

  static copyRecursive(src: string, dst: string): OpResult {
    try {
      if (FileOps.isDir(src)) {
        fs.mkdirSync(dst);
        const names: string[] = fs.listFileSync(src);
        for (const name of names) {
          const r: OpResult = FileOps.copyRecursive(
            FileUtils.join(src, name),
            FileUtils.join(dst, name)
          );
          if (!r.ok) {
            return r;
          }
        }
      } else {
        fs.copyFileSync(src, dst);
      }
      return { ok: true, message: '' };
    } catch (e) {
      return { ok: false, message: errMsg(e as Error) };
    }
  }

  // ---------- 递归删除 ----------

  static removeRecursive(path: string): OpResult {
    try {
      if (FileOps.isDir(path)) {
        const names: string[] = fs.listFileSync(path);
        for (const name of names) {
          const r: OpResult = FileOps.removeRecursive(FileUtils.join(path, name));
          if (!r.ok) {
            return r;
          }
        }
        fs.rmdirSync(path);
      } else {
        fs.unlinkSync(path);
      }
      return { ok: true, message: '' };
    } catch (e) {
      return { ok: false, message: errMsg(e as Error) };
    }
  }

  // ---------- 粘贴到目标目录 ----------

  // 将单个来源放入目标目录；copy=复制，cut=移动；同名自动改副本名
  static pasteInto(src: string, targetDir: string, cut: boolean): OpResult {
    // 防止把目录复制/移动到它自己或它的子目录里（会无限递归）
    if (targetDir === src || targetDir.startsWith(`${src}/`)) {
      return { ok: false, message: '不能粘贴到来源目录自身或其子目录' };
    }
    const dst: string = FileOps.uniquePath(targetDir, FileOps.nameOf(src));
    if (cut) {
      return FileOps.rename(src, dst);
    }
    return FileOps.copyRecursive(src, dst);
  }
}
