// 收藏夹持久化（阶段5）
// 用官方 @ohos.data.preferences 保存收藏路径列表，独立于文件操作逻辑。
// 用换行分隔的字符串存储（preferences 只支持基础类型，避免数组序列化的类型坑）。
import preferences from '@ohos.data.preferences';
import common from '@ohos.app.ability.common';
import { BusinessError } from '@kit.BasicServicesKit';

const STORE_NAME: string = 'kaihong_favorites';
const KEY_PATHS: string = 'paths';

export interface Favorite {
  path: string;
  name: string;
}

export class FavoritesStore {
  private static prefs: preferences.Preferences | null = null;

  // 初始化（应用启动时调用一次）
  static async init(context: common.UIAbilityContext): Promise<void> {
    try {
      FavoritesStore.prefs = await preferences.getPreferences(context, STORE_NAME);
    } catch (e) {
      FavoritesStore.prefs = null;
    }
  }

  // 读取全部收藏
  static list(): Favorite[] {
    const out: Favorite[] = [];
    const p: preferences.Preferences | null = FavoritesStore.prefs;
    if (p === null) {
      return out;
    }
    try {
      const raw: string = p.getSync(KEY_PATHS, '') as string;
      if (raw === '') {
        return out;
      }
      const paths: string[] = raw.split('\n');
      for (const path of paths) {
        if (path === '') {
          continue;
        }
        const i: number = path.lastIndexOf('/');
        const name: string = i >= 0 ? path.slice(i + 1) : path;
        out.push({ path: path, name: name === '' ? path : name });
      }
    } catch (e) {
      // 读取失败返回空列表，不影响主流程
    }
    return out;
  }

  static contains(path: string): boolean {
    for (const f of FavoritesStore.list()) {
      if (f.path === path) {
        return true;
      }
    }
    return false;
  }

  // 增删后整体回写
  static toggle(path: string): boolean {
    const current: string[] = [];
    for (const f of FavoritesStore.list()) {
      if (f.path !== path) {
        current.push(f.path);
      }
    }
    let added: boolean = false;
    if (!FavoritesStore.contains(path)) {
      current.push(path);
      added = true;
    }
    FavoritesStore.write(current);
    return added;
  }

  static remove(path: string): void {
    const current: string[] = [];
    for (const f of FavoritesStore.list()) {
      if (f.path !== path) {
        current.push(f.path);
      }
    }
    FavoritesStore.write(current);
  }

  private static write(paths: string[]): void {
    const p: preferences.Preferences | null = FavoritesStore.prefs;
    if (p === null) {
      return;
    }
    try {
      p.putSync(KEY_PATHS, paths.join('\n'));
      p.flushSync();
    } catch (e) {
      const be: BusinessError = e as BusinessError;
      console.error(`[FavoritesStore] write failed: ${be.code} ${be.message}`);
    }
  }
}
