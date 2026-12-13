import { bookmarkVM } from '../../viewmodel/BookmarkViewModel';
import { browserVM } from '../../viewmodel/BrowserViewModel';
import BookmarkInfo from '../../common/entity/BookmarkInfo';
import { QhState } from '../../entryability/AppState';
import { toastUtil } from '../../common/utils/ui/ToastUtils';
import { menuVM } from '../../viewmodel/MenuViewModel';
import { homeBg } from '../../common/utils/home/HomeBg';
import { appSettings } from '../../common/entity/SettingsModel';
import { faviconCache, FaviconCache } from '../../viewmodel/FaviconCache';
import { fileIo, fileUri } from '@kit.CoreFileKit';

/** 书签模式主页行：文件夹 / 书签统一模型 */
class HomeRow {
  readonly key: string
  readonly isFolder: boolean
  readonly folderPath: string
  readonly bookmark: BookmarkInfo | null

  constructor(key: string, isFolder: boolean, folderPath: string,
    bookmark: BookmarkInfo | null) {
    this.key = key
    this.isFolder = isFolder
    this.folderPath = folderPath
    this.bookmark = bookmark
  }
}

/**
 * 书签模式主页：主页态渲染书签列表（文件夹与书签交错，可逐级进入文件夹），
 * 背景沿用主页定制（背景图透明度/模糊 + 底色主题），文字按背景明暗自适应
 */
@ComponentV2
export struct HomeBookmarksView {
  /** 沉浸模式：主页背景由 Index 全屏背景层绘制（延伸至状态栏与底部栏），本组件不再自绘背景 */
  @Param immersive: boolean = false

  aboutToAppear(): void {
    bookmarkVM.loadAll()
      .then((): void => {
        this.prefetchFavicons()
      })
      .catch((): void => {
      })
  }

  /** 书签列表懒加载 favicon：无缓存的条目按书签 URL 补抓（成功后 version 自增刷新行图标） */
  private prefetchFavicons(): void {
    for (const b of bookmarkVM.bookmarks) {
      faviconCache.fetchAsync(b.url)
        .catch((): void => {
        })
    }
  }

  private displayName(path: string): string {
    const segs: string[] = path.split('/')
    return segs.length > 0 ? segs[segs.length - 1] : path
  }

  private findBookmarkById(id: number): BookmarkInfo | null {
    for (const b of bookmarkVM.bookmarks) {
      if (b.id === id) {
        return b
      }
    }
    return null
  }

  /** 当前层级统一行序（文件夹与书签交错，与书签页一致） */
  private levelRows(): HomeRow[] {
    const rows: HomeRow[] = []
    for (const key of menuVM.levelItemOrder(bookmarkVM.homeFolder)) {
      if (key.startsWith('f_')) {
        rows.push(new HomeRow(key, true, key.substring(2), null))
        continue
      }
      const id: number = Number(key.substring(2))
      const b: BookmarkInfo | null = this.findBookmarkById(id)
      if (b !== null) {
        rows.push(new HomeRow(key, false, '', b))
      }
    }
    return rows
  }

  /** 主页底色（与 HomepageView / HomeBgLayer 一致） */
  private bgColor(): ResourceColor {
    if (appSettings.home_bg_theme === 'dark') {
      return '#121212'
    }
    if (appSettings.home_bg_theme === 'light') {
      return '#F1F3F5'
    }
    return $r('app.color.background_color_accent')
  }

  /** 主文字色（暗背景浅色字，亮背景深色字） */
  private fgColor(): ResourceColor {
    return homeBg.dark ? '#E6E6E6' : '#1A1A1A'
  }

  /** 次级文字色 */
  private fgSecondary(): ResourceColor {
    return homeBg.dark ? '#99FFFFFF' : '#66000000'
  }

  private goUpFolder(): void {
    bookmarkVM.homeFolderBack()
  }

  private openBookmark(b: BookmarkInfo): void {
    browserVM.openUrl(b.url)
  }

