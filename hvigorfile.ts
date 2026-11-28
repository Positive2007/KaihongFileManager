import { appTasks } from '@ohos/hvigor-ohos-plugin';

// 26.0.0 标准写法：export default 对象形式（老式 export { appTasks } 会被判为工程需升级）
export default {
  system: appTasks,
  plugins: []
}
