import { NaviContainer, NaviBarButton } from '../components/NaviContainer';
import { ContextMenuItem } from '../common/entity/CusItemInfo';
import { downloadVM, DownloadViewModel } from '../viewmodel/DownloadViewModel';
import DownloadRecordInfo from '../common/entity/DownloadRecordInfo';
import { toastUtil } from '../common/utils/ui/ToastUtils';
import { QhState, _QhState } from '../entryability/AppState';
import { pasteboard, BusinessError } from '@kit.BasicServicesKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { Want, wantConstant } from '@kit.AbilityKit';
import { CustomContentDialog, SymbolGlyphModifier } from '@kit.ArkUI';
import { buildDialogButtons } from '../components/dialog/AppContentDialog';
import { preferenceUtil } from '../common/utils/storage/PreferenceUtil';
import { AppConstants } from '../common/constants/AppConstants';

/** 文件类型扩展名表（按图标类别分组，小写比较） */
const VIDEO_EXT: string[] = ['mp4', 'mkv', 'avi', 'mov', 'wmv', 'flv', 'm4v', 'ts',
  'webm', '3gp', 'mpg', 'mpeg', 'rmvb', 'rm', 'm2ts', 'm3u8']
const AUDIO_EXT: string[] = ['mp3', 'flac', 'wav', 'aac', 'ogg', 'm4a', 'wma', 'ape', 'opus', 'amr']
const IMAGE_EXT: string[] = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'svg', 'heic', 'ico', 'tiff', 'avif']
const ARCHIVE_EXT: string[] = ['zip', 'rar', '7z', 'tar', 'gz', 'bz2', 'xz', 'iso']
const INSTALL_EXT: string[] = ['apk', 'hap', 'ipa', 'exe', 'dmg', 'pkg', 'msi', 'app']
const DOC_EXT: string[] = ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx', 'csv', 'txt', 'md',
  'rtf', 'odt', 'ods', 'odp', 'wps', 'et', 'dps', 'pages', 'numbers', 'key', 'html', 'htm', 'xml', 'json', 'epub']

/** 扩展名 → MIME 类型（隐式 Want.type 用；未识别回退 application/octet-stream） */
const MIME_OF_EXT: Record<string, string> = {
  'mp4': 'video/mp4', 'mkv': 'video/x-matroska', 'avi': 'video/x-msvideo', 'mov': 'video/quicktime',
  'wmv': 'video/x-ms-wmv', 'flv': 'video/x-flv', 'm4v': 'video/x-m4v', 'ts': 'video/mp2t',
  'webm': 'video/webm', '3gp': 'video/3gpp', 'mpg': 'video/mpeg', 'mpeg': 'video/mpeg',
  'rmvb': 'application/vnd.rn-realmedia-vbr', 'rm': 'application/vnd.rn-realmedia',
  'm2ts': 'video/mp2t', 'm3u8': 'application/vnd.apple.mpegurl',
  'mp3': 'audio/mpeg', 'flac': 'audio/flac', 'wav': 'audio/x-wav', 'aac': 'audio/aac',
  'ogg': 'audio/ogg', 'm4a': 'audio/mp4', 'wma': 'audio/x-ms-wma', 'ape': 'audio/x-ape',
  'opus': 'audio/ogg', 'amr': 'audio/amr',
  'jpg': 'image/jpeg', 'jpeg': 'image/jpeg', 'png': 'image/png', 'gif': 'image/gif',
  'webp': 'image/webp', 'bmp': 'image/bmp', 'svg': 'image/svg+xml', 'heic': 'image/heic',
  'ico': 'image/x-icon', 'tiff': 'image/tiff', 'avif': 'image/avif',
  'zip': 'application/zip', 'rar': 'application/vnd.rar', '7z': 'application/x-7z-compressed',
  'tar': 'application/x-tar', 'gz': 'application/gzip', 'bz2': 'application/x-bzip2',
  'xz': 'application/x-xz', 'iso': 'application/x-iso9660-image',
  'apk': 'application/vnd.android.package-archive', 'msi': 'application/x-msi',
  'dmg': 'application/x-apple-diskimage', 'exe': 'application/x-msdownload',
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'csv': 'text/csv', 'txt': 'text/plain', 'md': 'text/markdown', 'rtf': 'application/rtf',
  'odt': 'application/vnd.oasis.opendocument.text',
  'ods': 'application/vnd.oasis.opendocument.spreadsheet',
  'odp': 'application/vnd.oasis.opendocument.presentation',
  'html': 'text/html', 'htm': 'text/html', 'xml': 'application/xml', 'json': 'application/json',
  'epub': 'application/epub+zip'
}

