// 大列表懒加载数据源（阶段6）
// 实现官方 IDataSource，配合 LazyForEach 让数万条目录也能流畅滚动。
// 每次 setData 后通知监听者 reload，页面无需重建组件树。
import { FileEntry } from '../model/FileEntry';

export class FileDataSource implements IDataSource {
  private data: FileEntry[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.data.length;
  }

  getData(index: number): FileEntry {
    return this.data[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const i: number = this.listeners.indexOf(listener);
    if (i >= 0) {
      this.listeners.splice(i, 1);
    }
  }

  // 替换数据并通知 UI 刷新
  setData(items: FileEntry[]): void {
    this.data = items;
    this.notifyReload();
  }

  private notifyReload(): void {
    // 从后往前遍历，避免监听者在回调中注销导致索引错位
    for (let i: number = this.listeners.length - 1; i >= 0; i--) {
      this.listeners[i].onDataReloaded();
    }
  }
}
