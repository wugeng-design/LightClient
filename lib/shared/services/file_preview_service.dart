import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:open_file/open_file.dart';

/// 文件预览服务
///
/// iOS/Android: 使用自定义预览器（隐藏分享按钮）
class FilePreviewService {
  static const _channel = MethodChannel('com.light.app/file_preview');

  /// 打开文件预览
  ///
  /// [filePath] 本地文件路径
  ///
  /// 返回打开结果和错误信息
  static Future<FileOpenResult> openFile(String filePath) async {
    debugPrint('📁 [FilePreviewService] ========== 开始打开文件 ==========');
    debugPrint('📁 [FilePreviewService] 文件路径: $filePath');

    // 检查文件路径是否为空
    if (filePath.isEmpty) {
      debugPrint('📁 [FilePreviewService] ❌ 错误：文件路径为空');
      return FileOpenResult(success: false, message: '文件路径为空');
    }

    // 检查文件是否存在
    try {
      final file = File(filePath);
      final exists = await file.exists();
      debugPrint('📁 [FilePreviewService] 文件存在检查: $exists');

      if (!exists) {
        debugPrint('📁 [FilePreviewService] ❌ 错误：文件不存在');
        return FileOpenResult(success: false, message: '文件不存在');
      }

      final fileSize = await file.length();
      final extension = filePath.split('.').last.toLowerCase();
      debugPrint('📁 [FilePreviewService] 文件信息: 大小=$fileSize bytes, 扩展名=$extension');
    } catch (e) {
      debugPrint('📁 [FilePreviewService] ⚠️ 文件检查异常: $e');
    }

    // iOS/Android: 都使用自定义预览器（隐藏分享按钮）
    debugPrint('📁 [FilePreviewService] 调用原生方法打开文件...');
    try {
      final result = await _channel.invokeMethod<bool>('openFile', {
        'filePath': filePath,
      });
      debugPrint('📁 [FilePreviewService] ✅ 原生方法返回: $result');
      return FileOpenResult(
        success: result ?? false,
        message: result == true ? '打开成功' : '打开失败',
      );
    } on PlatformException catch (e) {
      debugPrint('📁 [FilePreviewService] ❌ 原生方法失败');
      debugPrint('📁 [FilePreviewService]    错误码: ${e.code}');
      debugPrint('📁 [FilePreviewService]    错误信息: ${e.message}');
      debugPrint('📁 [FilePreviewService]    详细信息: ${e.details}');

      // 降级到系统默认方式
      debugPrint('📁 [FilePreviewService] 🔄 尝试降级方案：使用系统默认方式打开');
      try {
        final result = await OpenFile.open(filePath);
        debugPrint('📁 [FilePreviewService] OpenFile 插件返回类型: ${result.type}');

        final success = result.type == ResultType.done;
        String message;

        switch (result.type) {
          case ResultType.done:
            message = '打开成功';
            debugPrint('📁 [FilePreviewService] ✅ 系统方式打开成功');
            break;
          case ResultType.noAppToOpen:
            message = '没有应用可以打开此文件';
            debugPrint('📁 [FilePreviewService] ⚠️ 没有应用可以打开此文件');
            break;
          case ResultType.fileNotFound:
            message = '文件不存在';
            debugPrint('📁 [FilePreviewService] ❌ 文件不存在');
            break;
          case ResultType.permissionDenied:
            message = '权限不足';
            debugPrint('📁 [FilePreviewService] ❌ 权限不足');
            break;
          default:
            message = result.message;
            debugPrint('📁 [FilePreviewService] ⚠️ 其他结果: $message');
        }

        debugPrint('📁 [FilePreviewService] 最终结果: success=$success, message=$message');
        return FileOpenResult(success: success, message: message);
      } catch (fallbackError) {
        debugPrint('📁 [FilePreviewService] ❌ 降级方案也失败: $fallbackError');
        debugPrint('📁 [FilePreviewService]    异常类型: ${fallbackError.runtimeType}');
        return FileOpenResult(
          success: false,
          message: '打开文件失败: ${e.message ?? fallbackError.toString()}',
        );
      }
    } catch (e) {
      debugPrint('📁 [FilePreviewService] ❌ 未知错误: $e');
      debugPrint('📁 [FilePreviewService]    异常类型: ${e.runtimeType}');
      return FileOpenResult(success: false, message: '打开文件失败: $e');
    } finally {
      debugPrint('📁 [FilePreviewService] ========== 文件打开流程结束 ==========');
    }
  }
}

/// 文件打开结果
class FileOpenResult {
  const FileOpenResult({
    required this.success,
    required this.message,
  });

  /// 是否成功
  final bool success;

  /// 结果消息
  final String message;
}
