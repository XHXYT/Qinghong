
import { Column } from "../utils/storage/database/decorator/Decorators";

/**
 * 智能防跟踪（ITP）拦截统计（隐私报告）：按被拦截跟踪域名聚合拦截次数与触发网站
 */
export default class ItpStatInfo {
  @Column({
    name: 'id',
    type: 'INTEGER',
    isPrimaryKey: true,
    autoIncrement: true
  })
  id: number | null = null;

  /**
   * 被拦截的跟踪域名（onIntelligentTrackingPreventionResult 的 trackerHost）
   */
  @Column({
    name: 'host',
    type: 'TEXT',
    notNull: true
  })
  host: string;

  /**
   * 跟踪者公司（tracker_db 匹配；未命中时取域名本身）
   */
  @Column({
    name: 'company',
    type: 'TEXT',
    notNull: true
  })
  company: string;

  /**
   * 类别：ads 广告投放 / analytics 统计分析 / track 跨站追踪 / social 社交插件 / fingerprint 指纹识别
   */
  @Column({
    name: 'category',
    type: 'TEXT',
    notNull: true
  })
  category: string;

  /**
   * 累计拦截次数
   */
  @Column({
    name: 'hits',
    type: 'INTEGER',
    notNull: true,
    defaultValue: '0'
  })
  hits: number;

  /**
   * 触发过的网站数（去重）
   */
  @Column({
    name: 'site_count',
    type: 'INTEGER',
    notNull: true,
    defaultValue: '0'
  })
  siteCount: number;

  /**
   * 触发过的网站列表（JSON 数组，上限 30 个）
   */
  @Column({
    name: 'sites',
    type: 'TEXT',
    notNull: true,
    defaultValue: ''
  })
  sites: string;

  /**
   * 最近一次拦截时间（毫秒时间戳）
   */
  @Column({
    name: 'last_seen',
    type: 'INTEGER',
    notNull: true,
    defaultValue: '0'
  })
  lastSeen: number;

  constructor(host: string = '', company: string = '', category: string = '') {
    this.host = host;
    this.company = company;
    this.category = category;
    this.hits = 0;
    this.siteCount = 0;
    this.sites = '[]';
    this.lastSeen = 0;
  }
}
