import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';

/// 文件预览服务
///
/// iOS: 使用自定义预览器（隐藏分享按钮）
/// Android: 使用系统应用打开
class FilePreviewService {
  static const _channel = MethodChannel('com.light.app/file_preview');

  /// 打开文件预览
  ///
  /// [filePath] 本地文件路径
  ///
  /// 返回 true 表示成功打开，false 表示失败
  static Future<bool> openFile(String filePath) async {
    debugPrint('📁 [FilePreviewService] openFile: $filePath');

    if (Platform.isIOS) {
      // iOS: 使用自定义预览器（隐藏分享按钮）
      try {
        final result = await _channel.invokeMethod<bool>('openFile', {
          'filePath': filePath,
        });
        debugPrint('📁 [FilePreviewService] 原生结果: $result');
        return result ?? false;
      } on PlatformException catch (e) {
        debugPrint('📁 [FilePreviewService] 错误: ${e.message}');
        // 降级到系统默认方式
        final result = await OpenFile.open(filePath);
        return result.type == ResultType.done;
      }
    } else {
      // Android: 使用系统应用打开
      final result = await OpenFile.open(filePath);
      return result.type == ResultType.done;
    }
  }
}
