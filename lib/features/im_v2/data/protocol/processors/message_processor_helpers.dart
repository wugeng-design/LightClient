/// MessageProcessor 辅助方法
///
/// 提取消息处理器的辅助方法，减少主文件行数

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import '../../../core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/data/protocol/stanzas/parsed_xmpp_stanza.dart';
import 'package:arise_edx/features/im_v2/domain/entities/im_message.dart';

/// 消息处理辅助方法 Mixin
///
/// 提供消息内容提取和转换的辅助方法
mixin MessageProcessorHelpers {
  /// 当前用户 JID（子类必须提供）
  String get currentUserBareJid;

  /// 判断消息是否是自己发送的
  ///
  /// [fromJid] 消息来源 JID
  /// [messageType] 消息类型（'chat', 'groupchat' 等）
  /// [senderNickname] 群聊发送者昵称（仅群聊消息有值，此参数保留兼容性但不使用）
  ///
  /// 注意：
  /// - 单聊：直接比较 bare JID
  /// - 群聊：对比 occupant resource（群昵称）与当前用户 localpart
  ///   因为用户加入群时使用 JID localpart 作为昵称
  bool isSentByMe(String fromJid, {String? messageType, String? senderNickname}) {
    // 🐛 调试日志：打印当前用户 JID
    imLog('🔍 isSentByMe 检查: currentUserBareJid="$currentUserBareJid", fromJid="$fromJid", messageType=$messageType', tag: 'MessageProcessor');

    // 群聊消息：对比 occupant resource 与当前用户 localpart
    // fromJid 格式：room@conference/nickname (如 class61@conference.domain/user70)
    // currentUserBareJid 格式：user70@domain
    // 对比：nickname (user70) == localpart (user70)
    if (messageType == 'groupchat') {
      final occupantResource = JidHelper.getJidResource(fromJid); // 'user70'
      final currentUserLocalpart = JidHelper.getJidLocalpart(currentUserBareJid); // 'user70'

      imLog('  群聊检查: occupantResource="$occupantResource", currentUserLocalpart="$currentUserLocalpart"', tag: 'MessageProcessor');

      if (occupantResource == null || currentUserLocalpart == null) {
        imLog('  ❌ 无法判断，返回 false', tag: 'MessageProcessor');
        return false; // 无法判断时保守返回 false
      }

      // 不区分大小写对比
      final result = occupantResource.toLowerCase() == currentUserLocalpart.toLowerCase();
      imLog('  ${result ? "✅" : "❌"} 对比结果: $result', tag: 'MessageProcessor');
      return result;
    }

    // 单聊消息：比较 bare JID
    final result = JidHelper.equalsBareJid(fromJid, currentUserBareJid);
    imLog('  单聊检查: ${result ? "✅" : "❌"} 结果: $result', tag: 'MessageProcessor');
    return result;
  }

  /// 确定消息内容类型
  MessageContentType determineContentType(ParsedMessage stanza) {
    if (stanza.isFileTransfer) {
      final fileUrl = stanza.fileUrl ?? '';
      // 根据 MIME 类型判断具体类型
      // 如果 mimeType 为空（如 OOB 消息），尝试从 URL 后缀推断
      var mimeType = stanza.mimeType ?? '';
      if (mimeType.isEmpty && fileUrl.isNotEmpty) {
        mimeType = _inferMimeTypeFromUrl(fileUrl);
      }

      if (mimeType.startsWith('image/')) {
        imLog('检测到图片消息: mimeType=$mimeType, url=$fileUrl', tag: 'MessageProcessor');
        return MessageContentType.image;
      } else if (mimeType.startsWith('video/')) {
        imLog('检测到视频消息: mimeType=$mimeType, url=$fileUrl', tag: 'MessageProcessor');
        return MessageContentType.video;
      } else if (mimeType.startsWith('audio/')) {
        // 区分语音消息和音频文件
        // 语音消息：m4a, aac（移动设备录音格式）→ 显示为语音气泡
        // 音频文件：mp3, wav, ogg, flac（其他音频格式）→ 显示为文件卡片
        if (mimeType == 'audio/mp4' || mimeType == 'audio/m4a' || mimeType == 'audio/aac' || mimeType == 'audio/x-m4a') {
          imLog('检测到语音消息: mimeType=$mimeType, url=$fileUrl', tag: 'MessageProcessor');
          return MessageContentType.audio;
        } else {
          // MP3/WAV/OGG/FLAC 等音频文件作为文件处理
          imLog('检测到音频文件(非语音): mimeType=$mimeType, url=$fileUrl', tag: 'MessageProcessor');
          return MessageContentType.file;
        }
      } else {
        // 未知 MIME 类型，作为文件处理
        imLog('检测到文件消息: mimeType=$mimeType, url=$fileUrl', tag: 'MessageProcessor');
        if (mimeType.isEmpty) {
          imLogWarn('文件消息缺少 MIME 类型，将作为通用文件处理', tag: 'MessageProcessor');
        }
        return MessageContentType.file;
      }
    }

    return MessageContentType.text;
  }

  /// 从 URL 后缀推断 MIME 类型
  ///
  /// 用于处理 OOB (XEP-0066) 消息，该规范不包含 mimeType 字段
  String _inferMimeTypeFromUrl(String url) {
    // 移除查询参数
    final path = Uri.tryParse(url)?.path.toLowerCase() ?? url.toLowerCase();

    // 图片类型
    if (path.endsWith('.jpg') || path.endsWith('.jpeg')) return 'image/jpeg';
    if (path.endsWith('.png')) return 'image/png';
    if (path.endsWith('.gif')) return 'image/gif';
    if (path.endsWith('.webp')) return 'image/webp';
    if (path.endsWith('.heic') || path.endsWith('.heif')) return 'image/heic';
    if (path.endsWith('.bmp')) return 'image/bmp';
    if (path.endsWith('.svg')) return 'image/svg+xml';

    // 视频类型
    if (path.endsWith('.mp4')) return 'video/mp4';
    if (path.endsWith('.mov')) return 'video/quicktime';
    if (path.endsWith('.avi')) return 'video/x-msvideo';
    if (path.endsWith('.webm')) return 'video/webm';
    if (path.endsWith('.mkv')) return 'video/x-matroska';

    // 音频类型
    if (path.endsWith('.mp3')) return 'audio/mpeg';
    if (path.endsWith('.m4a')) return 'audio/mp4';
    if (path.endsWith('.aac')) return 'audio/aac';
    if (path.endsWith('.wav')) return 'audio/wav';
    if (path.endsWith('.ogg')) return 'audio/ogg';
    if (path.endsWith('.flac')) return 'audio/flac';

    // 文档类型
    if (path.endsWith('.pdf')) return 'application/pdf';
    if (path.endsWith('.doc')) return 'application/msword';
    if (path.endsWith('.docx')) return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    if (path.endsWith('.xls')) return 'application/vnd.ms-excel';
    if (path.endsWith('.xlsx')) return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    if (path.endsWith('.ppt')) return 'application/vnd.ms-powerpoint';
    if (path.endsWith('.pptx')) return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    if (path.endsWith('.txt')) return 'text/plain';
    if (path.endsWith('.zip')) return 'application/zip';

    return '';
  }

  /// 提取媒体信息
  MessageMediaInfo? extractMediaInfo(ParsedMessage stanza) {
    if (!stanza.isFileTransfer || stanza.fileUrl == null) {
      return null;
    }

    // 如果 mimeType 为空，尝试从 URL 推断
    var mimeType = stanza.mimeType;
    if ((mimeType == null || mimeType.isEmpty) && stanza.fileUrl != null) {
      mimeType = _inferMimeTypeFromUrl(stanza.fileUrl!);
    }

    return MessageMediaInfo(
      fileUrl: stanza.fileUrl!,
      fileName: stanza.fileName,
      fileSize: stanza.fileSize,
      mimeType: mimeType,
      thumbnailUrl: stanza.thumbnailUrl,
      mediaWidth: stanza.mediaWidth,
      mediaHeight: stanza.mediaHeight,
      mediaDuration: stanza.mediaDuration,
    );
  }

  /// 提取回复信息
  MessageReplyInfo? extractReplyInfo(ParsedMessage stanza) {
    if (!stanza.isReply || stanza.replyToId == null) {
      return null;
    }

    return MessageReplyInfo(
      replyToId: stanza.replyToId!,
      // TODO: 从数据库获取原消息的内容和发送者
      // 这里暂时只保存 ID，UI 层可以根据 ID 查询
    );
  }

  /// 获取会话 JID
  ///
  /// - 群聊：room JID（不含 resource）
  /// - 单聊：对方的 bare JID
  String getConversationJid(ParsedMessage stanza) {
    if (stanza.isGroupChat) {
      // 群聊：提取 room JID（去掉 /nickname）并规范化
      return JidHelper.normalizeBareJid(stanza.from);
    } else {
      // 单聊：如果是自己发的，conversation 是收件人；否则是发件人
      final sentByMe = isSentByMe(stanza.from);
      final peerFullJid = sentByMe ? stanza.to : stanza.from;
      return JidHelper.normalizeBareJid(peerFullJid);
    }
  }

  /// 获取消息预览文本
  ///
  /// 群聊消息会添加发送者昵称前缀，格式：`{发送者}: {内容}`
  /// 自己发送的消息不添加前缀
  String getMessagePreview(ImMessage message) {
    if (message.isRetracted) {
      return message.isSentByMe ? '你撤回了一条消息' : '对方撤回了一条消息';
    }

    // 获取消息内容预览
    String contentPreview;
    if (message.isImageMessage) {
      contentPreview = '[图片]';
    } else if (message.isVideoMessage) {
      contentPreview = '[视频]';
    } else if (message.isAudioMessage) {
      contentPreview = '[语音]';
    } else if (message.isDocumentMessage) {
      contentPreview = '[文件]';
    } else {
      // 文本消息：取前50个字符
      final body = message.body;
      if (body.length > 50) {
        contentPreview = '${body.substring(0, 50)}...';
      } else {
        contentPreview = body;
      }
    }

    // 群聊消息：添加发送者昵称前缀（自己发送的消息不添加）
    if (message.isGroupMessage && !message.isSentByMe) {
      final senderName = message.senderNickname;
      if (senderName != null && senderName.isNotEmpty) {
        return '$senderName: $contentPreview';
      }
    }

    return contentPreview;
  }

  /// 检查是否应跳过存储（根据 XEP-0334 消息处理提示）
  ///
  /// - 'no-store': 不应存储到持久化存储
  /// - 'no-permanent-store': 可以临时存储，但不应永久保存（MAM 使用）
  bool shouldSkipStorage(List<String>? hints) {
    if (hints == null || hints.isEmpty) {
      return false;
    }

    // 如果包含 no-store，完全跳过存储
    if (hints.contains('no-store')) {
      return true;
    }

    // no-permanent-store 暂时允许存储
    // TODO: 考虑添加标记，让 MAM 同步时清理这些消息
    return false;
  }
}
