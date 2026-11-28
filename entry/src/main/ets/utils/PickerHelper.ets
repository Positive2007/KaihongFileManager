// 目录授权工具（阶段2.1）
// 用途：普通应用受沙箱隔离，fs 无法直接列 /storage、/mnt 等真实目录（permission denied）。
// 正规做法：用系统 DocumentViewPicker 让用户主动选一个目录，系统返回带授权的 URI，
// 再用 fileUri.FileUri(uri).path 转成可遍历路径，交给 FileUtils.loadDirectory 读取。
// 参考：@kit.CoreFileKit 的 picker / fileUri（API 11+，2in1/PC 支持 FOLDER 模式）。
import { picker, fileUri } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';

export interface PickDirResult {
  ok: boolean;
  path: string;   // 授权后可遍历的真实路径
  canceled: boolean;
  error: string;
}

export class PickerHelper {
  // 拉起系统目录选择器，用户选一个文件夹后返回可遍历路径
  // context 由组件调用方注入（static 工具类中不能用无参 getContext 取 UIAbilityContext）
  static async pickDirectory(context: common.UIAbilityContext): Promise<PickDirResult> {
    try {
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 1;
      options.selectMode = picker.DocumentSelectMode.FOLDER;
      const viewPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await viewPicker.select(options);
      if (uris.length === 0) {
        return { ok: false, path: '', canceled: true, error: '' };
      }
      const path: string = new fileUri.FileUri(uris[0]).path;
      return { ok: true, path: path, canceled: false, error: '' };
    } catch (e) {
      const be: BusinessError = e as BusinessError;
      const msg: string = be.message !== undefined ? be.message : '未知错误';
      return { ok: false, path: '', canceled: false, error: msg };
    }
  }
}