/** 状态分类 tab 键（标签文案：all 用专属资源，其余复用状态文案） */
const STATUS_CATEGORY_KEYS: string[] = ['all', 'downloading', 'paused', 'completed', 'failed']
/** 文件类型分类 tab 键（切换分类后启用，other 兜底未识别类型） */
const TYPE_CATEGORY_KEYS: string[] = ['all', 'doc', 'archive', 'install', 'image', 'video', 'audio', 'other']

@Builder
export function DownloadsBuilder() {
  DownloadsPage()
}

@ComponentV2
struct DownloadsPage {
  private pageStack: NavPathStack = new NavPathStack()
  /** 搜索关键字（按文件名 / 下载地址过滤） */
  @Local searchText: string = ''
  /** 当前分类（all / downloading / paused / completed / failed / doc / archive / install / image / video） */
  @Local category: string = 'all'
  /** 分类 tab 模式：status（按下载状态）/ type（按文件类型） */
  @Local categoryMode: string = 'status'
  /** 重命名弹窗输入内容 */
  @Local renameInput: string = ''
  private renameTarget: DownloadRecordInfo | null = null
  private renameDialog: CustomDialogController | undefined = undefined
  /** 删除拦截弹窗目标记录 */
  @Local deleteTarget: DownloadRecordInfo | null = null
  private deleteDialog: CustomDialogController | undefined = undefined

