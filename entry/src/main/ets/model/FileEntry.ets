// 文件条目数据模型
export interface FileEntry {
  name: string;    // 文件名
  path: string;    // 完整路径
  isDir: boolean;  // 是否文件夹
  size: number;    // 文件大小（字节，文件夹为 0）
  mtime: number;   // 修改时间（毫秒时间戳）
  ext: string;     // 小写扩展名（不含点，无扩展名为空字符串）
}
