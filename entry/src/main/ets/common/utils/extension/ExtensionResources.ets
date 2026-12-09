import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { createLogger } from '../app/Logger';

const logger = createLogger('ExtRes')

/**
 * 扩展资源主机：
 * 主 URL 形式为自定义协议 qinghong-extension://<extId>/<path>
 * （EntryAbility customizeSchemes 注册：standard+secure+CORS+fetch+CSP bypass，
 *   origin 语义对齐 chrome-extension://，IndexedDB/localStorage 可用，页面 CSP 不拦截扩展资源）；
 * https://<extId>.extension.qinghong.local/<path> 虚拟域与 chrome-extension:// 前缀
 * 同样拦截作兼容兜底。
 */
export const EXT_RES_HOST: string = 'extension.qinghong.local'

/** 扩展自定义协议名（customizeSchemes 注册） */
export const EXT_SCHEME: string = 'qinghong-extension'

/** 扩展自定义协议 URL 前缀 */
export const EXT_SCHEME_PREFIX: string = `${EXT_SCHEME}://`

/** MIME 映射项（textual = 文本类需显式编码） */
class ExtMimeEntry {
  readonly mime: string
  readonly textual: boolean

  constructor(mime: string, textual: boolean) {
    this.mime = mime
    this.textual = textual
  }
}

/**
 * 扩展资源服务：onInterceptRequest 拦截 qinghong-extension:// / chrome-extension:// 与虚拟域请求，
 * 从应用沙箱解包目录读取文件构造 WebResourceResponse
 */
export class ExtensionResources {
  private static readonly CRX_PREFIX: string = 'chrome-extension://'
  private static readonly VHOST_SUFFIX: string = `.${EXT_RES_HOST}`
  private static readonly VHOST_LEGACY_PREFIX: string = `https://${EXT_RES_HOST}/`
  /** 虚拟域直接回 WebResourceResponse，不受 runJavaScript 注入限制；AdGuard background.js 8.7MB */
  private static readonly MAX_FILE_BYTES: number = 64 * 1024 * 1024