  aboutToAppear(): void {
    downloadVM.loadAll().then((): void => {
      downloadVM.syncStale()
    })
    preferenceUtil.get<string>(AppConstants.KEY_DOWNLOAD_CATEGORY_MODE, 'status')
      .then((v: string): void => {
        if (v === 'status' || v === 'type') {
          this.categoryMode = v
        }
      })
      .catch((): void => {
      })
    this.renameDialog = new CustomDialogController({
      builder: CustomContentDialog({
        primaryTitle: $r('app.string.download_menu_rename'),
        contentBuilder: (): void => {
          this.renameDialogContent()
        },
        buttons: buildDialogButtons([$r('app.string.cancel'), $r('app.string.save')], false,
          (index: number): void => {
            if (index === 1) {
              this.confirmRename()
            }
            this.renameDialog?.close()
          }),
        contentAreaPadding: { top: 8, bottom: 8, left: 24, right: 24 }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      cornerRadius: 32
    })
    this.deleteDialog = new CustomDialogController({
      builder: CustomContentDialog({
        primaryTitle: $r('app.string.delete'),
        contentBuilder: (): void => {
          this.deleteDialogContent()
        },
        contentAreaPadding: { top: 8, bottom: 8, left: 24, right: 24 }
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      cornerRadius: 32
    })
  }

  /** 当前模式下的分类 tab 键列表 */
  @Computed
  get categoryKeys(): string[] {
    if (this.categoryMode === 'type') {
      return TYPE_CATEGORY_KEYS
    }
    return STATUS_CATEGORY_KEYS
  }

  /** 分类 + 搜索过滤后的可见记录 */
  @Computed
  get visibleRecords(): DownloadRecordInfo[] {
    const q: string = this.searchText.trim().toLowerCase()
    const out: DownloadRecordInfo[] = []
    for (const r of downloadVM.records) {
      if (this.categoryMode === 'status') {
        if (this.category !== 'all' && r.status !== this.category) {
          continue
        }
      } else if (this.category !== 'all' && this.fileCategoryOf(r.fileName) !== this.category) {
        continue
      }
      if (q !== '' && r.fileName.toLowerCase().indexOf(q) < 0 && r.url.toLowerCase().indexOf(q) < 0) {
        continue
      }
      out.push(r)
    }
    return out
  }

  private formatTime(time: number): string {
    const d = new Date(time)
    const month = `${d.getMonth() + 1}`.padStart(2, '0')
    const day = `${d.getDate()}`.padStart(2, '0')
    const hour = `${d.getHours()}`.padStart(2, '0')
    const minute = `${d.getMinutes()}`.padStart(2, '0')
    return `${month}-${day} ${hour}:${minute}`
  }

  /** 文件名所属文件类型分类（doc / archive / install / image / video / audio；未识别扩展名归入 other） */
  private fileCategoryOf(fileName: string): string {
    const dot: number = fileName.lastIndexOf('.')
    const ext: string = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : ''
    if (VIDEO_EXT.indexOf(ext) >= 0) {
      return 'video'
    }
    if (AUDIO_EXT.indexOf(ext) >= 0) {
      return 'audio'
    }
    if (IMAGE_EXT.indexOf(ext) >= 0) {
      return 'image'
    }
    if (ARCHIVE_EXT.indexOf(ext) >= 0) {
      return 'archive'
    }
    if (INSTALL_EXT.indexOf(ext) >= 0) {
      return 'install'
    }
    if (DOC_EXT.indexOf(ext) >= 0) {
      return 'doc'
    }
    return 'other'
  }

  /** 分类 tab 标签文案 */
  private tabLabel(key: string): ResourceStr {
    if (key === 'downloading') {
      return $r('app.string.status_downloading')
    }
    if (key === 'paused') {
      return $r('app.string.status_paused')
    }
    if (key === 'completed') {
      return $r('app.string.status_completed')
    }
    if (key === 'failed') {
      return $r('app.string.status_failed')
    }
    if (key === 'doc') {
      return $r('app.string.download_cat_doc')
    }
    if (key === 'archive') {
      return $r('app.string.download_cat_archive')
    }
    if (key === 'install') {
      return $r('app.string.download_cat_install')
    }
    if (key === 'image') {
      return $r('app.string.download_cat_image')
    }
    if (key === 'video') {
      return $r('app.string.download_cat_video')
    }
    if (key === 'audio') {
      return $r('app.string.download_cat_audio')
    }
    if (key === 'other') {
      return $r('app.string.download_cat_other')
    }
    return $r('app.string.download_tab_all')
  }

  /** 按扩展名映射文件类型图标：视频/音频/图片/压缩包/安装包，其余默认文档 */
  private fileIcon(fileName: string): Resource {
    const dot: number = fileName.lastIndexOf('.')
    const ext: string = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : ''
    if (VIDEO_EXT.indexOf(ext) >= 0) {
      return $r('sys.symbol.video')
    }
    if (AUDIO_EXT.indexOf(ext) >= 0) {
      return $r('sys.symbol.music')
    }
    if (IMAGE_EXT.indexOf(ext) >= 0) {
      return $r('sys.symbol.picture')
    }
    if (ARCHIVE_EXT.indexOf(ext) >= 0) {
      return $r('sys.symbol.doc_zipper')
    }
    if (INSTALL_EXT.indexOf(ext) >= 0) {
      return $r('sys.symbol.install')
    }
    return $r('sys.symbol.doc_text')
  }

  /** 文件扩展名对应 UTD 类型（分享面板按类型匹配可接收应用） */
  private utdOf(fileName: string): string {
    const dot: number = fileName.lastIndexOf('.')
    const ext: string = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : ''
    if (VIDEO_EXT.indexOf(ext) >= 0) {
      return 'general.video'
    }
    if (AUDIO_EXT.indexOf(ext) >= 0) {
      return 'general.audio'
    }
    if (IMAGE_EXT.indexOf(ext) >= 0) {
      return 'general.image'
    }
    if (ARCHIVE_EXT.indexOf(ext) >= 0) {
      return 'general.archive'
    }
    return 'general.file'
  }

  /** 成品文件是否已落盘（可打开 / 分享文件） */
  private fileReady(r: DownloadRecordInfo): boolean {
    try {
      return r.status === 'completed' && fileIo.accessSync(r.path)
    } catch (e) {
      return false
    }
  }

  /** 进度百分比（-1 = 总大小未知） */
  private percentOf(r: DownloadRecordInfo): number {
    const v: number | undefined = downloadVM.progressOf.get(r.path)
    return v ?? -1
  }

  /** 进度条右侧标签：已知总大小显示百分比，未知显示已接收字节数 */
  private progressLabel(r: DownloadRecordInfo): string {
    const percent: number = this.percentOf(r)
    if (percent >= 0) {
      return `${Math.floor(percent)}%`
    }
    return DownloadViewModel.formatSize(this.displayRecv(r))
  }

  /** 显示用已收字节：下载中取实时值（HLS 含乱序缓冲与在途），其余取落盘记录值 */
  private displayRecv(r: DownloadRecordInfo): number {
    if (r.status === 'downloading') {
      const v: number | undefined = downloadVM.displayRecvOf.get(r.path)
      if (v !== undefined && v > 0) {
        return v
      }
    }
    return r.receivedSize
  }

  /** 副标题：已下载 / 总大小 · 速度（总大小未知时用分片估算值；保存类记录无大小则留空） */
  private sizeLabel(r: DownloadRecordInfo): string {
    if (r.status === 'completed' && r.receivedSize <= 0) {
      return ''
    }
    const speed: number = downloadVM.speedOf.get(r.path) ?? 0
    return DownloadViewModel.subtitleOf(this.displayRecv(r), downloadVM.displayTotalOf(r), speed, r.status === 'downloading')
  }

  private statusText(status: string): ResourceStr {
    if (status === 'completed') {
      return $r('app.string.status_completed')
    }
    if (status === 'failed') {
      return $r('app.string.status_failed')
    }
    if (status === 'paused') {
      return $r('app.string.status_paused')
    }
    return $r('app.string.status_downloading')
  }

  private statusColor(status: string): ResourceColor {
    if (status === 'completed') {
      return Color.Green
    }
    if (status === 'failed') {
      return Color.Red
    }
    if (status === 'paused') {
      return Color.Orange
    }
    return $r('sys.color.font_secondary')
  }

  /** 文件名 MIME 类型（隐式 Want 匹配用） */
  private mimeOf(fileName: string): string {
    const dot: number = fileName.lastIndexOf('.')
    const ext: string = dot >= 0 ? fileName.substring(dot + 1).toLowerCase() : ''
    const mime: string | undefined = MIME_OF_EXT[ext]
    return mime ?? 'application/octet-stream'
  }

  // —— 长按菜单动作 ——

  /** 其它应用打开：隐式 Want（viewData + 文件 URI + MIME + 读授权），系统弹出可打开应用选择器 */
  private openWithOtherApp(r: DownloadRecordInfo): void {
    if (!this.fileReady(r)) {
      toastUtil.showToast({ message: $r('app.string.download_file_missing') })
      return
    }
    const want: Want = {
      action: 'ohos.want.action.viewData',
      uri: fileUri.getUriFromPath(r.path),
      type: this.mimeOf(r.fileName),
      flags: wantConstant.Flags.FLAG_AUTH_READ_URI_PERMISSION
    }
    _QhState.Context.startAbility(want)
      .catch((error: BusinessError): void => {
        toastUtil.showToast({ message: $r('app.string.open_with_failed') })
      })
  }

  /** 重命名弹窗 */
  private openRenameDialog(r: DownloadRecordInfo): void {
    this.renameTarget = r
    this.renameInput = r.fileName
    this.renameDialog?.open()
  }

  private confirmRename(): void {
    const target: DownloadRecordInfo | null = this.renameTarget
    if (target === null) {
      return
    }
    downloadVM.renameRecord(target, this.renameInput).then((ok: boolean): void => {
      if (!ok) {
        toastUtil.showToast({ message: $r('app.string.download_rename_failed') })
      }
    })
  }

  /** 复制下载链接 */
  private copyDownloadLink(r: DownloadRecordInfo): void {
    const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, r.url)
    pasteboard.getSystemPasteboard().setData(data)
      .then((): void => {
        toastUtil.showToast({ message: $r('app.string.copied') })
      })
      .catch((): void => {
      })
  }

  /** 分享：已完成且文件在则分享文件本体，否则分享下载链接 */
  private shareRecord(r: DownloadRecordInfo): void {
    try {
      if (this.fileReady(r)) {
        const data = new systemShare.SharedData({
          utd: this.utdOf(r.fileName),
          uri: fileUri.getUriFromPath(r.path),
          title: r.fileName
        })
        const controller = new systemShare.ShareController(data)
        controller.show(_QhState.Context, {})
          .catch((error: BusinessError): void => {
            console.error(`[DownloadsPage] 分享文件失败: ${error.code} ${error.message}`)
          })
        return
      }
      const data = new systemShare.SharedData({
        utd: 'general.hyperlink',
        content: r.url,
        title: r.fileName
      })
      const controller = new systemShare.ShareController(data)
      controller.show(_QhState.Context, {})
        .catch((error: BusinessError): void => {
          console.error(`[DownloadsPage] 分享链接失败: ${error.code} ${error.message}`)
        })
    } catch (e) {
      console.error(`[DownloadsPage] 分享异常: ${e}`)
    }
  }

  /** 删除拦截弹窗：删除任务及对应文件 / 仅删除任务 / 取消 */
  private confirmDelete(r: DownloadRecordInfo): void {
    this.deleteTarget = r
    this.deleteDialog?.open()
  }

  /** 清空所有任务（危险操作，二次确认） */
  private confirmClearAll(): void {
    toastUtil.showAlertDialog({
      title: $r('app.string.clear_all_tasks'),
      message: $r('app.string.clear_all_tasks_confirm'),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      buttons: [
        {
          value: $r('app.string.clear'),
          fontColor: Color.Red,
          action: (): void => {
            downloadVM.clearAll()
          }
        },
        {
          value: $r('app.string.cancel'),
          style: DialogButtonStyle.DEFAULT,
          action: (): void => {
          }
        }
      ]
    }, 'clearAllDownloads')
  }

  /** 切换分类 tab 模式（状态分类 ↔ 文件类型分类），持久化选择并回到「全部」 */
  private switchCategoryMode(): void {
    this.categoryMode = this.categoryMode === 'status' ? 'type' : 'status'
    this.category = 'all'
    preferenceUtil.put(AppConstants.KEY_DOWNLOAD_CATEGORY_MODE, this.categoryMode).catch((): void => {
    })
  }

  /** 标题栏「更多」按钮的下拉菜单 */
  private moreMenuItems(): ContextMenuItem[] {
    return [
      new ContextMenuItem($r('app.string.download_switch_category'), (): void => {
        this.switchCategoryMode()
      }, $r('sys.symbol.arrow_2_circlepath')),
      new ContextMenuItem($r('app.string.retry_all_failed'), (): void => {
        downloadVM.retryAllFailed()
      }, $r('sys.symbol.arrow_clockwise')),
      new ContextMenuItem($r('app.string.pause_all_tasks'), (): void => {
        downloadVM.pauseAll()
      }, $r('sys.symbol.pause')),
      new ContextMenuItem($r('app.string.resume_all_tasks'), (): void => {
        downloadVM.resumeAll()
      }, $r('sys.symbol.play')),
      new ContextMenuItem($r('app.string.clear_all_tasks'), (): void => {
        this.confirmClearAll()
      }, $r('sys.symbol.trash'), true)
    ]
  }

  @Builder
  actionButton(icon: Resource, action: () => void) {
    SymbolGlyph(icon)
      .fontSize(20)
      .fontColor([$r('sys.color.font_secondary')])
      .padding(8)
      .onClick(() => action())
  }

  /** 顶部搜索框：按文件名 / 下载地址过滤 */
  @Builder
  searchBar() {
    Row() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.magnifyingglass'))
          .fontSize(16)
          .fontColor([$r('sys.color.font_secondary')])
        TextInput({ placeholder: $r('app.string.download_search_hint'), text: this.searchText })
          .layoutWeight(1)
          .height(36)
          .fontSize(14)
          .padding(0)
          .backgroundColor(Color.Transparent)
          .onChange((v: string): void => {
            this.searchText = v
          })
        if (this.searchText !== '') {
          SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
            .fontSize(16)
            .fontColor([$r('sys.color.font_secondary')])
            .onClick(() => {
              this.searchText = ''
            })
        }
      }
      .layoutWeight(1)
      .height(40)
      .padding({ left: 12, right: 12 })
      .borderRadius(20)
      .backgroundColor($r('app.color.background_color'))
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
    .margin({ top: 8 })
  }

  /** 横向滚动分类 tab：全部 / 下载中 / 已暂停 / 已完成 / 已失败 */
  @Builder
  categoryTabs() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.categoryKeys, (key: string) => {
          Text(this.tabLabel(key))
            .fontSize(13)
            .fontColor(this.category === key ? Color.White : $r('sys.color.font_secondary'))
            .padding({ left: 14, right: 14, top: 6, bottom: 6 })
            .borderRadius(16)
            .backgroundColor(this.category === key
              ? QhState.currentThemeColor : $r('app.color.background_color'))
            .onClick(() => {
              this.category = key
            })
        }, (key: string) => key)
      }
      .padding({ left: 16, right: 16 })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .margin({ top: 8, bottom: 4 })
  }

  /** 长按菜单：其它应用打开 / 重命名 / 重新下载 / 复制下载链接 / 分享 / 删除 */
  @Builder
  recordMenuBuilder(r: DownloadRecordInfo) {
    Menu() {
      if (this.fileReady(r)) {
        MenuItem({
          content: $r('app.string.open_with'),
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_right_up_and_square'))
        })
          .contentFontColor($r('sys.color.font_primary'))
          .onClick(() => {
            this.openWithOtherApp(r)
          })
      }
      if (r.status !== 'downloading') {
        MenuItem({
          content: $r('app.string.download_menu_rename'),
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.square_and_pencil'))
        })
          .contentFontColor($r('sys.color.font_primary'))
          .onClick(() => {
            this.openRenameDialog(r)
          })
        MenuItem({
          content: $r('app.string.download_menu_redownload'),
          symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.arrow_clockwise'))
        })
          .contentFontColor($r('sys.color.font_primary'))
          .onClick(() => {
            downloadVM.redownload(r)
          })
      }
      MenuItem({
        content: $r('app.string.download_menu_copy_link'),
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.link'))
      })
        .contentFontColor($r('sys.color.font_primary'))
        .onClick(() => {
          this.copyDownloadLink(r)
        })
      MenuItem({
        content: $r('app.string.share'),
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.share'))
      })
        .contentFontColor($r('sys.color.font_primary'))
        .onClick(() => {
          this.shareRecord(r)
        })
      MenuItem({
        content: $r('app.string.delete'),
        symbolStartIcon: new SymbolGlyphModifier($r('sys.symbol.trash'))
      })
        .contentFontColor(Color.Red)
        .onClick(() => {
          this.confirmDelete(r)
        })
    }
    .backgroundColor($r('app.color.background_color'))
    .borderRadius(16)
  }

  /** 重命名弹窗内容：文件名输入框 */
  @Builder
  renameDialogContent() {
    TextInput({ text: this.renameInput })
      .height(44)
      .fontSize(15)
      .onChange((v: string): void => {
        this.renameInput = v
      })
  }

  /** 删除拦截弹窗内容：文件名 + 三个竖排按钮（删除任务及对应文件 / 仅删除任务 / 取消） */
  @Builder
  deleteDialogContent() {
    Column({ space: 8 }) {
      if (this.deleteTarget !== null) {
        Text(this.deleteTarget.fileName)
          .fontSize(13)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
          .textAlign(TextAlign.Center)
      }
      Button($r('app.string.download_delete_with_file'))
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontColor(Color.Red)
        .fontSize(16)
        .height(44)
        .width('100%')
        .onClick(() => {
          const target: DownloadRecordInfo | null = this.deleteTarget
          this.deleteDialog?.close()
          if (target !== null && target.id !== null) {
            downloadVM.deleteRecord(target.id, true)
          }
        })
      Button($r('app.string.download_delete_task_only'))
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontColor($r('sys.color.icon_emphasize'))
        .fontSize(16)
        .height(44)
        .width('100%')
        .onClick(() => {
          const target: DownloadRecordInfo | null = this.deleteTarget
          this.deleteDialog?.close()
          if (target !== null && target.id !== null) {
            downloadVM.deleteRecord(target.id, false)
          }
        })
      Button($r('app.string.cancel'))
        .buttonStyle(ButtonStyleMode.TEXTUAL)
        .fontColor($r('sys.color.font_secondary'))
        .fontSize(16)
        .height(44)
        .width('100%')
        .onClick(() => {
          this.deleteDialog?.close()
        })
    }
    .width('100%')
  }

  @Builder
  recordRow(r: DownloadRecordInfo) {
    Row({ space: 12 }) {
      SymbolGlyph(this.fileIcon(r.fileName))
        .fontSize(24)
        .fontColor([$r('sys.color.font_secondary')])
      Column({ space: 3 }) {
        Text(r.fileName)
          .fontSize(15)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('sys.color.font_primary'))
        if (r.status === 'downloading' || r.status === 'paused') {
          Row({ space: 8 }) {
            Progress({ value: Math.max(0, this.percentOf(r)), total: 100, type: ProgressType.Linear })
              .layoutWeight(1)
              .height(4)
              .color(r.status === 'downloading'
                ? QhState.currentThemeColor : this.statusColor(r.status))
              .backgroundColor($r('sys.color.comp_divider'))
            Text(this.progressLabel(r))
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
        }
        Text(this.sizeLabel(r))
          .fontSize(12)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Column({ space: 2 }) {
        if (r.status === 'downloading') {
          this.actionButton($r('sys.symbol.pause'), (): void => {
            downloadVM.pause(r)
          })
        } else if (r.status === 'paused') {
          this.actionButton($r('sys.symbol.play'), (): void => {
            downloadVM.retry(r)
          })
        } else if (r.status === 'failed') {
          this.actionButton($r('sys.symbol.arrow_clockwise'), (): void => {
            downloadVM.retry(r)
          })
        } else {
          Text(this.statusText(r.status))
            .fontSize(12)
            .fontColor(this.statusColor(r.status))
        }
        Text(this.formatTime(r.createTime))
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.background_color'))
    .borderRadius(16)
    .margin({ top: 6, bottom: 6 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      toastUtil.showToast({
        message: r.path
      })
    })
    .bindContextMenu(this.recordMenuBuilder(r), ResponseType.LongPress)
  }

  @Builder
  pageContent() {
    Column() {
      this.searchBar()
      this.categoryTabs()
      if (downloadVM.records.length === 0) {
        Column() {
          Text($r('app.string.empty_downloads'))
            .fontSize(14)
            .fontColor($r('sys.color.font_secondary'))
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.visibleRecords.length === 0) {
        Column() {
          Text($r('app.string.download_no_match'))
            .fontSize(14)
            .fontColor($r('sys.color.font_secondary'))
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List() {
          ForEach(this.visibleRecords, (r: DownloadRecordInfo) => {
            ListItem() {
              this.recordRow(r)
            }
          }, (r: DownloadRecordInfo) => r.id !== null ? `${r.id}` : r.url)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .padding({ left: 16, right: 16, top: 4, bottom: 8 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.background_color_accent'))
  }

  build() {
    NaviContainer({
      title: $r('app.string.downloads'),
      buttons: [
        new NaviBarButton({
          symbol: $r('sys.symbol.dot_grid_2x2'),
          menuItems: this.moreMenuItems()
        })
      ],
      content: (): void => {
        this.pageContent()
      },
      onReady: (ctx: NavDestinationContext): void => {
        this.pageStack = ctx.pathStack
      },
      onBackPressed: (): boolean => {
        return false
      }
    })
  }
}
