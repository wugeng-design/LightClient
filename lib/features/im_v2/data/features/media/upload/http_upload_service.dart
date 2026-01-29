/// HTTP 文件上传服务 (XEP-0363)
///
/// 职责：
/// - 请求上传 slot（获取 PUT/GET URL）
/// - 执行 HTTP PUT 上传文件
/// - 报告上传进度
///
/// XEP-0363 流程：
/// ```
/// 1. Client → Server: 请求 slot (IQ)
/// 2. Server → Client: 返回 slot (PUT/GET URL)
/// 3. Client → HTTP Server: PUT 上传文件
/// 4. Client 使用 GET URL 发送消息
/// ```
///
/// 使用 whixp 的 XEP-0363 类型化 API：
/// - HttpUploadRequest: 请求 slot
/// - HttpUploadSlot: 解析 slot 响应
/// - HttpUploadError: 解析上传错误
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, Uint8List;
import 'package:whixp/whixp.dart'
    show IQ, JabberID, HttpUploadRequest, HttpUploadSlot, Stanza;

import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';

import 'upload_types.dart';
export 'upload_types.dart';

/// HTTP 文件上传服务
class HttpUploadService {
  final ImConfig _config;
  final Future<void> Function(Stanza) _send;
  final Stream<IQ> _iqStream;

  /// HTTP 上传服务域名（从 ImSession.httpUploadDomain 获取）
  final String _httpUploadDomain;

  /// 等待 slot 响应的 Completer 映射
  final Map<String, Completer<UploadSlot>> _pendingSlotRequests = {};

  /// IQ 流订阅
  StreamSubscription<IQ>? _iqSubscription;

  HttpUploadService({
    required ImConfig config,
    required Future<void> Function(Stanza) send,
    required Stream<IQ> iqStream,
    required String httpUploadDomain,
  })  : _config = config,
        _send = send,
        _iqStream = iqStream,
        _httpUploadDomain = httpUploadDomain {
    _iqSubscription = _iqStream.listen(_handleIQ);
  }

  /// 处理 IQ 响应
  void _handleIQ(IQ iq) {
    final type = iq.type;
    final id = iq.id;

    if (id == null || !_pendingSlotRequests.containsKey(id)) return;

    final completer = _pendingSlotRequests.remove(id)!;

    if (type == 'result') {
      // 使用 whixp 类型化 payload（HttpUploadSlot）
      final payload = iq.payload;
      if (payload is HttpUploadSlot) {
        imLog('🔗 Slot 获取成功 - PUT: ${payload.putUrl}', tag: 'HttpUpload');
        imLog('🔗 Slot 获取成功 - GET: ${payload.getUrl}', tag: 'HttpUpload');
        completer.complete(UploadSlot(
          putUrl: payload.putUrl,
          getUrl: payload.getUrl,
          headers: payload.headers,
        ));
      } else {
        // whixp 未能解析 payload，记录警告
        imLogWarn('payload 类型不匹配 - ${payload.runtimeType}', tag: 'HttpUpload');
        completer.completeError('无法解析 slot 响应');
      }
    } else if (type == 'error') {
      final errorText = _parseError(iq);
      completer.completeError(errorText);
    }
  }

  /// 解析错误信息
  ///
  /// 使用 ErrorStanza 的基本属性
  String _parseError(IQ iq) {
    final error = iq.error;
    if (error == null) {
      return '未知错误';
    }

    // 使用 whixp ErrorStanza 的通用属性
    // reason 可能包含 XMPP 标准错误条件（如 "not-allowed", "item-not-found" 等）
    // text 包含人类可读的错误描述
    return error.text ?? error.reason ?? '上传请求失败';
  }

  /// 请求上传 slot
  ///
  /// 返回包含 PUT/GET URL 的 slot
  Future<UploadSlot> requestSlot({
    required String filename,
    required int size,
    required String contentType,
  }) async {
    // 检查文件大小
    final maxBytes = _config.imMaxFileSizeMb * 1024 * 1024;
    if (size > maxBytes) {
      throw ArgumentError('文件大小超过限制 (${_config.imMaxFileSizeMb}MB)');
    }

    // 生成请求 ID
    final id = 'upload_${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}';

    // 使用 whixp 的 HttpUploadRequest 构建请求
    final uploadRequest = HttpUploadRequest(
      filename: filename,
      size: size,
      contentType: contentType,
    );

    // 使用 whixp IQ 构建完整请求
    imLog('🔗 HTTP Upload Domain: $_httpUploadDomain', tag: 'HttpUpload');

    final iq = IQ()
      ..type = 'get'
      ..id = id
      ..to = JabberID(_httpUploadDomain)
      ..payload = uploadRequest;

    // 创建 Completer 等待响应
    final completer = Completer<UploadSlot>();
    _pendingSlotRequests[id] = completer;

    // 发送请求（直接发送 IQ 对象，由 whixp 内部处理 XML 序列化）
    try {
      await _send(iq);
      imLog('请求 slot - $filename ($size bytes) -> $_httpUploadDomain', tag: 'HttpUpload');
    } catch (e) {
      _pendingSlotRequests.remove(id);
      rethrow;
    }

    // 等待响应（带超时）
    try {
      return await completer.future.timeout(
        Duration(seconds: _config.fileUploadTimeoutSec),
        onTimeout: () {
          _pendingSlotRequests.remove(id);
          throw TimeoutException('请求 slot 超时');
        },
      );
    } catch (e) {
      imLogError('请求 slot 失败', tag: 'HttpUpload', error: e);
      rethrow;
    }
  }

