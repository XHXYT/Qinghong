export class AppConstants {

  /** 首选项键 */
  static readonly KEY_UI_SETTINGS: string = 'ui_settings'
  static readonly KEY_APP_SETTINGS: string = 'app_settings'
  static readonly KEY_WEBDAV_CONFIG: string = 'webdav_sync_config'

  /** 首选项文件名 */
  static readonly PREFERENCE_FILE: string = 'qinghong_preference'

  /** KV 存储 */
  static readonly KV_STORE_ID: string = 'qinghong'
  static readonly KV_KEY_SESSION: string = 'last_session'

  /** 广告拦截统计（首选项键） */
  static readonly KEY_AD_BLOCK_COUNT: string = 'ad_block_count'
  static readonly KEY_AD_BLOCK_BYTES: string = 'ad_block_bytes'

  /** 规则订阅（首选项键） */
  static readonly KEY_AD_BLOCK_SUBS: string = 'ad_block_subscriptions'
  static readonly KEY_AD_BLOCK_SUBS_INTERVAL: string = 'ad_block_subs_interval'
  static readonly KEY_AD_BLOCK_SUBS_AUTO_TIME: string = 'ad_block_subs_auto_time'

  /** 下载页分类 tab 模式（首选项键）：status 按状态 / type 按文件类型 */
  static readonly KEY_DOWNLOAD_CATEGORY_MODE: string = 'download_category_mode'

  /** 数据库 */
  static readonly DB_NAME: string = 'qinghong'

  /** 标签页上限 */
  static readonly MAX_TABS: number = 32

  /** 默认搜索引擎 */
  static readonly DEFAULT_ENGINE_ID: string = 'baidu'

  /** 会话保存防抖间隔(ms) */
  static readonly SESSION_SAVE_DEBOUNCE: number = 500

  /** 撤销关闭提示显示时长(ms) */
  static readonly UNDO_TIP_DURATION: number = 4000

  /** 标签窗口快照缩略宽度（px，超出时等比降采样控内存） */
  static readonly TAB_SNAPSHOT_WIDTH: number = 320

}
