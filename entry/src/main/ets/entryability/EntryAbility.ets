// KaihongOS 文件管理器 - 入口 UIAbility（Stage 模型标准写法）
import AbilityConstant from '@ohos.app.ability.AbilityConstant';
import Want from '@ohos.app.ability.Want';
import hilog from '@ohos.hilog';
import UIAbility from '@ohos.app.ability.UIAbility';
import window from '@ohos.window';

const DOMAIN: number = 0x0A01;
const TAG: string = 'KFM';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'KaihongOS 文件管理器启动');
    // 把沙箱目录放入 AppStorage，供主页面读取（官方推荐的 UIAbility → 页面传值方式）
    AppStorage.setOrCreate('filesDir', this.context.filesDir);
    AppStorage.setOrCreate('cacheDir', this.context.cacheDir);
  }

  onDestroy(): void {
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, '加载主页面失败: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, '主页面加载完成');
    });
  }

  onForeground(): void {
  }

  onBackground(): void {
  }
}