  /// 上传文件
  ///
  /// [slot] 从 requestSlot 获取的 slot
  /// [data] 文件数据
  /// [contentType] MIME 类型
  /// [onProgress] 进度回调（实时更新）
  Future<UploadResult> uploadFile({
    required UploadSlot slot,
    required Uint8List data,
    required String contentType,
    UploadProgressCallback? onProgress,
  }) async {
    imLog('开始上传 ${data.length} 字节 到 ${slot.putUrl}', tag: 'HttpUpload');

    HttpClient? httpClient;
    try {
      // 准备请求头
      final headers = <String, String>{
        'Content-Type': contentType,
        'Content-Length': data.length.toString(),
        ...slot.headers,
      };

      // 创建 HttpClient
      httpClient = HttpClient();

      // 检查是否需要跳过 SSL 验证
      if (!kIsWeb && _config.allowSelfSignedCert) {
        httpClient.badCertificateCallback = (cert, host, port) => true;
        imLogWarn('使用跳过 SSL 验证的客户端', tag: 'HttpUpload');
      }

      // 设置超时
      httpClient.connectionTimeout = Duration(seconds: _config.fileUploadTimeoutSec);

      // 创建请求
      final uri = Uri.parse(slot.putUrl);
      final request = await httpClient.openUrl('PUT', uri);

      // 设置请求头
      headers.forEach((key, value) {
        request.headers.set(key, value);
      });

      // 使用流式上传，实时报告进度
      final totalBytes = data.length;
      int sentBytes = 0;

      // 分块大小：64KB
      const chunkSize = 64 * 1024;

      // 使用 StreamController 创建数据流
      final controller = StreamController<List<int>>();

      // 设置 contentLength
      request.contentLength = totalBytes;

      // 异步写入数据块
      Future<void> writeChunks() async {
        for (int offset = 0; offset < totalBytes; offset += chunkSize) {
          final end = (offset + chunkSize < totalBytes) ? offset + chunkSize : totalBytes;
          final chunk = data.sublist(offset, end);
          controller.add(chunk);
          sentBytes = end;
          onProgress?.call(sentBytes, totalBytes);
          // 让出 CPU 时间，避免阻塞 UI
          await Future.delayed(Duration.zero);
        }
        await controller.close();
      }

      // 启动数据写入
      writeChunks();

      // 添加数据流到请求
      await request.addStream(controller.stream);

      // 关闭请求并获取响应
      final response = await request.close().timeout(
        Duration(seconds: _config.fileUploadTimeoutSec),
      );

      // 读取响应体
      final responseBody = await response.transform(const SystemEncoding().decoder).join();

      // 检查响应
      if (response.statusCode >= 200 && response.statusCode < 300) {
        imLogSuccess('上传成功 - ${slot.getUrl}', tag: 'HttpUpload');
        onProgress?.call(totalBytes, totalBytes);
        return UploadResult.success(slot.getUrl);
      } else {
        final error = '上传失败: HTTP ${response.statusCode} - $responseBody';
        imLogError(error, tag: 'HttpUpload');
        return UploadResult.failure(error);
      }
    } on TimeoutException {
      imLogError('上传超时', tag: 'HttpUpload');
      return UploadResult.failure('上传超时');
    } on SocketException catch (e) {
      imLogError('网络错误', tag: 'HttpUpload', error: e);
      return UploadResult.failure('网络错误: $e');
    } on HandshakeException catch (e) {
      imLogError('SSL 握手失败', tag: 'HttpUpload', error: e);
      return UploadResult.failure('SSL 证书错误: $e');
    } catch (e) {
      imLogError('上传失败', tag: 'HttpUpload', error: e);
      return UploadResult.failure('上传失败: $e');
    } finally {
      httpClient?.close();
    }
  }

  /// 一站式上传：请求 slot + 上传文件
  ///
  /// [filename] 文件名
  /// [data] 文件数据
  /// [contentType] MIME 类型
  /// [onProgress] 进度回调
  Future<UploadResult> upload({
    required String filename,
    required Uint8List data,
    required String contentType,
    UploadProgressCallback? onProgress,
  }) async {
    try {
      // 1. 请求 slot
      onProgress?.call(0, data.length);
      final slot = await requestSlot(
        filename: filename,
        size: data.length,
        contentType: contentType,
      );

      // 2. 上传文件
      return await uploadFile(
        slot: slot,
        data: data,
        contentType: contentType,
        onProgress: onProgress,
      );
    } catch (e) {
      return UploadResult.failure(e.toString());
    }
  }

  /// 释放资源
  void dispose() {
    _iqSubscription?.cancel();
    _iqSubscription = null;

    // 取消所有等待中的请求
    for (final completer in _pendingSlotRequests.values) {
      if (!completer.isCompleted) {
        completer.completeError('服务已关闭');
      }
    }
    _pendingSlotRequests.clear();
  }
}
