package ai.walkinlight.light

import android.content.Intent
import android.os.Bundle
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
        val file = File(filePath)

        // 检查文件是否存在
        if (!file.exists()) {
            result.error("FILE_NOT_FOUND", "File not found: $filePath", null)
            return
        }

        // 检查文件是否可读
        if (!file.canRead()) {
            result.error("FILE_NOT_READABLE", "File not readable: $filePath", null)
            return
        }

        try {
            // 启动自定义预览 Activity
            val intent = Intent(this, FilePreviewActivity::class.java).apply {
                putExtra(FilePreviewActivity.EXTRA_FILE_PATH, filePath)
            }
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("OPEN_FAILED", "Failed to open file: ${e.message}", null)
        }
    }
}