  /* word.js 启动链路诊断 + 嵌套 worker -302 修复（ArkWeb 拦截层对 worker 内创建的 worker 主脚本请求
     不路由 onInterceptRequest，intercept_only 回落报 ERR_UNKNOWN_URL_SCHEME(-302)）：
     修复——prelude 包装 Worker 构造器，qinghong-extension 嵌套 worker 改经同步 XHR 取脚本文本、
     Blob + createObjectURL 转 blob: URL 创建（M114 PlzDedicatedWorker blob 主脚本走 blob_url_loader_factory，
     不经 CEF proxy factory，wsf.cc/blob token 链路已核对）；
     诊断——prelude 打点 fetch/instantiate/Worker/异常事件，postscript 包装工厂函数与 ready promise；
     __qhDiag 消息经 page 侧 QHWorker onmessage 过滤透出 hilog */
  private static readonly WASM_DIAG_PRELUDE: string = [
    '(function() {',
    '  function qhW(m) {',
    '    try { console.warn("[qh word] " + m); } catch (e) {}',
    '    try { if (self.__qhDiagPost) { self.__qhDiagPost(String(m)); } } catch (e) {}',
    '  }',
    '  self.__qhDiagLog = qhW;',
    '  if (typeof document !== "undefined" && document && document.currentScript) {',
    '    self.__qhDiagPost = function(m) { try { postMessage({ __qhDiag: 1, m: String(m) }); } catch (e) {} };',
    '  }',
    '  qhW("prelude SAB=" + (typeof SharedArrayBuffer) + " iso=" + String(self.crossOriginIsolated));',
    '  var qhFetch = self.fetch;',
    '  if (qhFetch) {',
    '    self.fetch = function() {',
    '      var u = String(arguments[0]);',
    '      qhW("fetch " + u);',
    '      return qhFetch.apply(self, arguments).then(function(r) {',
    '        qhW("fetch done " + u + " status=" + (r && r.status));',
    '        return r;',
    '      }, function(e) {',
    '        qhW("fetch fail " + u + " " + (e && e.message));',
    '        throw e;',
    '      });',
    '    };',
    '  }',
    '  var qhIS = WebAssembly.instantiateStreaming;',
    '  if (qhIS) {',
    '    WebAssembly.instantiateStreaming = function() {',
    '      qhW("instantiateStreaming enter");',
    '      return Promise.resolve(qhIS.apply(WebAssembly, arguments)).then(function(res) {',
    '        qhW("instantiateStreaming ok");',
    '        return res;',
    '      }, function(e) {',
    '        qhW("instantiateStreaming fail " + (e && e.message));',
    '        throw e;',
    '      });',
    '    };',
    '  }',
    '  var qhI = WebAssembly.instantiate;',
    '  WebAssembly.instantiate = function() {',
    '    qhW("instantiate enter");',
    '    return Promise.resolve(qhI.apply(WebAssembly, arguments)).then(function(res) {',
    '      qhW("instantiate ok");',
    '      return res;',
    '    }, function(e) {',
    '      qhW("instantiate fail " + (e && e.message));',
    '      throw e;',
    '    });',
    '  };',
    '  var qhWk = self.Worker;',
    '  if (qhWk) {',
    '    self.Worker = function(url, opts) {',
    '      var u = String(url);',
    '      qhW("worker create " + u);',
    '      var w = null;',
    '      if (u.indexOf("qinghong-extension:") === 0 && typeof XMLHttpRequest === "function") {',
    '        try {',
    '          var xhr = new XMLHttpRequest();',
    '          xhr.open("GET", u, false);',
    '          xhr.send(null);',
    '          var txt = xhr.responseText || "";',
    '          qhW("worker xhr " + u + " status=" + xhr.status + " len=" + txt.length);',
    '          if (txt.length > 0 && (xhr.status === 200 || xhr.status === 0)) {',
    '            var blobUrl = URL.createObjectURL(new Blob([txt], { type: "application/javascript" }));',
    '            qhW("worker blob " + blobUrl);',
    '            w = new qhWk(blobUrl, opts);',
    '          }',
    '        } catch (e) {',
    '          qhW("worker blob path failed " + (e && e.message));',
    '          w = null;',
    '        }',
    '      }',
    '      if (!w) {',
    '        w = new qhWk(u, opts);',
    '      }',
    '      w.addEventListener("error", function(ev) {',
    '        qhW("worker err " + (ev && ev.message) + " @ " + (ev && ev.filename) + ":" + (ev && ev.lineno));',
    '      });',
    '      return w;',
    '    };',
    '    self.Worker.prototype = qhWk.prototype;',
    '  }',
    '  self.addEventListener("error", function(ev) {',
    '    qhW("worker error event " + (ev && ev.message) + " @ " + (ev && ev.filename) + ":" + (ev && ev.lineno));',
    '  });',
    '  self.addEventListener("unhandledrejection", function(ev) {',
    '    var r = ev && ev.reason;',
    '    qhW("unhandledrejection " + (r && r.stack ? r.stack : String(r)));',
    '  });',
    '})();'
  ].join('\n')

  private static readonly WASM_DIAG_POSTSCRIPT: string = [
    ';(function() {',
    '  var qhW = self.__qhDiagLog;',
    '  if (!qhW) { return; }',
    '  qhW("word.js evaluated");',
    '  if (typeof officeSuiteWasmModuleReady !== "function") {',
    '    qhW("factory missing");',
    '    return;',
    '  }',
    '  var qhFactory = officeSuiteWasmModuleReady;',
    '  officeSuiteWasmModuleReady = function() {',
    '    qhW("factory called");',
    '    var ret;',
    '    try {',
    '      ret = qhFactory.apply(this, arguments);',
    '    } catch (e) {',
    '      qhW("factory threw " + (e && e.message));',
    '      throw e;',
    '    }',
    '    if (ret && typeof ret.then === "function") {',
    '      ret.then(function(m) { qhW("ready resolved"); },',
    '        function(e) { qhW("ready rejected " + (e && e.message)); });',
    '    } else {',
    '      qhW("factory ret non-thenable " + typeof ret);',
    '    }',
    '    return ret;',
    '  };',
    '})();'
  ].join('\n')

