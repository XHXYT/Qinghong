import { fileIo } from '@kit.CoreFileKit';
import { _QhState } from '../entryability/AppState';
import { toastUtil } from '../common/utils/ui/ToastUtils';

/**
 * 桌面快捷方式：OpenHarmony 无 AppGalleryKit 固定快捷方式能力（checkPinShortcutPermitted /
 * requestNewPinShortcut / getPinShortcutInfos），入口保留、降级提示不支持；后续系统提供对应能力再恢复实现。
 */
export class ShortcutViewModel {

  /** URL → 稳定短 key（djb2 哈希），同一页面重复添加复用同一快捷方式 id */
  static urlKey(url: string): string {
    let h: number = 5381
    for (let i = 0; i < url.length; i++) {
      h = ((h << 5) + h + url.charCodeAt(i)) >>> 0
    }
    return h.toString(36)
  }

  /** 快捷方式图标目录（专门文件夹，避免图标散放在 files 根目录） */
  static iconDir(): string {
    const dir: string = `${_QhState.Context.filesDir}/shortcut_icons`
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir)
    }
    return dir
  }

  /** 旧版图标曾散放在 files 根目录：启动时迁入专门文件夹 */
  static migrateLegacyIcons(): void {
    try {
      const filesDir: string = _QhState.Context.filesDir
      const dir: string = ShortcutViewModel.iconDir()
      const names: string[] = fileIo.listFileSync(filesDir)
      for (const name of names) {
        if (name.startsWith('shortcut_icon_') && name.endsWith('.png')) {
          fileIo.moveFileSync(`${filesDir}/${name}`, `${dir}/${name}`)
        }
      }
    } catch (e) {
      console.error(`[ShortcutViewModel] 旧图标迁移失败: ${e}`)
    }
  }

  /** 清理孤儿图标：无固定快捷方式查询接口，暂无法对照桌面列表清理 */
  static async cleanOrphanIcons(): Promise<void> {
  }

  /** 添加快捷方式到桌面：降级提示不支持 */
  async addToDesktop(_shortcutKey: string, _title: string, _url: string): Promise<void> {
    toastUtil.showToast({ message: $r('app.string.feature_not_supported') })
  }
}

export const shortcutVM: ShortcutViewModel = new ShortcutViewModel()
