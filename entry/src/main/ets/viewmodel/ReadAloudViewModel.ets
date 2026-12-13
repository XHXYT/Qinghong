import { toastUtil } from '../common/utils/ui/ToastUtils';

/**
 * 「朗读网页」视图模型：OpenHarmony 无 Speech Kit 朗读控件（TextReader），
 * 入口保留、降级提示不支持；后续系统提供对应能力再恢复实现。
 */
class ReadAloudViewModel {

  /** 朗读入口：降级提示不支持 */
  startFromTab(): void {
    toastUtil.showToast({ message: $r('app.string.feature_not_supported') })
  }
}

export const readAloudVM = new ReadAloudViewModel()