  private static readonly MIME: Record<string, ExtMimeEntry> = {
    'html': new ExtMimeEntry('text/html', true),
    'htm': new ExtMimeEntry('text/html', true),
    'css': new ExtMimeEntry('text/css', true),
    'js': new ExtMimeEntry('application/javascript', true),
    'mjs': new ExtMimeEntry('application/javascript', true),
    'json': new ExtMimeEntry('application/json', true),
    'txt': new ExtMimeEntry('text/plain', true),
    'xml': new ExtMimeEntry('application/xml', true),
    'csv': new ExtMimeEntry('text/csv', true),
    'map': new ExtMimeEntry('application/json', true),
    'png': new ExtMimeEntry('image/png', false),
    'jpg': new ExtMimeEntry('image/jpeg', false),
    'jpeg': new ExtMimeEntry('image/jpeg', false),
    'gif': new ExtMimeEntry('image/gif', false),
    'svg': new ExtMimeEntry('image/svg+xml', true),
    'webp': new ExtMimeEntry('image/webp', false),
    'ico': new ExtMimeEntry('image/x-icon', false),
    'bmp': new ExtMimeEntry('image/bmp', false),
    'woff': new ExtMimeEntry('font/woff', false),
    'woff2': new ExtMimeEntry('font/woff2', false),
    'ttf': new ExtMimeEntry('font/ttf', false),
    'otf': new ExtMimeEntry('font/otf', false),
    'eot': new ExtMimeEntry('application/vnd.ms-fontobject', false),
    'pdf': new ExtMimeEntry('application/pdf', false),
    'mp3': new ExtMimeEntry('audio/mpeg', false),
    'mp4': new ExtMimeEntry('video/mp4', false),
    'webm': new ExtMimeEntry('video/webm', false),
    'ogg': new ExtMimeEntry('audio/ogg', false),
    'oga': new ExtMimeEntry('audio/ogg', false),
    'opus': new ExtMimeEntry('audio/ogg', false),
    'wav': new ExtMimeEntry('audio/wav', false),
    'flac': new ExtMimeEntry('audio/flac', false),
    'avif': new ExtMimeEntry('image/avif', false),
    'webmanifest': new ExtMimeEntry('application/manifest+json', true),
    'xhtml': new ExtMimeEntry('application/xhtml+xml', true),
    'vtt': new ExtMimeEntry('text/vtt', true),
    'wasm': new ExtMimeEntry('application/wasm', false),
    // Office 文档（file_handlers 启动文件经 __qh_launch__ 虚拟路径回源）
    'doc': new ExtMimeEntry('application/msword', false),
    'docx': new ExtMimeEntry('application/vnd.openxmlformats-officedocument.wordprocessingml.document', false),
    'docm': new ExtMimeEntry('application/vnd.ms-word.document.macroEnabled.12', false),
    'dot': new ExtMimeEntry('application/msword', false),
    'dotx': new ExtMimeEntry('application/vnd.openxmlformats-officedocument.wordprocessingml.template', false),
    'dotm': new ExtMimeEntry('application/vnd.ms-word.template.macroEnabled.12', false),
    'xls': new ExtMimeEntry('application/vnd.ms-excel', false),
    'xlsx': new ExtMimeEntry('application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', false),
    'xlsm': new ExtMimeEntry('application/vnd.ms-excel.sheet.macroEnabled.12', false),
    'xlt': new ExtMimeEntry('application/vnd.ms-excel', false),
    'xltx': new ExtMimeEntry('application/vnd.openxmlformats-officedocument.spreadsheetml.template', false),
    'xltm': new ExtMimeEntry('application/vnd.ms-excel.template.macroEnabled.12', false),
    'ppt': new ExtMimeEntry('application/vnd.ms-powerpoint', false),
    'pptx': new ExtMimeEntry('application/vnd.openxmlformats-officedocument.presentationml.presentation', false),
    'pptm': new ExtMimeEntry('application/vnd.ms-powerpoint.presentation.macroEnabled.12', false),
    'pot': new ExtMimeEntry('application/vnd.ms-powerpoint', false),
    'potx': new ExtMimeEntry('application/vnd.openxmlformats-officedocument.presentationml.template', false),
    'potm': new ExtMimeEntry('application/vnd.ms-powerpoint.template.macroEnabled.12', false),
    'pps': new ExtMimeEntry('application/vnd.ms-powerpoint', false),
    'ppsx': new ExtMimeEntry('application/vnd.openxmlformats-officedocument.presentationml.slideshow', false)
  }

