package ai.walkinlight.light

import android.annotation.SuppressLint
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.webkit.WebChromeClient
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.ImageButton
import android.widget.ProgressBar
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.FileProvider
import java.io.File

/**
 * 自定义文件预览 Activity
 *
 * 使用 WebView 加载本地文件，完全自定义 UI，隐藏分享按钮
 *
 * 支持的文件类型：
 * - PDF: 直接加载
 * - Office 文档(.doc, .docx, .xls, .xlsx, .ppt, .pptx): 通过 Google Docs Viewer
 * - 文本文件: 直接显示
 * - 图片: 直接显示
 */
class FilePreviewActivity : AppCompatActivity() {

    companion object {
        const val EXTRA_FILE_PATH = "file_path"
    }

    private lateinit var webView: WebView
    private lateinit var progressBar: ProgressBar
    private lateinit var titleText: TextView
    private lateinit var closeButton: ImageButton

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        android.util.Log.d("FilePreview", "=== FilePreviewActivity onCreate ===")

        // 获取文件路径
        val filePath = intent.getStringExtra(EXTRA_FILE_PATH)
        android.util.Log.d("FilePreview", "文件路径: $filePath")

        if (filePath == null) {
            android.util.Log.e("FilePreview", "文件路径为空，关闭 Activity")
            finish()
            return
        }

        val file = File(filePath)
        android.util.Log.d("FilePreview", "文件信息: 存在=${file.exists()}, 可读=${file.canRead()}, 大小=${file.length()} bytes, 扩展名=${file.extension}")

        if (!file.exists()) {
            android.util.Log.e("FilePreview", "文件不存在，关闭 Activity")
            finish()
            return
        }

        if (!file.canRead()) {
            android.util.Log.e("FilePreview", "文件不可读，关闭 Activity")
            finish()
            return
        }

        // 创建布局
        android.util.Log.d("FilePreview", "开始创建 UI")
        setupUI(file)

