// 标签页状态快照（阶段5）
// 保存一个标签的导航上下文；切换标签时把当前页面状态存进去、把目标标签状态恢复到页面。
export interface TabState {
  id: number;
  title: string;
  path: string;
  history: string[];
  historyIndex: number;
  sortKey: string;
  sortAsc: boolean;
  isListView: boolean;
  browseMode: string;
}
