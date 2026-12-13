/**
 * Web 高级安全模式（WebviewController.enableAdvancedSecurityMode，HarmonyOS API 26+ 专属）：
 * OpenHarmony ArkWeb 无此接口，整体空实现；对应设置项已由 ApiCompat.advancedSecurityMode() 隐藏。
 * 后续系统提供对应能力再恢复实现。
 */
export class AdvancedSecurityUtils {

  /** 首个 Web 引擎就绪时调用（TabWeb onControllerAttached） */
  static onWebAttach(): void {
  }

  /** 应用高级安全配置（禁止/恢复 WebRTC 非代理 UDP） */
  static apply(): void {
  }
}
