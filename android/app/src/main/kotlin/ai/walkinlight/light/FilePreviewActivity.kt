package ai.walkinlight.light

import android.annotation.SuppressLint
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

        // 获取文件路径
        val filePath = intent.getStringExtra(EXTRA_FILE_PATH)
        if (filePath == null) {
            finish()
            return
        }

        val file = File(filePath)
        if (!file.exists() || !file.canRead()) {
            finish()
            return
        }

        // 创建布局
        setupUI(file)

        // 加载文件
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
                    // 阻止导航到外部链接
                    return true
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
        val extension = file.extension.lowercase()

        when {
            // PDF 文件 - 直接加载
            extension == "pdf" -> {
                val fileUri = FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.fileprovider",
                    file
                )
                webView.loadUrl(fileUri.toString())
            }

            // Office 文档 - 使用 Google Docs Viewer
            extension in listOf("doc", "docx", "xls", "xlsx", "ppt", "pptx") -> {
                // 使用 Google Docs Viewer 在线服务
                // 注意：这需要将文件上传到可访问的 URL
                // 或者使用本地 WebView + 文档渲染库

                // 临时方案：显示提示信息
                val html = """
                    <!DOCTYPE html>
                    <html>
                    <head>
                        <meta charset="UTF-8">
                        <meta name="viewport" content="width=device-width, initial-scale=1.0">
                        <style>
                            body {
                                display: flex;
                                justify-content: center;
                                align-items: center;
                                height: 100vh;
                                margin: 0;
                                font-family: sans-serif;
                                color: #666;
                                text-align: center;
                                padding: 20px;
                            }
                        </style>
                    </head>
                    <body>
                        <div>
                            <p>暂不支持预览此类型文件</p>
                            <p style="font-size: 12px; color: #999; margin-top: 20px;">
                                文件名: ${file.name}
                            </p>
                        </div>
                    </body>
                    </html>
                """.trimIndent()
                webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
            }

            // 文本文件 - 读取并显示
            extension in listOf("txt", "text", "md", "log", "json", "xml", "html", "htm") -> {
                try {
                    val content = file.readText(Charsets.UTF_8)
                    val escapedContent = content
                        .replace("&", "&amp;")
                        .replace("<", "&lt;")
                        .replace(">", "&gt;")
                        .replace("\"", "&quot;")
                        .replace("\n", "<br>")
                        .replace(" ", "&nbsp;")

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
                        <body>$escapedContent</body>
                        </html>
                    """.trimIndent()
                    webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
                } catch (e: Exception) {
                    showError("无法读取文件内容")
                }
            }

            // 图片文件 - 直接显示
            extension in listOf("jpg", "jpeg", "png", "gif", "bmp", "webp") -> {
                val fileUri = FileProvider.getUriForFile(
                    this,
                    "${applicationContext.packageName}.fileprovider",
                    file
                )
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

            // 其他文件类型 - 显示错误
            else -> {
                showError("不支持预览此类型文件")
            }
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
