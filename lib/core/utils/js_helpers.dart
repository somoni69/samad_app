import 'dart:convert';

import '../config/app_config.dart';

/// Builds minimal, origin-scoped JavaScript snippets injected into Samad pages.
abstract final class JsHelpers {
  static const int blobChunkSize = 262144; // 256 KB per bridge message

  /// Installs the Samad WebView bridge ONLY on allowed first-party origins.
  ///
  /// Capabilities:
  /// - Syncs `document.documentElement.dataset.theme` (`light` / `dark` / `system`).
  /// - Tracks scroll position, open modals/drawers, `/crm/twin`, and nested
  ///   scrollers (`.chess-scroll`, `canvas`, `.board-grid`) to gate pull-to-refresh.
  /// - Captures same-origin `blob:` downloads (`<a download>` and `window.open`)
  ///   used by Samad's CSV exports, DOCX reconciliation acts, PDFs, and scans.
  /// - Proxies `window.open("", "_blank")` used by `open-print.ts` so PDF blob
  ///   redirects download cleanly and `print()` emits a bridge notice.
  static String buildBridgeScript(AppConfig config) {
    final allowedOriginsJson = jsonEncode(config.allowedOrigins.toList());
    const maxBlobBytes = AppConfig.maxBlobDownloadBytes;
    const channelName = AppConfig.jsBridgeChannelName;

    return '''
(function() {
  'use strict';
  if (window.__samadNativeBridgeInstalled) {
    if (typeof window.__samadEmitState === 'function') {
      window.__samadEmitState();
    }
    return;
  }

  var allowedOrigins = $allowedOriginsJson;
  var currentOrigin = (window.location && window.location.origin) ? String(window.location.origin).toLowerCase() : '';
  var originAllowed = false;
  for (var i = 0; i < allowedOrigins.length; i++) {
    if (String(allowedOrigins[i]).toLowerCase() === currentOrigin) {
      originAllowed = true;
      break;
    }
  }
  if (!originAllowed) {
    return;
  }

  window.__samadNativeBridgeInstalled = true;

  function post(payload) {
    try {
      var bridge = window.$channelName;
      if (bridge && typeof bridge.postMessage === 'function') {
        bridge.postMessage(JSON.stringify(payload));
      }
    } catch (_) {}
  }

  // --- Theme sync (localStorage["samad-theme"] / data-theme) ---
  var lastTheme = null;
  function readTheme() {
    var attr = document.documentElement ? document.documentElement.getAttribute('data-theme') : null;
    if (attr === 'light' || attr === 'dark') {
      return attr;
    }
    return 'system';
  }
  function emitTheme() {
    var theme = readTheme();
    if (theme !== lastTheme) {
      lastTheme = theme;
      post({ type: 'themeChanged', theme: theme });
    }
  }

  // --- Smart Pull-to-Refresh guard ---
  var lastPtrEnabled = null;
  var touchBlocked = false;
  var ptrTimer = null;

  function isNestedScrollBlocked(target) {
    var node = target;
    while (node && node !== document.body && node !== document.documentElement) {
      if (node.nodeType === 1) {
        var tag = node.tagName ? node.tagName.toLowerCase() : '';
        if (tag === 'canvas') return true;
        if (node.matches && node.matches('.chess-scroll, .board-grid, [aria-modal="true"], [role="dialog"], .erp-sidebar[data-open="true"]')) {
          return true;
        }
        if (node.scrollTop > 0) {
          var style = window.getComputedStyle(node);
          if (style && (style.overflowY === 'auto' || style.overflowY === 'scroll')) {
            return true;
          }
        }
        if (node.scrollWidth > node.clientWidth + 1) {
          var hStyle = window.getComputedStyle(node);
          if (hStyle && (hStyle.overflowX === 'auto' || hStyle.overflowX === 'scroll')) {
            return true;
          }
        }
      }
      node = node.parentNode;
    }
    return false;
  }

  function computeCanPullToRefresh() {
    if (touchBlocked) return false;
    var path = (window.location && window.location.pathname) ? window.location.pathname.toLowerCase() : '';
    if (path === '/crm/twin' || path.indexOf('/crm/twin/') === 0) return false;
    var scrollY = window.scrollY || (document.documentElement ? document.documentElement.scrollTop : 0) || (document.body ? document.body.scrollTop : 0) || 0;
    if (scrollY > 2) return false;
    if (document.querySelector('[aria-modal="true"]')) return false;
    if (document.querySelector('.erp-sidebar[data-open="true"]')) return false;
    return true;
  }

  function emitPtr() {
    var enabled = computeCanPullToRefresh();
    if (enabled !== lastPtrEnabled) {
      lastPtrEnabled = enabled;
      post({ type: 'ptrState', enabled: enabled });
    }
  }

  function scheduleEmitPtr() {
    if (ptrTimer !== null) return;
    ptrTimer = window.setTimeout(function() {
      ptrTimer = null;
      emitPtr();
    }, 60);
  }

  window.__samadCanPullToRefresh = computeCanPullToRefresh;
  window.__samadEmitState = function() {
    lastTheme = null;
    lastPtrEnabled = null;
    emitTheme();
    emitPtr();
  };

  window.addEventListener('scroll', scheduleEmitPtr, { passive: true });
  document.addEventListener('touchstart', function(e) {
    touchBlocked = isNestedScrollBlocked(e.target);
    emitPtr();
  }, { passive: true, capture: true });
  document.addEventListener('touchend', function() {
    touchBlocked = false;
    scheduleEmitPtr();
  }, { passive: true, capture: true });
  document.addEventListener('touchcancel', function() {
    touchBlocked = false;
    scheduleEmitPtr();
  }, { passive: true, capture: true });

  if (typeof MutationObserver === 'function' && document.documentElement) {
    var observer = new MutationObserver(function(mutations) {
      for (var m = 0; m < mutations.length; m++) {
        if (mutations[m].type === 'attributes' && mutations[m].attributeName === 'data-theme') {
          emitTheme();
        }
      }
      scheduleEmitPtr();
    });
    observer.observe(document.documentElement, {
      attributes: true,
      attributeFilter: ['data-theme', 'data-open', 'aria-modal'],
      childList: true,
      subtree: true
    });
  }

  // --- Bounded Blob registry so sync revokeObjectURL() never drops data ---
  var blobMap = new Map();
  var maxEntries = 16;
  var transferSeq = 0;

  function pruneBlobs() {
    var now = Date.now();
    blobMap.forEach(function(entry, key) {
      if (now - entry.ts > 60000) {
        blobMap.delete(key);
      }
    });
    while (blobMap.size > maxEntries) {
      var oldest = blobMap.keys().next().value;
      if (oldest === undefined) break;
      blobMap.delete(oldest);
    }
  }

  var origCreateObjectURL = URL.createObjectURL.bind(URL);
  var origRevokeObjectURL = URL.revokeObjectURL.bind(URL);

  URL.createObjectURL = function(obj) {
    var url = origCreateObjectURL(obj);
    try {
      if (obj instanceof Blob && obj.size <= $maxBlobBytes) {
        pruneBlobs();
        blobMap.set(url, { blob: obj, ts: Date.now() });
      }
    } catch (_) {}
    return url;
  };

  URL.revokeObjectURL = function(url) {
    window.setTimeout(function() {
      try {
        origRevokeObjectURL(url);
      } catch (_) {}
    }, 10000);
  };

  function inferExtension(mime) {
    var m = (mime || '').toLowerCase();
    if (m.indexOf('pdf') !== -1) return 'pdf';
    if (m.indexOf('wordprocessingml') !== -1) return 'docx';
    if (m.indexOf('spreadsheetml') !== -1) return 'xlsx';
    if (m.indexOf('csv') !== -1) return 'csv';
    if (m.indexOf('png') !== -1) return 'png';
    if (m.indexOf('jpeg') !== -1 || m.indexOf('jpg') !== -1) return 'jpg';
    if (m.indexOf('webp') !== -1) return 'webp';
    return 'bin';
  }

  function sendBlob(blob, fileName) {
    if (!blob || !(blob instanceof Blob)) {
      post({ type: 'downloadBlobError', message: 'Не удалось прочитать файл.' });
      return;
    }
    if (blob.size > $maxBlobBytes) {
      post({ type: 'downloadBlobError', message: 'Файл слишком большой для сохранения (лимит 20 МБ).' });
      return;
    }
    var mime = blob.type || 'application/octet-stream';
    var name = (fileName && String(fileName).trim()) ? String(fileName).trim() : ('samad-document.' + inferExtension(mime));
    var id = 'b_' + (++transferSeq) + '_' + Date.now();
    var reader = new FileReader();
    reader.onerror = function() {
      post({ type: 'downloadBlobError', id: id, message: 'Ошибка чтения файла.' });
    };
    reader.onloadend = function() {
      try {
        var result = typeof reader.result === 'string' ? reader.result : '';
        var comma = result.indexOf(',');
        if (comma < 0) {
          post({ type: 'downloadBlobError', id: id, message: 'Некорректные данные файла.' });
          return;
        }
        var base64 = result.slice(comma + 1);
        var chunkSize = $blobChunkSize;
        post({
          type: 'downloadBlobStart',
          id: id,
          fileName: name,
          mimeType: mime,
          totalLength: base64.length
        });
        for (var offset = 0; offset < base64.length; offset += chunkSize) {
          post({
            type: 'downloadBlobChunk',
            id: id,
            data: base64.slice(offset, offset + chunkSize)
          });
        }
        post({ type: 'downloadBlobFinish', id: id });
      } catch (_) {
        post({ type: 'downloadBlobError', id: id, message: 'Не удалось передать файл.' });
      }
    };
    reader.readAsDataURL(blob);
  }

  function handleBlobUrl(blobUrl, fileName) {
    var entry = blobMap.get(blobUrl);
    if (entry && entry.blob) {
      sendBlob(entry.blob, fileName);
      return true;
    }
    if (typeof fetch === 'function') {
      fetch(blobUrl).then(function(res) {
        return res.blob();
      }).then(function(blob) {
        sendBlob(blob, fileName);
      }).catch(function() {
        post({ type: 'downloadBlobError', message: 'Не удалось загрузить временный файл.' });
      });
      return true;
    }
    return false;
  }

  // Intercept programmatic <a download href="blob:..."> clicks
  var origAnchorClick = HTMLAnchorElement.prototype.click;
  HTMLAnchorElement.prototype.click = function() {
    try {
      var href = this.getAttribute('href') || this.href || '';
      if (href && href.indexOf('blob:') === 0) {
        var dlName = this.getAttribute('download') || '';
        handleBlobUrl(href, dlName);
        return;
      }
    } catch (_) {}
    return origAnchorClick.apply(this, arguments);
  };

  // Intercept user taps on <a href="blob:..."> links
  document.addEventListener('click', function(e) {
    var el = e.target;
    while (el && el !== document) {
      if (el.tagName && el.tagName.toLowerCase() === 'a') {
        var href = el.getAttribute('href') || '';
        if (href.indexOf('blob:') === 0) {
          e.preventDefault();
          e.stopPropagation();
          handleBlobUrl(href, el.getAttribute('download') || '');
        }
        return;
      }
      el = el.parentNode;
    }
  }, true);

  // Intercept window.print()
  window.print = function() {
    post({ type: 'print' });
  };

  // Intercept window.open() (used by open-print.ts, payables-screen.tsx, scans)
  function routePopupUrl(raw) {
    if (!raw) return;
    var str = String(raw).trim();
    if (!str || str === 'about:blank') return;
    if (str.indexOf('blob:') === 0) {
      handleBlobUrl(str, '');
      return;
    }
    try {
      var resolved = new URL(str, window.location.href).href;
      post({ type: 'openUrl', url: resolved });
    } catch (_) {}
  }

  function extractHtmlTitle(html, fallbackTitle) {
    if (fallbackTitle && String(fallbackTitle).trim()) {
      return String(fallbackTitle).trim();
    }
    var match = String(html || '').match(/<title[^>]*>([\\s\\S]*?)<\\/title>/i);
    if (!match || !match[1]) return '';
    return match[1].replace(/\\s+/g, ' ').trim();
  }

  function sanitizePrintHtml(html) {
    var result = String(html || '');
    var paired = /<(script|iframe|object|applet)\\b[^>]*>[\\s\\S]*?<\\/\\1\\s*>/gi;
    var standalone = /<\\/?(script|iframe|object|embed|applet|base)\\b[^>]*>/gi;
    var unclosed = /<(script|iframe|object|applet)\\b[\\s\\S]*\$/gi;
    var metaEquiv = /<meta\\b[^>]*\\bhttp-equiv\\b[^>]*>/gi;
    for (var pass = 0; pass < 3; pass++) {
      var next = result
        .replace(paired, '')
        .replace(unclosed, '')
        .replace(standalone, '')
        .replace(metaEquiv, '');
      if (next === result) break;
      result = next;
    }
    result = result.replace(/\\s+on[a-z0-9_-]+\\s*=\\s*(?:"[^"]*"|'[^']*'|[^\\s"'=<>`]+)/gi, '');
    result = result.replace(/(\\b(?:href|src|action|formaction|xlink:href)\\s*=\\s*)(?:"\\s*(?:javascript|vbscript|data):[^"]*"|'\\s*(?:javascript|vbscript|data):[^']*'|\\s*(?:javascript|vbscript|data):[^\\s"'=<>`]+)/gi, '\$1""');
    return result;
  }

  function sendPrintHtml(safeHtml, title) {
    var id = 'p_' + (++transferSeq) + '_' + Date.now();
    var chunkSize = $blobChunkSize;
    post({
      type: 'printHtmlStart',
      id: id,
      title: title || 'Samad',
      totalLength: safeHtml.length
    });
    for (var offset = 0; offset < safeHtml.length; offset += chunkSize) {
      post({
        type: 'printHtmlChunk',
        id: id,
        data: safeHtml.slice(offset, offset + chunkSize)
      });
    }
    post({ type: 'printHtmlFinish', id: id });
  }

  function createPopupProxy() {
    var closed = false;
    var hrefValue = 'about:blank';
    var htmlBuffer = '';
    var maxPrintHtmlLength = 4 * 1024 * 1024;
    var documentTitle = '';
    var locationProxy = {
      assign: function(u) { routePopupUrl(u); },
      replace: function(u) { routePopupUrl(u); },
      reload: function() {}
    };
    Object.defineProperty(locationProxy, 'href', {
      get: function() { return hrefValue; },
      set: function(u) {
        hrefValue = String(u || '');
        routePopupUrl(hrefValue);
      }
    });
    var documentProxy = {
      get title() { return documentTitle; },
      set title(v) { documentTitle = String(v || ''); },
      fonts: { ready: Promise.resolve() },
      open: function() {
        htmlBuffer = '';
        return this;
      },
      write: function() {
        for (var i = 0; i < arguments.length; i++) {
          if (htmlBuffer.length < maxPrintHtmlLength) {
            var remaining = maxPrintHtmlLength - htmlBuffer.length;
            htmlBuffer += String(arguments[i] || '').slice(0, remaining);
          }
        }
      },
      writeln: function() {
        for (var i = 0; i < arguments.length; i++) {
          if (htmlBuffer.length < maxPrintHtmlLength) {
            var remaining = maxPrintHtmlLength - htmlBuffer.length;
            htmlBuffer += String(arguments[i] || '').slice(0, remaining);
          }
        }
        if (htmlBuffer.length < maxPrintHtmlLength) {
          htmlBuffer += '\\n';
        }
      },
      close: function() {}
    };
    return {
      get closed() { return closed; },
      opener: window,
      location: locationProxy,
      document: documentProxy,
      focus: function() {},
      print: function() {
        if (htmlBuffer && htmlBuffer.trim().length > 0) {
          try {
            var safeHtml = sanitizePrintHtml(htmlBuffer);
            var title = extractHtmlTitle(safeHtml, documentTitle) || 'Samad';
            sendPrintHtml(safeHtml, title);
            htmlBuffer = '';
            return;
          } catch (_) {}
        }
        post({ type: 'print' });
      },
      close: function() {
        htmlBuffer = '';
        closed = true;
      }
    };
  }

  window.open = function(url) {
    var str = (url === undefined || url === null) ? '' : String(url).trim();
    if (!str || str === 'about:blank') {
      return createPopupProxy();
    }
    routePopupUrl(str);
    return null;
  };

  emitTheme();
  emitPtr();
})();
''';
  }

  /// Lightweight JS expression returning whether pull-to-refresh is safe right now.
  static String buildCanPullToRefreshScript() {
    return '''
(function() {
  if (typeof window.__samadCanPullToRefresh === 'function') {
    return Boolean(window.__samadCanPullToRefresh());
  }
  var y = window.scrollY || (document.documentElement ? document.documentElement.scrollTop : 0) || 0;
  return y <= 2;
})();
''';
  }
}
