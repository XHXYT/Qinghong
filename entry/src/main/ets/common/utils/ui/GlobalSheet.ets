/**
 * 全局半模态（bindSheet）统一管理：
 * 唯一宿主挂载在 Index 根节点（永不卸载），任意页面/组件经
 * globalSheetVM.open(id, options) 弹出，内容以 WrappedBuilder 注册传入。
 *
 * 宿主侧约定（参照扩展 popup 已验证模式，见 Index.ets）：
 * - bindSheet isShow 必须由宿主本地 @Local 布尔驱动（VM 经 onVisibilityChanged 回调同步），
 *   VM 状态表达式/!! 双向绑定直驱对 sheet 开关不可靠（曾有打开即被关闭的闪屏问题）；
 * - bindSheet onDisappear 回调 globalSheetVM.onSheetDisappeared()（手势下滑/遮罩关闭同步）。
 *
 * 新增半模态内容三步：
 * 1. 定义内容 @Builder 并在宿主注册：globalSheetVM.register(SHEET_ID_X, wrapBuilder(XBuilder))
 * 2. 调用处：globalSheetVM.open(SHEET_ID_X, new GlobalSheetOptions(...))
 * 3. 关闭：globalSheetVM.close()（内容内部按钮）或手势下滑自动关闭
 */

/** 已注册的全局半模态内容 id：书签添加/编辑器 */
export const SHEET_ID_BOOKMARK_EDITOR: string = 'bookmark_editor'
/** 已注册的全局半模态内容 id：资源嗅探面板 */
export const SHEET_ID_SNIFF_PANEL: string = 'sniff_panel'
/** 已注册的全局半模态内容 id：扩展 popup 面板 */
export const SHEET_ID_EXT_POPUP: string = 'ext_popup'
/** 已注册的全局半模态内容 id：全局单选选择器（设置页共用） */
export const SHEET_ID_PICKER: string = 'picker'
/** 已注册的全局半模态内容 id：导入数据（Via 勾选/导入进度） */
export const SHEET_ID_IMPORT_DATA: string = 'import_data'

/** 全局半模态打开参数 */
export class GlobalSheetOptions {
  /** sheet 高度（vp 或百分比字符串） */
  height: Length = 560
  /** 展示形态：BOTTOM 底部半模态 | CENTER 居中 */
  preferType: SheetType = SheetType.BOTTOM
  /** 顶部拖拽条 */
  dragBar: boolean = true
  /** 右上角关闭按钮 */
  showClose: boolean = false
  /** 本次打开的关闭回调（手势或编程关闭，每次打开周期触发一次；可为 null） */
  onClosed: (() => void) | null = null
  /** sheet 背景色 */
  backgroundColor: ResourceColor = $r('sys.color.comp_background_primary')
  /** 系统自带标题（bindSheet title 选项，系统统一样式绘制于 dragBar 下方；undefined = 无标题） */
  title: SheetTitleOptions | undefined = undefined

  constructor(height: Length = 560, preferType: SheetType = SheetType.BOTTOM,
    dragBar: boolean = true, showClose: boolean = false, onClosed: (() => void) | null = null,
    backgroundColor: ResourceColor = $r('sys.color.comp_background_primary'),
    title: SheetTitleOptions | undefined = undefined) {
    this.height = height
    this.preferType = preferType
    this.dragBar = dragBar
    this.showClose = showClose
    this.onClosed = onClosed
    this.backgroundColor = backgroundColor
    this.title = title
  }
}

/**
 * 全局半模态视图模型：内容注册表 + 打开/关闭状态 + 宿主同步回调。
 * bindSheet 选项字段为 @Trace，宿主 build 读取后随状态变化自动重应用。
 */
@ObservedV2
export class GlobalSheetVM {
  /** 当前内容（打开时由注册表解析） */
  @Trace content: WrappedBuilder<[]> | null = null
  @Trace height: Length = 560
  @Trace preferType: SheetType = SheetType.BOTTOM
  @Trace dragBar: boolean = true
  @Trace showClose: boolean = false
  @Trace backgroundColor: ResourceColor = $r('sys.color.comp_background_primary')
  /** 系统自带标题（宿主 bindSheet title 经 @Trace 重应用；undefined = 无标题） */
  @Trace title: SheetTitleOptions | undefined = undefined
  /** 面板可见性真值（宿主经 onVisibilityChanged 同步到本地 @Local 驱动 bindSheet） */
  @Trace visible: boolean = false
  /** 宿主注册：驱动根节点 bindSheet isShow 的本地布尔 */
  onVisibilityChanged: ((open: boolean) => void) | null = null

  /** 内容注册表（宿主 aboutToAppear 注册，全局只增不减） */
  private builders: Map<string, WrappedBuilder<[]>> = new Map()
  /** 本次打开周期的关闭回调 */
  private onClosed: (() => void) | null = null
  /** 打开会话标记：true = 已 open 尚未走完关闭（onDisappear） */
  private sessionOpen: boolean = false

  /** 注册半模态内容（重复 id 覆盖） */
  register(id: string, builder: WrappedBuilder<[]>): void {
    this.builders.set(id, builder)
  }

  /** 打开全局半模态；id 未注册时忽略 */
  open(id: string, options: GlobalSheetOptions = new GlobalSheetOptions()): void {
    const builder: WrappedBuilder<[]> | undefined = this.builders.get(id)
    if (builder === undefined) {
      return
    }
    this.content = builder
    this.height = options.height
    this.preferType = options.preferType
    this.dragBar = options.dragBar
    this.showClose = options.showClose
    this.backgroundColor = options.backgroundColor
    this.title = options.title
    this.onClosed = options.onClosed
    this.sessionOpen = true
    this.setVisible(true)
  }

  /** 运行期更新 sheet 背景色（扩展 popup 页色探测等，宿主 bindSheet 经 @Trace 自动重应用） */
  setBackgroundColor(color: ResourceColor): void {
    this.backgroundColor = color
  }

  /** 编程关闭（内容内部按钮等）；关闭回调待宿主 onDisappear 后触发 */
  close(): void {
    this.setVisible(false)
  }

  /** 宿主 bindSheet onDisappear 回调：手势下滑/遮罩/编程关闭动画结束后同步状态并触发关闭回调 */
  onSheetDisappeared(): void {
    this.setVisible(false)
    if (this.sessionOpen) {
      this.sessionOpen = false
      const cb: (() => void) | null = this.onClosed
      this.onClosed = null
      if (cb !== null) {
        cb()
      }
    }
  }

  private setVisible(open: boolean): void {
    if (this.visible === open) {
      return
    }
    this.visible = open
    if (this.onVisibilityChanged !== null) {
      this.onVisibilityChanged(open)
    }
  }
}

export const globalSheetVM: GlobalSheetVM = new GlobalSheetVM()
