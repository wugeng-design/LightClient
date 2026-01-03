package ai.walkinlight.light

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import ai.walkinlight.light.im.ImForegroundService

/**
 * 主 Activity
 *
 * 提供 Flutter ↔ Native 的 MethodChannel 通信
 */
class MainActivity : FlutterActivity() {

    companion object {
        private const val CHANNEL_IM_SERVICE = "ai.walkinlight.light/im_service"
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
    }
}
