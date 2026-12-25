package tj.samad.samad_app

import android.content.Context
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintManager
import android.webkit.CookieManager
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.net.URI
import java.net.URISyntaxException
import java.nio.charset.StandardCharsets

class MainActivity : FlutterFragmentActivity() {
    private val mainHandler = Handler(Looper.getMainLooper())
    private var activePrintWebView: WebView? = null
    private var activePrintTimeout: Runnable? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, DEVICE_CHANNEL_NAME).setMethodCallHandler { call, result ->
            if (call.method == METHOD_SDK_INT) {
                result.success(Build.VERSION.SDK_INT)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(messenger, COOKIE_CHANNEL_NAME).setMethodCallHandler { call, result ->
            if (call.method != METHOD_GET_RAW_COOKIE_HEADER) {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val rawUrl = call.argument<String>("url")
            val validatedUri = validateCookieUrl(rawUrl)
            if (validatedUri == null) {
                result.error("INVALID_URL", "Unsupported or invalid URL for cookie lookup", null)
                return@setMethodCallHandler
            }

            try {
                // Return verbatim without logging; preserves '=' inside cookie values.
                val cookieHeader = CookieManager.getInstance().getCookie(validatedUri.toString())
                result.success(cookieHeader)
            } catch (_: Throwable) {
                result.error("COOKIE_READ_FAILED", "Unable to read cookies from WebView", null)
            }
        }

        MethodChannel(messenger, PRINT_CHANNEL_NAME).setMethodCallHandler { call, result ->
            if (call.method != METHOD_PRINT_HTML) {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val html = call.argument<String>("html")
            if (html.isNullOrBlank()) {
                result.error("INVALID_HTML", "Printable HTML must not be empty", null)
                return@setMethodCallHandler
            }

            val byteSize = html.toByteArray(StandardCharsets.UTF_8).size
            if (byteSize > MAX_PRINT_HTML_BYTES) {
                result.error("HTML_TOO_LARGE", "Printable HTML exceeds 4 MB limit", null)
                return@setMethodCallHandler
            }

            val safeJobName = sanitizeJobName(call.argument<String>("jobName"))
            printHtmlOnUiThread(html = html, jobName = safeJobName, result = result)
        }
    }

    override fun onDestroy() {
        cleanupActivePrintWebView()
        super.onDestroy()
    }

    private fun validateCookieUrl(rawUrl: String?): URI? {
        if (rawUrl.isNullOrBlank()) return null
        if (rawUrl.any { it.code < 0x20 || it.code == 0x7f || it.isWhitespace() }) {
            return null
        }

        val uri = try {
            URI(rawUrl)
        } catch (_: URISyntaxException) {
            return null
        }

        val scheme = uri.scheme?.lowercase() ?: return null
        val isDebuggable = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        val allowedScheme = scheme == "https" || (isDebuggable && scheme == "http")
        if (!allowedScheme) return null

        val host = uri.host
        if (host.isNullOrEmpty() || uri.userInfo != null) return null

        return uri
    }

    private fun sanitizeJobName(raw: String?): String {
        if (raw.isNullOrBlank()) return DEFAULT_JOB_NAME
        val cleaned = raw
            .map { ch ->
                if (ch.code < 0x20 || ch.code == 0x7f || ch in "\\/:*?\"<>|") ' ' else ch
            }
            .joinToString("")
            .replace(Regex("\\s+"), " ")
            .trim()
        if (cleaned.isEmpty()) return DEFAULT_JOB_NAME
        return if (cleaned.length > MAX_JOB_NAME_LENGTH) {
            cleaned.substring(0, MAX_JOB_NAME_LENGTH).trim()
        } else {
            cleaned
        }
    }

    private fun printHtmlOnUiThread(
        html: String,
        jobName: String,
        result: MethodChannel.Result,
    ) {
        runOnUiThread {
            if (isFinishing || isDestroyed) {
                result.success(false)
                return@runOnUiThread
            }

            cleanupActivePrintWebView()

            val printManager = getSystemService(Context.PRINT_SERVICE) as? PrintManager
            if (printManager == null) {
                result.success(false)
                return@runOnUiThread
            }

            var replied = false
            fun replyOnce(value: Boolean) {
                if (!replied) {
                    replied = true
                    cancelPrintTimeout()
                    result.success(value)
                }
            }

            val webView = try {
                WebView(this)
            } catch (_: Throwable) {
                replyOnce(false)
                return@runOnUiThread
            }

            activePrintWebView = webView

            with(webView.settings) {
                javaScriptEnabled = false
                allowFileAccess = false
                allowContentAccess = false
                blockNetworkLoads = true
                mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            }

            val timeoutRunnable = Runnable {
                if (activePrintWebView === webView) {
                    cleanupActivePrintWebView()
                }
                replyOnce(false)
            }
            activePrintTimeout = timeoutRunnable
            mainHandler.postDelayed(timeoutRunnable, PRINT_LOAD_TIMEOUT_MS)

            webView.webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(
                    view: WebView?,
                    request: WebResourceRequest?,
                ): Boolean = true

                override fun onPageFinished(view: WebView?, url: String?) {
                    if (replied || view !== webView || isFinishing || isDestroyed) {
                        if (!replied && view === webView) {
                            cleanupActivePrintWebView()
                            replyOnce(false)
                        }
                        return
                    }

                    cancelPrintTimeout()
                    try {
                        val delegateAdapter = webView.createPrintDocumentAdapter(jobName)
                        val cleanupAdapter = object : PrintDocumentAdapter() {
                            override fun onStart() {
                                delegateAdapter.onStart()
                            }

                            override fun onLayout(
                                oldAttributes: PrintAttributes?,
                                newAttributes: PrintAttributes?,
                                cancellationSignal: CancellationSignal?,
                                callback: LayoutResultCallback?,
                                extras: Bundle?,
                            ) {
                                delegateAdapter.onLayout(
                                    oldAttributes,
                                    newAttributes,
                                    cancellationSignal,
                                    callback,
                                    extras,
                                )
                            }

                            override fun onWrite(
                                pages: Array<out PageRange>?,
                                destination: ParcelFileDescriptor?,
                                cancellationSignal: CancellationSignal?,
                                callback: WriteResultCallback?,
                            ) {
                                delegateAdapter.onWrite(
                                    pages,
                                    destination,
                                    cancellationSignal,
                                    callback,
                                )
                            }

                            override fun onFinish() {
                                try {
                                    delegateAdapter.onFinish()
                                } finally {
                                    mainHandler.post {
                                        if (activePrintWebView === webView) {
                                            cleanupActivePrintWebView()
                                        }
                                    }
                                }
                            }
                        }

                        printManager.print(
                            jobName,
                            cleanupAdapter,
                            PrintAttributes.Builder().build(),
                        )
                        replyOnce(true)
                    } catch (_: Throwable) {
                        cleanupActivePrintWebView()
                        replyOnce(false)
                    }
                }

                override fun onReceivedError(
                    view: WebView?,
                    request: WebResourceRequest?,
                    error: WebResourceError?,
                ) {
                    if (request?.isForMainFrame == true && view === webView) {
                        cleanupActivePrintWebView()
                        replyOnce(false)
                    }
                }
            }

            try {
                webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
            } catch (_: Throwable) {
                cleanupActivePrintWebView()
                replyOnce(false)
            }
        }
    }

    private fun cancelPrintTimeout() {
        activePrintTimeout?.let { mainHandler.removeCallbacks(it) }
        activePrintTimeout = null
    }

    private fun cleanupActivePrintWebView() {
        cancelPrintTimeout()
        val view = activePrintWebView ?: return
        activePrintWebView = null
        try {
            view.stopLoading()
            view.destroy()
        } catch (_: Throwable) {
            // Best-effort cleanup for transient offscreen print WebView.
        }
    }

    private companion object {
        const val DEVICE_CHANNEL_NAME = "tj.samad.samad_app/device"
        const val METHOD_SDK_INT = "sdkInt"
        const val COOKIE_CHANNEL_NAME = "tj.samad.samad_app/cookies"
        const val METHOD_GET_RAW_COOKIE_HEADER = "getRawCookieHeader"
        const val PRINT_CHANNEL_NAME = "tj.samad.samad_app/print"
        const val METHOD_PRINT_HTML = "printHtml"
        const val MAX_PRINT_HTML_BYTES = 4 * 1024 * 1024
        const val MAX_JOB_NAME_LENGTH = 80
        const val DEFAULT_JOB_NAME = "Samad Document"
        const val PRINT_LOAD_TIMEOUT_MS = 10_000L
    }
}