  /** background 宿主虚拟页路径（bg Web 主文档；无实体文件，respond 兜底合成最小 HTML，
   *  https 虚拟域 origin 使 IndexedDB/localStorage 可用——about:blank 的 opaque origin 下 IDB 被拒） */
  static readonly BG_PAGE_PATH: string = '__bg__.html'

  /** 文件启动虚拟路径前缀（file_handlers 外部文件 → 扩展处理页） */
  private static readonly LAUNCH_PREFIX: string = '__qh_launch__/'

  /** 扩展资源虚拟 URL（getURL / popup 主文档地址）：qinghong-extension://<extId>/<path> */
  static extUrl(extId: string, path: string): string {
    const clean: string = path.replace(/^\/+/, '')
    return `${EXT_SCHEME_PREFIX}${extId}/${clean}`
  }

  /** 请求是否指向扩展资源（onInterceptRequest 首行守卫，须轻量：仅前缀/包含判断） */
  static isExtRequest(url: string): boolean {
    return url.startsWith(EXT_SCHEME_PREFIX)
      || url.startsWith(ExtensionResources.CRX_PREFIX)
      || url.includes(`${ExtensionResources.VHOST_SUFFIX}/`)
      || url.startsWith(ExtensionResources.VHOST_LEGACY_PREFIX)
  }

  /**
   * 构造拦截响应：解析 extId/path → 读沙箱文件 → WebResourceResponse；
   * 非扩展请求返回 null（按原方式加载）；文件缺失/非法路径返回 404 响应
   * @param url 请求 URL（<extId>.<host>/<path> 子域虚拟域 / chrome-extension:// / 旧路径格式）
   * @param extRootDir 扩展解包根目录（<filesDir>/extensions）
   */
  static respond(url: string, extRootDir: string): WebResourceResponse | null {
    if (url.startsWith(EXT_SCHEME_PREFIX)) {
      return ExtensionResources.respondRest(url.substring(EXT_SCHEME_PREFIX.length), extRootDir)
    }
    if (url.startsWith(ExtensionResources.CRX_PREFIX)) {
      return ExtensionResources.respondRest(url.substring(ExtensionResources.CRX_PREFIX.length), extRootDir)
    }
    if (!url.startsWith('https://')) {
      return null
    }
    const noScheme: string = url.substring('https://'.length)
    const slash: number = noScheme.indexOf('/')
    const authority: string = slash < 0 ? noScheme : noScheme.substring(0, slash)
    const restPath: string = slash < 0 ? '' : noScheme.substring(slash + 1)
    // 子域虚拟主机（现网格式）：<extId>.<host>/<path>，每扩展独立 origin
    if (authority.endsWith(ExtensionResources.VHOST_SUFFIX)) {
      const extId: string = authority.substring(0, authority.length - ExtensionResources.VHOST_SUFFIX.length)
      if (!/^[a-p0-9]{32}$/.test(extId)) {
        return null
      }
      return ExtensionResources.respondRest(`${extId}/${restPath}`, extRootDir)
    }
    // 旧路径格式：<host>/<extId>/<path>
    if (authority === EXT_RES_HOST) {
      return ExtensionResources.respondRest(restPath, extRootDir)
    }
    return null
  }

  /** 本会话内已服务过 qhLaunch 启动页的扩展 id（require-corp 页面的 iframe 子帧需同策略 COEP 头） */
  private static launchExtIds: Set<string> = new Set<string>()

  /* Office messageBus 修复：mainApp.js 与 mainQOWT.js 两 bundle 的 messageBusImpl
     handleIncomingMessage_ 把客户端消息（qoMessageBus=true，如 openFile、featureOverrides）
     硬编码限定为三个 chrome-extension: 官方扩展 origin；qinghong-extension: origin 不在列，
     消息被静默丢弃（qoConnectionRequest 等握手为纯字符串消息不查 origin 故握手能通，
     但 openFile 永不进入 qowt listen 回调 → qo_app 渲染容器恒空）。
     重写为 qinghong-extension: 前缀判定；字节预检（BUS_ORIGIN_NEEDLE）避免无关 JS 全量解码 */
  private static readonly BUS_ORIGIN_NEEDLE: string = 'chrome-extension://gbkeegbaiigmenfmjfclcdgdpimamgkj'
  private static readonly BUS_ORIGIN_RE: RegExp = new RegExp(
    '\\("chrome-extension://gbkeegbaiigmenfmjfclcdgdpimamgkj"===(\\w+)\\.origin' +
    '\\|\\|"chrome-extension://bpmcpldpdmajfigpchkicefoigmkfalc"===(\\w+)\\.origin' +
    '\\|\\|"chrome-extension://ehibbfinohgbchlgdbfpikodjaojhccn"===(\\w+)\\.origin\\)', 'g')