  private showItemActions(b: BookmarkInfo): void {
    toastUtil.showAlertDialog({
      title: b.title,
      message: b.url,
      autoCancel: true,
      alignment: DialogAlignment.Bottom,
      buttons: [
        {
          value: $r('app.string.open'),
          action: (): void => {
            this.openBookmark(b)
          }
        },
        {
          value: b.isQuick ? $r('app.string.remove_quick') : $r('app.string.set_quick'),
          action: (): void => {
            bookmarkVM.setQuick(b.url, !b.isQuick)
          }
        },
        {
          value: $r('app.string.delete'),
          fontColor: Color.Red,
          action: (): void => {
            if (b.id !== null) {
              bookmarkVM.deleteBookmark(b.id)
            }
          }
        },
        {
          value: $r('app.string.cancel'),
          style: DialogButtonStyle.DEFAULT,
          action: (): void => {
          }
        }
      ]
    }, 'homeBookmarkActions')
  }

  @Builder
  folderHeader() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.chevron_left'))
        .fontSize(22)
        .fontColor([this.fgColor()])
      Text(this.displayName(bookmarkVM.homeFolder))
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.fgColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 12, right: 16, top: 10, bottom: 6 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.goUpFolder()
    })
  }

  @Builder
  folderRow(row: HomeRow) {
    Row({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.folder'))
        .fontSize(24)
        .fontColor([$r('sys.color.icon_emphasize')])
      Text(this.displayName(row.folderPath))
        .fontSize(15)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .fontColor(this.fgColor())
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(14)
        .fontColor([this.fgSecondary()])
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      bookmarkVM.homeFolder = row.folderPath
    })
  }

  /** 行头像：自定义图标 > 缓存 favicon > 首字母（与书签页一致） */
  @Builder
  avatar(b: BookmarkInfo) {
    if (b.icon !== '' && fileIo.accessSync(b.icon)) {
      Image(fileUri.getUriFromPath(b.icon))
        .width(36)
        .height(36)
        .borderRadius(18)
        .objectFit(ImageFit.Cover)
        .draggable(false)
    } else if (faviconCache.has(FaviconCache.hostOf(b.url))) {
      Image(fileUri.getUriFromPath(faviconCache.pathOf(FaviconCache.hostOf(b.url))))
        .width(36)
        .height(36)
        .borderRadius(18)
        .objectFit(ImageFit.Cover)
        .draggable(false)
    } else {
      Text(b.title.length > 0 ? b.title.substring(0, 1) : '?')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(Color.White)
        .width(36)
        .height(36)
        .textAlign(TextAlign.Center)
        .borderRadius(18)
        .backgroundColor(QhState.currentThemeColor)
    }
  }

  @Builder
  bookmarkRow(b: BookmarkInfo) {
    Row({ space: 12 }) {
      this.avatar(b)
      Column({ space: 3 }) {
        Text(b.title)
          .fontSize(15)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor(this.fgColor())
        Text(b.url)
          .fontSize(12)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor(this.fgSecondary())
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (b.isQuick) {
        SymbolGlyph($r('sys.symbol.house_fill'))
          .fontSize(16)
          .fontColor([this.fgSecondary()])
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.openBookmark(b)
    })
    .gesture(
      LongPressGesture({ repeat: false, duration: 400 })
        .onAction(() => {
          this.showItemActions(b)
        })
    )
  }

  build() {
    Stack() {
      // 背景图层：与原生主页一致（定制背景图 + 透明度/模糊），无图时仅底色；沉浸模式由全屏背景层绘制
      if (!this.immersive && appSettings.home_bg_image !== '' && fileIo.accessSync(appSettings.home_bg_image)) {
        Image(`file://${appSettings.home_bg_image}`)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .opacity(appSettings.home_bg_opacity / 100)
          .blur(appSettings.home_bg_blur > 0 ? appSettings.home_bg_blur : 0)
      }
      Column() {
        if (bookmarkVM.homeFolder !== '') {
          this.folderHeader()
        }
        if (this.levelRows().length === 0) {
          Column() {
            Text($r('app.string.empty_bookmarks'))
              .fontSize(14)
              .fontColor(this.fgSecondary())
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          List() {
            ForEach(this.levelRows(), (row: HomeRow) => {
              ListItem() {
                if (row.isFolder) {
                  this.folderRow(row)
                } else if (row.bookmark !== null) {
                  this.bookmarkRow(row.bookmark)
                }
              }
            }, (row: HomeRow) => row.key)
          }
          .width('100%')
          .layoutWeight(1)
          .divider({
            strokeWidth: 0.5,
            color: this.fgSecondary(),
            startMargin: 64,
            endMargin: 16
          })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.immersive ? Color.Transparent : this.bgColor())
  }
}
