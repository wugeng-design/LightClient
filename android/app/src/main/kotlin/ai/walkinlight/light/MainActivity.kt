package ai.walkinlight.light

import android.content.Intent
import android.os.Bundle
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import ai.walkinlight.light.im.ImForegroundService
import java.io.File

/**
 * 主 Activity
 *
 * 提供 Flutter ↔ Native 的 MethodChannel 通信
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL_IM_SERVICE = "ai.walkinlight.light/im_service"
        private const val CHANNEL_FILE_PREVIEW = "com.light.app/file_preview"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // IM 前台服务控制通道
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_IM_SERVICE)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startForegroundService" -> {
                        ImForegroundService.start(this)
                        result.success(true)
                    }
                    "stopForegroundService" -> {
                        ImForegroundService.stop(this)
                        result.success(true)
                    }
                    else -> {
                        result.notImplemented()
                    }
                }
            }

        // 文件预览通道
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL_FILE_PREVIEW)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openFile" -> {
                        val filePath = call.argument<String>("filePath")
                        if (filePath != null) {
                            openFilePreview(filePath, result)
                        } else {
                            result.error("INVALID_ARGS", "Missing filePath", null)
                        }
                    }
                    else -> {
                        result.notImplemented()
                    }
                }
            }
    }

    /**
     * 打开文件预览
     */
    private fun openFilePreview(filePath: String, result: MethodChannel.Result) {
        android.util.Log.d("FilePreview", "========== MainActivity.openFilePreview 开始 ==========")
        android.util.Log.d("FilePreview", "接收到的文件路径: $filePath")

        try {
            val file = File(filePath)
            android.util.Log.d("FilePreview", "文件绝对路径: ${file.absolutePath}")
            android.util.Log.d("FilePreview", "文件是否存在: ${file.exists()}")
            android.util.Log.d("FilePreview", "文件是否可读: ${file.canRead()}")
            android.util.Log.d("FilePreview", "文件大小: ${file.length()} bytes")
            android.util.Log.d("FilePreview", "文件扩展名: ${file.extension}")

            // 检查文件是否存在
            if (!file.exists()) {
                android.util.Log.e("FilePreview", "❌ 文件不存在")
                result.error("FILE_NOT_FOUND", "文件不存在", null)
                return
            }

            // 检查文件是否可读
            if (!file.canRead()) {
                android.util.Log.e("FilePreview", "❌ 文件不可读")
                result.error("FILE_NOT_READABLE", "文件不可读", null)
                return
            }

            val extension = file.extension.lowercase()

            // Office 文件和文本文件直接调用系统应用打开，不经过 FilePreviewActivity
            // 避免自定义预览器的兼容性问题
            val systemAppExtensions = listOf(
                // Office 文档
                "doc", "docx", "xls", "xlsx", "ppt", "pptx",
                // 文本文件
                "txt", "text", "md", "log", "json", "xml"
            )
            if (extension in systemAppExtensions) {
                android.util.Log.d("FilePreview", "📄 检测到文档/文本文件 ($extension)，直接调用系统应用")
                openFileWithSystemApp(file, result)
                return
            }

            android.util.Log.d("FilePreview", "✅ 文件检查通过，准备启动 FilePreviewActivity")

            // 其他文件启动自定义预览 Activity
            val intent = Intent(this, FilePreviewActivity::class.java).apply {
                putExtra(FilePreviewActivity.EXTRA_FILE_PATH, filePath)
                // 添加 FLAG_ACTIVITY_NEW_TASK 避免某些情况下的闪退
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            android.util.Log.d("FilePreview", "Intent 已创建，flags: ${intent.flags}")

            startActivity(intent)
            android.util.Log.d("FilePreview", "✅ startActivity 调用成功")

            result.success(true)
            android.util.Log.d("FilePreview", "✅ 返回 Flutter 层：成功")
        } catch (e: Exception) {
            android.util.Log.e("FilePreview", "❌ 打开文件异常: ${e.message}", e)
            android.util.Log.e("FilePreview", "   异常类型: ${e.javaClass.simpleName}")
            android.util.Log.e("FilePreview", "   堆栈跟踪:", e)
            result.error("OPEN_FAILED", "打开文件失败: ${e.message}", null)
        } finally {
            android.util.Log.d("FilePreview", "========== MainActivity.openFilePreview 结束 ==========")
        }
    }

    /**
     * 使用系统应用打开文件
     *
     * 直接在 MainActivity 中处理，失败时返回错误给 Flutter 显示 Toast
     */
    private fun openFileWithSystemApp(file: File, result: MethodChannel.Result) {
        try {
            val fileUri = FileProvider.getUriForFile(
                this,
                "${applicationContext.packageName}.fileprovider",
                file
            )
            android.util.Log.d("FilePreview", "FileProvider URI: $fileUri")

            val mimeType = getMimeType(file.extension.lowercase())
            android.util.Log.d("FilePreview", "MIME 类型: $mimeType")

            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(fileUri, mimeType)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }

            // 检查是否有应用可以处理
            val resolveInfo = intent.resolveActivity(packageManager)
            if (resolveInfo != null) {
                android.util.Log.d("FilePreview", "找到应用: ${resolveInfo.packageName}")
                startActivity(intent)
                result.success(true)
                android.util.Log.d("FilePreview", "✅ 文件已发送给系统应用")
            } else {
                // 尝试显示应用选择器
                android.util.Log.w("FilePreview", "没有默认应用，显示选择器")
                val chooser = Intent.createChooser(intent, "选择应用打开")
                chooser.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(chooser)
                result.success(true)
            }
        } catch (e: Exception) {
            android.util.Log.e("FilePreview", "❌ 文件打开失败: ${e.message}", e)
            result.error("OPEN_FAILED", "无法打开此文件，请安装相应的应用", null)
        }
    }

    /**
     * 获取文件的 MIME 类型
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
            // 文本文件
            "txt", "text" -> "text/plain"
            "md" -> "text/markdown"
            "log" -> "text/plain"
            "json" -> "application/json"
            "xml" -> "text/xml"
            else -> "*/*"
        }
    }
}