        // 加载文件
        android.util.Log.d("FilePreview", "开始加载文件")
        loadFile(file)
    }

    private fun setupUI(file: File) {
        // 根布局
        val rootLayout = android.widget.RelativeLayout(this).apply {
            layoutParams = ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            )
            setBackgroundColor(Color.WHITE)
        }

        // 顶部导航栏
        val headerHeight = (56 * resources.displayMetrics.density).toInt()
        val header = android.widget.RelativeLayout(this).apply {
            id = View.generateViewId()
            layoutParams = android.widget.RelativeLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                headerHeight
            ).apply {
                addRule(android.widget.RelativeLayout.ALIGN_PARENT_TOP)
            }
            setBackgroundColor(Color.WHITE)
            elevation = 4f
        }

        // 文件名
        titleText = TextView(this).apply {
            id = View.generateViewId()
            text = file.name
            textSize = 17f
            setTextColor(Color.BLACK)
            setPadding(
                (16 * resources.displayMetrics.density).toInt(),
                0,
                (16 * resources.displayMetrics.density).toInt(),
                0
            )
            layoutParams = android.widget.RelativeLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.WRAP_CONTENT
            ).apply {
                addRule(android.widget.RelativeLayout.CENTER_VERTICAL)
                marginEnd = (46 * resources.displayMetrics.density).toInt()
            }
        }
        header.addView(titleText)

        // 关闭按钮
        closeButton = ImageButton(this).apply {
            setImageResource(android.R.drawable.ic_menu_close_clear_cancel)
            setBackgroundColor(Color.TRANSPARENT)
            setPadding(
                (8 * resources.displayMetrics.density).toInt(),
                (8 * resources.displayMetrics.density).toInt(),
                (8 * resources.displayMetrics.density).toInt(),
                (8 * resources.displayMetrics.density).toInt()
            )
            setOnClickListener { finish() }
            layoutParams = android.widget.RelativeLayout.LayoutParams(
                (46 * resources.displayMetrics.density).toInt(),
                (46 * resources.displayMetrics.density).toInt()
            ).apply {
                addRule(android.widget.RelativeLayout.ALIGN_PARENT_END)
                addRule(android.widget.RelativeLayout.CENTER_VERTICAL)
                marginEnd = (8 * resources.displayMetrics.density).toInt()
            }
        }
        header.addView(closeButton)

        rootLayout.addView(header)

        // WebView
        webView = WebView(this).apply {
            layoutParams = android.widget.RelativeLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT
            ).apply {
                addRule(android.widget.RelativeLayout.BELOW, header.id)
            }

            // WebView 设置
            settings.apply {
                javaScriptEnabled = true
                builtInZoomControls = true
                displayZoomControls = false
                useWideViewPort = true
                loadWithOverviewMode = true
                setSupportZoom(true)
                allowFileAccess = true
                allowContentAccess = true
                domStorageEnabled = true
            }

            webViewClient = object : WebViewClient() {
                override fun shouldOverrideUrlLoading(
                    view: WebView?,
                    request: WebResourceRequest?
                ): Boolean {
                    android.util.Log.d("FilePreview", "WebView 尝试导航到: ${request?.url}")
                    // 阻止导航到外部链接
                    return true
                }

                override fun onReceivedError(
                    view: WebView?,
                    errorCode: Int,
                    description: String?,
                    failingUrl: String?
                ) {
                    super.onReceivedError(view, errorCode, description, failingUrl)
                    android.util.Log.e("FilePreview", "WebView 加载错误: code=$errorCode, desc=$description, url=$failingUrl")
                }

                override fun onPageStarted(view: WebView?, url: String?, favicon: android.graphics.Bitmap?) {
                    super.onPageStarted(view, url, favicon)
                    android.util.Log.d("FilePreview", "WebView 开始加载页面: $url")
                }

                override fun onPageFinished(view: WebView?, url: String?) {
                    super.onPageFinished(view, url)
                    android.util.Log.d("FilePreview", "WebView 页面加载完成: $url")
                }
            }

            webChromeClient = object : WebChromeClient() {
                override fun onProgressChanged(view: WebView?, newProgress: Int) {
                    super.onProgressChanged(view, newProgress)
                    if (newProgress < 100) {
                        progressBar.visibility = View.VISIBLE
                        progressBar.progress = newProgress
                    } else {
                        progressBar.visibility = View.GONE
                    }
                }
            }
        }
        rootLayout.addView(webView)

        // 进度条
        progressBar = ProgressBar(
            this,
            null,
            android.R.attr.progressBarStyleHorizontal
        ).apply {
            layoutParams = android.widget.RelativeLayout.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                (3 * resources.displayMetrics.density).toInt()
            ).apply {
                addRule(android.widget.RelativeLayout.BELOW, header.id)
            }
            max = 100
            visibility = View.GONE
        }
        rootLayout.addView(progressBar)

        setContentView(rootLayout)
    }

    private fun loadFile(file: File) {
        try {
            val extension = file.extension.lowercase()
            android.util.Log.d("FilePreview", "准备加载文件，扩展名: $extension")

            when {
                // PDF 文件 - 直接加载
                extension == "pdf" -> {
                    android.util.Log.d("FilePreview", "检测到 PDF 文件，尝试在 WebView 中加载")
                    try {
                        val fileUri = FileProvider.getUriForFile(
                            this,
                            "${applicationContext.packageName}.fileprovider",
                            file
                        )
                        android.util.Log.d("FilePreview", "PDF FileProvider URI: $fileUri")
                        webView.loadUrl(fileUri.toString())
                        android.util.Log.d("FilePreview", "PDF 已加载到 WebView")
                    } catch (e: Exception) {
                        android.util.Log.e("FilePreview", "PDF 加载失败: ${e.message}", e)
                        android.util.Log.d("FilePreview", "降级：使用系统默认应用打开 PDF")
                        // 降级：使用系统默认应用打开
                        openWithSystemApp(file)
                    }
                }

                // Office 文档 - 直接调用系统应用打开
                extension in listOf("doc", "docx", "xls", "xlsx", "ppt", "pptx") -> {
                    android.util.Log.d("FilePreview", "检测到 Office 文档 ($extension)，使用系统应用打开")
                    try {
                        openWithSystemApp(file)
                        android.util.Log.d("FilePreview", "Office 文档已发送给系统应用，关闭预览 Activity")
                        finish()
                    } catch (e: Exception) {
                        android.util.Log.e("FilePreview", "Office 文档打开失败: ${e.message}", e)
                        showError("无法打开此文件，请确保已安装 WPS 或 Office 应用")
                    }
                }

            // 文本文件 - 读取并显示
            extension in listOf("txt", "text", "md", "log", "json", "xml", "html", "htm") -> {
                android.util.Log.d("FilePreview", "检测到文本文件 ($extension)，读取内容")
                try {
                    // 限制文件大小，避免大文件导致内存溢出
                    val maxSize = 500 * 1024L // 500KB
                    val fileSize = file.length()
                    android.util.Log.d("FilePreview", "文件大小: $fileSize bytes, 限制: $maxSize bytes")

                    val content: String
                    val isTruncated: Boolean

                    if (fileSize > maxSize) {
                        android.util.Log.w("FilePreview", "文件过大，截取前 $maxSize 字节")
                        content = file.inputStream().bufferedReader(Charsets.UTF_8).use { reader ->
                            val buffer = CharArray(maxSize.toInt())
                            val read = reader.read(buffer)
                            String(buffer, 0, read)
                        }
                        isTruncated = true
                    } else {
                        content = file.readText(Charsets.UTF_8)
                        isTruncated = false
                    }

                    android.util.Log.d("FilePreview", "文本内容长度: ${content.length} 字符, 是否截断: $isTruncated")

                    val escapedContent = content
                        .replace("&", "&amp;")
                        .replace("<", "&lt;")
                        .replace(">", "&gt;")
                        .replace("\"", "&quot;")
                        .replace("\n", "<br>")
                        .replace(" ", "&nbsp;")

                    val truncatedNotice = if (isTruncated) {
                        """<div style="background:#fff3cd;color:#856404;padding:12px;margin-bottom:16px;border-radius:4px;font-family:sans-serif;">
                            文件过大，仅显示前 ${maxSize / 1024}KB 内容
                        </div>"""
                    } else ""

                    val html = """
                        <!DOCTYPE html>
                        <html>
                        <head>
                            <meta charset="UTF-8">
                            <meta name="viewport" content="width=device-width, initial-scale=1.0">
                            <style>
                                body {
                                    font-family: monospace;
                                    font-size: 14px;
                                    line-height: 1.6;
                                    padding: 16px;
                                    margin: 0;
                                    color: #333;
                                    word-wrap: break-word;
                                }
                            </style>
                        </head>
                        <body>$truncatedNotice$escapedContent</body>
                        </html>
                    """.trimIndent()
                    webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
                } catch (e: Exception) {
                    android.util.Log.e("FilePreview", "文本文件读取失败: ${e.message}", e)
                    showError("无法读取文件内容: ${e.message}")
                }
            }

            // 图片文件 - 直接显示
            extension in listOf("jpg", "jpeg", "png", "gif", "bmp", "webp") -> {
                android.util.Log.d("FilePreview", "检测到图片文件 ($extension)")
                val fileUri = FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.fileprovider",
                    file
                )
                android.util.Log.d("FilePreview", "图片 FileProvider URI: $fileUri")
                val html = """
                    <!DOCTYPE html>
                    <html>
                    <head>
                        <meta name="viewport" content="width=device-width, initial-scale=1.0">
                        <style>
                            body {
                                margin: 0;
                                display: flex;
                                justify-content: center;
                                align-items: center;
                                min-height: 100vh;
                                background: #f5f5f5;
                            }
                            img {
                                max-width: 100%;
                                height: auto;
                            }
                        </style>
                    </head>
                    <body>
                        <img src="$fileUri" alt="${file.name}" />
                    </body>
                    </html>
                """.trimIndent()
                webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
            }

            // 其他文件类型 - 尝试使用系统默认应用打开
            else -> {
                android.util.Log.d("FilePreview", "未知文件类型 ($extension)，尝试使用系统应用")
                try {
                    openWithSystemApp(file)
                    android.util.Log.d("FilePreview", "系统应用已打开，关闭预览 Activity")
                    finish()
                } catch (e: Exception) {
                    android.util.Log.e("FilePreview", "系统应用打开失败: ${e.message}", e)
                    showError("无法打开此类型文件")
                }
            }
        }
        } catch (e: Exception) {
            android.util.Log.e("FilePreview", "Failed to load file: ${e.message}", e)
            showError("文件加载失败：${e.message}")
        }
    }

    /**
     * 使用系统默认应用打开文件
     */
    private fun openWithSystemApp(file: File) {
        android.util.Log.d("FilePreview", "=== 开始使用系统应用打开文件 ===")
        android.util.Log.d("FilePreview", "文件: ${file.absolutePath}")
        android.util.Log.d("FilePreview", "扩展名: ${file.extension}")

        try {
            val fileUri = FileProvider.getUriForFile(
                this,
                "${applicationContext.packageName}.fileprovider",
                file
            )
            android.util.Log.d("FilePreview", "FileProvider URI: $fileUri")

            // 获取文件 MIME 类型
            val mimeType = getMimeType(file.extension.lowercase())
            android.util.Log.d("FilePreview", "MIME 类型: $mimeType")

            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(fileUri, mimeType)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            // 检查是否有应用可以处理此 Intent
            val packageManager = packageManager
            val resolveInfo = intent.resolveActivity(packageManager)
            android.util.Log.d("FilePreview", "可处理的应用: $resolveInfo")

            if (resolveInfo != null) {
                android.util.Log.d("FilePreview", "找到默认应用: ${resolveInfo.packageName}")
                startActivity(intent)
                android.util.Log.d("FilePreview", "Intent 已发送")
            } else {
                // 没有应用可以打开，尝试让用户选择
                android.util.Log.w("FilePreview", "没有找到默认应用，显示应用选择器")
                val chooser = Intent.createChooser(intent, "选择应用打开")
                startActivity(chooser)
                android.util.Log.d("FilePreview", "应用选择器已显示")
            }
        } catch (e: Exception) {
            android.util.Log.e("FilePreview", "系统应用打开失败: ${e.message}", e)
            android.util.Log.e("FilePreview", "异常类型: ${e.javaClass.simpleName}")
            android.util.Log.e("FilePreview", "堆栈跟踪:", e)
            throw e
        }
    }

    /**
     * 获取文件 MIME 类型
     */
    private fun getMimeType(extension: String): String {
        return when (extension) {
            // Office 文档
            "doc" -> "application/msword"
            "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
            "xls" -> "application/vnd.ms-excel"
            "xlsx" -> "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            "ppt" -> "application/vnd.ms-powerpoint"
            "pptx" -> "application/vnd.openxmlformats-officedocument.presentationml.presentation"
            // PDF
            "pdf" -> "application/pdf"
            // 图片
            "jpg", "jpeg" -> "image/jpeg"
            "png" -> "image/png"
            "gif" -> "image/gif"
            "bmp" -> "image/bmp"
            "webp" -> "image/webp"
            // 文本
            "txt", "text" -> "text/plain"
            "md" -> "text/markdown"
            "json" -> "application/json"
            "xml" -> "text/xml"
            "html", "htm" -> "text/html"
            // 其他
            else -> "*/*"
        }
    }

    private fun showError(message: String) {
        val html = """
            <!DOCTYPE html>
            <html>
            <head>
                <meta charset="UTF-8">
                <style>
                    body {
                        display: flex;
                        justify-content: center;
                        align-items: center;
                        height: 100vh;
                        margin: 0;
                        font-family: sans-serif;
                        color: #999;
                    }
                </style>
            </head>
            <body>$message</body>
            </html>
        """.trimIndent()
        webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
    }

    override fun onBackPressed() {
        if (webView.canGoBack()) {
            webView.goBack()
        } else {
            super.onBackPressed()
        }
    }
}