  /** rest（<extId>/<path>）→ 读沙箱文件 → WebResourceResponse */
  private static respondRest(rest: string, extRootDir: string): WebResourceResponse | null {
    const slash: number = rest.indexOf('/')
    if (slash <= 0) {
      return null
    }
    const extId: string = rest.substring(0, slash)
    const rawPath: string = rest.substring(slash + 1)
    // 文件启动处理页（URL 带 qhLaunch 查询参数）才注入跨域隔离头，其余扩展页不受 COEP 约束
    const isLaunchPage: boolean = rawPath.indexOf('qhLaunch=') >= 0
    if (isLaunchPage) {
      ExtensionResources.launchExtIds.add(extId)
    }
    let path: string = rawPath.split('?')[0].split('#')[0]
    if (!/^[a-p0-9]{32}$/.test(extId)) {
      return null
    }
    if (path === '') {
      path = 'index.html'
    }
    // 路径清洗：禁目录穿越
    if (path.includes('..') || path.includes('\\') || path.startsWith('/')) {
      return ExtensionResources.errorResponse(404, 'Not Found')
    }
    // 文件启动虚拟路径：__qh_launch__/<token>/<文件名> → <filesDir>/launch/<token>/<文件名>
    // （先于 MIME 白名单：启动文件类型由 respondLaunch 自行判定）
    if (path.startsWith(ExtensionResources.LAUNCH_PREFIX)) {
      return ExtensionResources.respondLaunch(path, extRootDir)
    }
    const entry: ExtMimeEntry | undefined = ExtensionResources.mimeOf(path)
    if (entry === undefined) {
      return ExtensionResources.errorResponse(403, 'Forbidden')
    }
    const data: ArrayBuffer | null = ExtensionResources.readFile(`${extRootDir}/${extId}/${path}`)
    if (data === null) {
      if (path === ExtensionResources.BG_PAGE_PATH) {
        return ExtensionResources.bgPageResponse()
      }
      return ExtensionResources.errorResponse(404, 'Not Found')
    }
    const response = new WebResourceResponse()
    response.setResponseCode(200)
    response.setReasonMessage('OK')
    response.setResponseMimeType(entry.mime)
    if (entry.textual) {
      response.setResponseEncoding('utf-8')
    }
    response.setResponseHeader(ExtensionResources.corsHeaders())
    if (entry.mime === 'text/html') {
      const headers: Array<Header> = ExtensionResources.corsHeaders()
      if (isLaunchPage) {
        /* 跨域隔离头：word.js 为 pthread 线程版 wasm（shared WebAssembly.Memory 强校验
           SharedArrayBuffer），真实 Chrome 中 chrome-extension: 特权 scheme 免隔离门禁，
           自定义 scheme 须以 COOP/COEP 开启 crossOriginIsolated，否则 SAB undefined 报错 */
        headers.push({ headerKey: 'Cross-Origin-Opener-Policy', headerValue: 'same-origin' })
      }
      /* require-corp 启动页 iframe 的子帧 HTML（如 Office qowt.html）必须同为 require-corp：
         CheckResponseAdherenceToCoep 对 require-corp 父帧 + 无 COEP 头子帧报
         ERR_BLOCKED_BY_RESPONSE(-27)，子帧只渲染 arkweb-error 错误页（mainFrame:0）；
         本扩展全部响应已带 CORP cross-origin，require-corp 门禁自洽 */
      if (isLaunchPage || ExtensionResources.launchExtIds.has(extId)) {
        headers.push({ headerKey: 'Cross-Origin-Embedder-Policy', headerValue: 'require-corp' })
      }
      response.setResponseHeader(headers)
      let html: string = ExtensionResources.decodeUtf8(data)
      if (html !== '' && !/<meta[^>]{0,300}viewport/i.test(html)) {
        html = ExtensionResources.patchViewport(html)
      }
      if (html !== '') {
        response.setResponseData(html)
        return response
      }
    } else if (entry.mime.indexOf('javascript') >= 0) {
      /* COI 页面创建的 worker（M114 DedicatedWorkerHost::CheckCrossOriginEmbedderPolicy）：
         worker 自身 COEP 从其脚本响应头解析，缺头即 unsafe-none → 检查失败 →
         响应 200 送达后 worker 以无消息 error 事件失败（脚本不求值）。
         worker 脚本（含嵌套 pthread worker）响应必须带 COEP 头 */
      const headers: Array<Header> = ExtensionResources.corsHeaders()
      headers.push({ headerKey: 'Cross-Origin-Embedder-Policy', headerValue: 'require-corp' })
      response.setResponseHeader(headers)
      /* Office wasm 工厂脚本（path 无前导斜杠，如 wasm/word.js）：首尾注入启动链路诊断探针
         （详见 WASM_DIAG_PRELUDE 注释）；postscript 对非 Emscripten 工厂脚本有 typeof 守卫，误注入无害 */
      if (path.startsWith('wasm/') && path.endsWith('.js')) {
        response.setResponseData(ExtensionResources.WASM_DIAG_PRELUDE +
          ExtensionResources.decodeUtf8(data) + ExtensionResources.WASM_DIAG_POSTSCRIPT)
        return response
      }
      if (ExtensionResources.containsAsciiBytes(data, ExtensionResources.BUS_ORIGIN_NEEDLE)) {
        response.setResponseData(ExtensionResources.decodeUtf8(data)
          .replace(ExtensionResources.BUS_ORIGIN_RE, '(-1!==$1.origin.indexOf("qinghong-extension://"))'))
        return response
      }
    }
    response.setResponseData(data)
    return response
  }

