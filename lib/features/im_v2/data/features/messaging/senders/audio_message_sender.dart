/// 音频消息发送器
///
/// 职责：协调音频消息的完整发送流程
/// 1. 获取音频时长
/// 2. 上传到服务器
/// 3. 构建并发送 XMPP 消息
/// 4. 更新会话 lastMessage（P2-2 修复）
library;

import 'dart:io';

import 'package:uuid/uuid.dart';

import 'package:arise_edx/features/im_v2/core/events/event_bus.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/features/media/processing/audio_processor.dart';
import 'package:arise_edx/features/im_v2/data/features/media/upload/http_upload_service.dart';
import 'package:arise_edx/features/im_v2/data/infrastructure/storage/persistence_queue.dart';
import 'package:arise_edx/features/im_v2/domain/actions/persistence_action.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

import '../../../module/send_coordinator.dart';

/// 发送阶段
enum AudioSendStage {
  processing,
  uploading,
  sendingMessage,
  completed,
  failed,
}

/// 发送进度回调
typedef AudioSendProgressCallback = void Function(
  AudioSendStage stage,
  double progress,
);

/// 音频发送结果
class AudioSendResult {
  final bool success;
  final String? messageId;
  final String? error;
  final AudioSendStage? failedStage;

  const AudioSendResult._({
    required this.success,
    this.messageId,
    this.error,
    this.failedStage,
  });

  factory AudioSendResult.success(String messageId) =>
      AudioSendResult._(success: true, messageId: messageId);

  factory AudioSendResult.failure(String error, AudioSendStage stage) =>
      AudioSendResult._(success: false, error: error, failedStage: stage);
}

/// 音频消息发送器
class AudioMessageSender {
  final HttpUploadService _uploadService;
  final SendCoordinator _sendCoordinator;
  final EventBus _eventBus;
  final PersistenceQueue _queue;

  static const _uuid = Uuid();

  AudioMessageSender({
    required HttpUploadService uploadService,
    required SendCoordinator sendCoordinator,
    required EventBus eventBus,
    required PersistenceQueue queue,
  })  : _uploadService = uploadService,
        _sendCoordinator = sendCoordinator,
        _eventBus = eventBus,
        _queue = queue;

  /// 发送音频消息
  ///
  /// [file] 音频文件
  /// [duration] 音频时长（如果已知）
  Future<AudioSendResult> sendAudio({
    required File file,
    required String toJid,
    required String fromJid,
    Duration? duration,
    String type = 'chat',
    AudioSendProgressCallback? onProgress,
  }) async {
    final messageId = _uuid.v4();

    try {
      // 1. 处理音频（获取时长）
      onProgress?.call(AudioSendStage.processing, 0.0);

      Duration audioDuration = duration ?? Duration.zero;

      // 如果没有提供时长，尝试获取
      if (audioDuration == Duration.zero) {
        final durationSec = await AudioProcessor.getAudioDuration(file.path);
        if (durationSec != null) {
          audioDuration = Duration(milliseconds: (durationSec * 1000).toInt());
        }
      }

      final fileSize = await file.length();
      onProgress?.call(AudioSendStage.processing, 1.0);

      imLog('处理完成 时长=${audioDuration.inSeconds}s', tag: 'AudioSender');

      // 2. 上传音频
      onProgress?.call(AudioSendStage.uploading, 0.0);
      _eventBus.emit(FileUploadProgress(messageId, 0, fileSize));

      final audioBytes = await file.readAsBytes();
      final fileName = file.path.split('/').last;
      final mimeType = _getMimeType(fileName);

      final uploadResult = await _uploadService.upload(
        filename: 'audio_$messageId.${_getExtension(fileName)}',
        data: audioBytes,
        contentType: mimeType,
        onProgress: (sent, total) {
          final progress = total > 0 ? sent / total : 0.0;
          onProgress?.call(AudioSendStage.uploading, progress);
          _eventBus.emit(FileUploadProgress(messageId, sent, total));
        },
      );

      if (!uploadResult.success) {
        return AudioSendResult.failure(
          uploadResult.error ?? '音频上传失败',
          AudioSendStage.uploading,
        );
      }

      onProgress?.call(AudioSendStage.uploading, 1.0);
      imLog('上传完成 ${uploadResult.downloadUrl}', tag: 'AudioSender');

      // 3. 发送消息
      onProgress?.call(AudioSendStage.sendingMessage, 0.0);

      final message = ImMessage(
        id: messageId,
        fromJid: fromJid,
        toJid: toJid,
        body: '',
        type: type,
        contentType: MessageContentType.audio,
        timestamp: DateTime.now().toUtc(),
        status: MessageStatus.sending,
        isSentByMe: true,
        media: MessageMediaInfo(
          fileUrl: uploadResult.downloadUrl!,
          fileName: fileName,
          fileSize: fileSize,
          mimeType: mimeType,
          mediaDuration: audioDuration.inMilliseconds,
        ),
      );

      await _sendCoordinator.sendMessage(message);
      onProgress?.call(AudioSendStage.sendingMessage, 1.0);

      // 4. P2-2 修复：更新会话 lastMessage
      await _queue.enqueue([
        UpdateConversationMetadata(
          conversationBareJid: toJid,
          lastMessagePreview: '[语音]',
          lastMessageTime: message.timestamp,
        ),
      ]);

      // 5. 完成
      onProgress?.call(AudioSendStage.completed, 1.0);
      imLogSuccess('音频消息发送完成 $messageId', tag: 'AudioSender');

      return AudioSendResult.success(messageId);
    } catch (e) {
      imLogError('发送失败', tag: 'AudioSender', error: e);
      onProgress?.call(AudioSendStage.failed, 0.0);
      return AudioSendResult.failure(e.toString(), AudioSendStage.failed);
    }
  }

  String _getMimeType(String fileName) {
    final ext = _getExtension(fileName).toLowerCase();
    switch (ext) {
      case 'mp3':
        return 'audio/mpeg';
      case 'aac':
        return 'audio/aac';
      case 'm4a':
        return 'audio/mp4';
      case 'wav':
        return 'audio/wav';
      case 'ogg':
        return 'audio/ogg';
      default:
        return 'audio/mpeg';
    }
  }

  String _getExtension(String fileName) {
    final parts = fileName.split('.');
    return parts.length > 1 ? parts.last : 'mp3';
  }
}