  /** 字节级 ASCII 子串预检（避免无关 JS 响应全量解码） */
  private static containsAsciiBytes(data: ArrayBuffer, needle: string): boolean {
    const bytes: Uint8Array = new Uint8Array(data)
    const len: number = needle.length
    const limit: number = bytes.length - len
    if (limit < 0) {
      return false
    }
    const first: number = needle.charCodeAt(0)
    for (let i = 0; i <= limit; i++) {
      if (bytes[i] !== first) {
        continue
      }
      let matched: boolean = true
      for (let j = 1; j < len; j++) {
        if (bytes[i + j] !== needle.charCodeAt(j)) {
          matched = false
          break
        }
      }
      if (matched) {
        return true
      }
    }
    return false
  }

  /** html 缺 viewport meta 时补齐（扩展页多为桌面布局，980px 默认视口下手机端左右大留白） */
  private static patchViewport(html: string): string {
    const meta: string = '<meta name="viewport" content="width=device-width, initial-scale=1.0">'
    const headStart: number = html.search(/<head[^>]*>/i)
    if (headStart >= 0) {
      const headTagEnd: number = html.indexOf('>', headStart)
      if (headTagEnd >= 0) {
        const at: number = headTagEnd + 1
        return html.substring(0, at) + meta + html.substring(at)
      }
    }
    return meta + html
  }

  /**
   * 文件启动虚拟路径响应：__qh_launch__/<token>/<文件名>
   * launch 目录与 extensions 同级（<filesDir>/launch），token 为会话内自增序号
   */
  private static respondLaunch(path: string, extRootDir: string): WebResourceResponse | null {
    const rest: string = path.substring(ExtensionResources.LAUNCH_PREFIX.length)
    const slash: number = rest.indexOf('/')
    if (slash <= 0) {
      return ExtensionResources.errorResponse(404, 'Not Found')
    }
    const token: string = rest.substring(0, slash)
    let fileName: string = rest.substring(slash + 1)
    // token 仅数字（目录穿越/路径注入防护，'..' 已被上游清洗拒绝）
    if (!/^[0-9]{1,20}$/.test(token) || fileName === '' || fileName.includes('\\') || fileName.includes('/')) {
      return ExtensionResources.errorResponse(404, 'Not Found')
    }
    /* URL 中文件名保持百分号编码（fetch encodeURIComponent），磁盘为解码后原名，
       须解码匹配；解码后再校验穿越（编码态 %2E%2E 可绕过上游 '..' 检查） */
    if (fileName.indexOf('%') >= 0) {
      try {
        const decoded: string = decodeURIComponent(fileName)
        if (decoded !== fileName) {
          fileName = decoded
        }
      } catch (e) {
        /* 非法转义保留原样 */
      }
    }
    if (fileName.includes('..') || fileName === '') {
      return ExtensionResources.errorResponse(404, 'Not Found')
    }
    const root: string = extRootDir.endsWith('/extensions')
      ? extRootDir.substring(0, extRootDir.length - '/extensions'.length)
      : extRootDir
    const data: ArrayBuffer | null = ExtensionResources.readFile(`${root}/launch/${token}/${fileName}`)
    if (data === null) {
      return ExtensionResources.errorResponse(404, 'Not Found')
    }
    const entry: ExtMimeEntry | undefined = ExtensionResources.mimeOf(fileName)
    const response = new WebResourceResponse()
    response.setResponseCode(200)
    response.setReasonMessage('OK')
    response.setResponseMimeType(entry !== undefined ? entry.mime : 'application/octet-stream')
    response.setResponseHeader(ExtensionResources.corsHeaders())
    response.setResponseData(data)
    return response
  }

  private static decodeUtf8(data: ArrayBuffer): string {
    try {
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8')
      return decoder.decodeToString(new Uint8Array(data))
    } catch (e) {
      logger.warn(`decodeUtf8: ${e}`)
      return ''
    }
  }

  /** bg 宿主虚拟页兜底响应（无实体文件）：返回最小 HTML，建立 https origin 供 IDB/localStorage 使用 */
  private static bgPageResponse(): WebResourceResponse {
    const response = new WebResourceResponse()
    response.setResponseCode(200)
    response.setReasonMessage('OK')
    response.setResponseMimeType('text/html')
    response.setResponseEncoding('utf-8')
    response.setResponseHeader(ExtensionResources.corsHeaders())
    response.setResponseData('<!DOCTYPE html><html><head><meta charset="utf-8"><title>bg</title></head><body></body></html>')
    return response
  }

  private static errorResponse(code: number, reason: string): WebResourceResponse {
    const response = new WebResourceResponse()
    response.setResponseCode(code)
    response.setReasonMessage(reason)
    response.setResponseMimeType('text/plain')
    response.setResponseEncoding('utf-8')
    response.setResponseHeader(ExtensionResources.corsHeaders())
    response.setResponseData('')
    return response
  }

  /** 跨源头：扩展资源被页面脚本 fetch/getURL 引用时放行（bg 宿主 origin 为 null，
      fetch 带 content-type 触发预检，须放行请求头，真机实证 filters_i18n.json 预检被拒） */
  private static corsHeaders(): Array<Header> {
    return [
      { headerKey: 'Access-Control-Allow-Origin', headerValue: '*' },
      { headerKey: 'Access-Control-Allow-Methods', headerValue: 'GET, HEAD, OPTIONS' },
      { headerKey: 'Access-Control-Allow-Headers', headerValue: '*' },
      /* COEP require-corp 下 worker 脚本等 no-cors 子资源须过 CORP 门禁（无 CORP 头即拒，
         拒绝形态：响应 200 送达后 worker 以无消息 error 事件失败，脚本不求值）；
         显式 cross-origin 放开任意源嵌入 */
      { headerKey: 'Cross-Origin-Resource-Policy', headerValue: 'cross-origin' }
    ]
  }

  private static mimeOf(path: string): ExtMimeEntry | undefined {
    const dot: number = path.lastIndexOf('.')
    const ext: string = dot < 0 ? '' : path.substring(dot + 1).toLowerCase()
    return ExtensionResources.MIME[ext]
  }

  /** 同步读文件（缺失/超限返回 null） */
  private static readFile(path: string): ArrayBuffer | null {
    try {
      if (!fileIo.accessSync(path)) {
        return null
      }
      const src: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY)
      try {
        const stat: fileIo.Stat = fileIo.statSync(src.fd)
        if (stat.size <= 0 || stat.size > ExtensionResources.MAX_FILE_BYTES) {
          return null
        }
        const buf: ArrayBuffer = new ArrayBuffer(stat.size)
        fileIo.readSync(src.fd, buf)
        return buf
      } finally {
        fileIo.closeSync(src)
      }
    } catch (e) {
      logger.warn(`readFile ${path}: ${e}`)
      return null
    }
  }
}
