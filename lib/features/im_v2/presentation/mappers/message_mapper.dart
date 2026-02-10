/// IM消息类型转换器 (im_v2)
///
/// Phase 12: 聊天核心功能
///
/// 功能职责：
/// - 将 ImMessage 转换为 flutter_chat_core 的 Message 类型
/// - 处理消息状态映射
/// - 支持文本消息（后续扩展图片、文件等）

import 'package:flutter_chat_core/flutter_chat_core.dart' as chat_core;

import '../../core/utils/jid_helper.dart';
import '../../domain/entities/im_message.dart';

/// 群成员解析器类型
///
/// 通过 nickname 解析群成员的真实 bare JID
/// 返回 null 表示无法解析（匿名成员或未找到）
typedef GroupMemberResolver = String? Function(String nickname);

/// 消息类型转换器
class MessageMapper {
  /// 将 ImMessage 转换为 flutter_chat_core 的 Message
  ///
  /// 参数:
  /// - imMessage: IM 消息实体
  /// - currentUserId: 当前用户 ID（用于判断消息方向）
  /// - groupMemberResolver: 群成员解析器（可选，用于群聊消息解析真实发送者）
  static chat_core.Message toChatCoreMessage(
    ImMessage imMessage,
    String currentUserId, {
    GroupMemberResolver? groupMemberResolver,
  }) {
    final mappedStatus = _mapToChatCoreStatus(imMessage.status);

    // 计算 isSentByMe：群聊使用解析器，单聊使用存储值
    final effectiveIsSentByMe = _resolveIsSentByMe(
      imMessage,
      currentUserId,
      groupMemberResolver,
    );

    final authorId = effectiveIsSentByMe ? currentUserId : imMessage.fromJid;
    final createdAt = imMessage.timestamp;

    // 根据消息内容类型返回不同的 Message 类型
    switch (imMessage.contentType) {
      case MessageContentType.image:
        // 优化：列表用缩略图，全屏用原图
        // source 优先级：thumbnailUrl > localFilePath > fileUrl
        // - thumbnailUrl: 服务器生成的缩略图（接收的消息）
        // - localFilePath: 本地文件路径（发送中的消息，fileUrl 为空）
        // - fileUrl: 远程原图 URL（上传成功后）
        final thumbnailUrl = imMessage.media?.thumbnailUrl;
        final localFilePath = imMessage.media?.localFilePath;
        final fileUrl = imMessage.media?.fileUrl;
        final source = thumbnailUrl?.isNotEmpty == true
            ? thumbnailUrl!
            : (localFilePath?.isNotEmpty == true ? localFilePath! : (fileUrl ?? ''));
        return chat_core.ImageMessage(
          id: imMessage.id,
          authorId: authorId,
          createdAt: createdAt,
          source: source,
          size: imMessage.media?.fileSize,
          width: imMessage.media?.mediaWidth?.toDouble(),
          height: imMessage.media?.mediaHeight?.toDouble(),
          text: imMessage.body.isNotEmpty ? imMessage.body : null,
          status: mappedStatus,
          metadata: _buildImageMessageMetadata(imMessage),
        );

      case MessageContentType.video:
        // source 优先级：localFilePath > fileUrl
        // - localFilePath: 本地文件路径（发送中的视频）
        // - fileUrl: 远程 URL（上传成功后）
        final videoLocalPath = imMessage.media?.localFilePath;
        final videoFileUrl = imMessage.media?.fileUrl;
        final videoSource = videoLocalPath?.isNotEmpty == true
            ? videoLocalPath!
            : (videoFileUrl ?? '');
        return chat_core.VideoMessage(
          id: imMessage.id,
          authorId: authorId,
          createdAt: createdAt,
          source: videoSource,
          name: imMessage.media?.fileName,
          size: imMessage.media?.fileSize,
          width: imMessage.media?.mediaWidth?.toDouble(),
          height: imMessage.media?.mediaHeight?.toDouble(),
          text: imMessage.body.isNotEmpty ? imMessage.body : null,
          status: mappedStatus,
          metadata: _buildVideoMessageMetadata(imMessage),
        );

      case MessageContentType.audio:
        final audioDuration = imMessage.media?.mediaDuration != null
            ? Duration(milliseconds: imMessage.media!.mediaDuration!)
            : const Duration(seconds: 0);
        // source 优先级：localFilePath > fileUrl
        final audioLocalPath = imMessage.media?.localFilePath;
        final audioFileUrl = imMessage.media?.fileUrl;
        final audioSource = audioLocalPath?.isNotEmpty == true
            ? audioLocalPath!
            : (audioFileUrl ?? '');
        return chat_core.AudioMessage(
          id: imMessage.id,
          authorId: authorId,
          createdAt: createdAt,
          source: audioSource,
          duration: audioDuration,
          size: imMessage.media?.fileSize,
          waveform: imMessage.media?.audioWaveform,
          text: imMessage.body.isNotEmpty ? imMessage.body : null,
          status: mappedStatus,
          metadata: _buildAudioMessageMetadata(imMessage),
        );

      case MessageContentType.file:
        // source 优先级：localFilePath > fileUrl
        final fileLocalPath = imMessage.media?.localFilePath;
        final fileFileUrl = imMessage.media?.fileUrl;
        final fileSource = fileLocalPath?.isNotEmpty == true
            ? fileLocalPath!
            : (fileFileUrl ?? '');
        return chat_core.FileMessage(
          id: imMessage.id,
          authorId: authorId,
          createdAt: createdAt,
          source: fileSource,
          name: imMessage.media?.fileName ?? 'file',
          size: imMessage.media?.fileSize,
          mimeType: imMessage.media?.mimeType,
          status: mappedStatus,
          metadata: _buildFileMessageMetadata(imMessage),
        );

      case MessageContentType.system:
        // 系统消息使用 SystemMessage（如：xxx加入了群聊）
        return chat_core.Message.system(
          id: imMessage.id,
          authorId: authorId,
          createdAt: createdAt,
          text: imMessage.displayBody,
        );

      case MessageContentType.text:
        return chat_core.TextMessage(
          id: imMessage.id,
          authorId: authorId,
          createdAt: createdAt,
          text: imMessage.displayBody,
          status: mappedStatus,
          replyToMessageId: imMessage.reply?.replyToId,
          metadata: _buildTextMessageMetadata(imMessage),
        );
    }
  }

  /// 构建图片消息的 metadata
  ///
  /// 包含：
  /// - 原图 URL（用于全屏预览）
  /// - localFilePath（本地文件路径，优先加载）
  /// - uploadTaskId（用于上传进度追踪，Phase 20 乐观更新）
  /// - isRetracted（撤回状态）
  /// - senderDisplayName（群组消息发送者昵称，用于撤回消息显示）
  static Map<String, dynamic>? _buildImageMessageMetadata(ImMessage imMessage) {
    final metadata = <String, dynamic>{};

    // 群组消息发送者昵称（用于撤回消息显示"XXX撤回了一条消息"）
    if (imMessage.isGroupMessage && imMessage.senderNickname != null) {
      metadata['senderDisplayName'] = imMessage.senderNickname;
    }

    // 远程 URL（本地文件不存在时回退用，全屏预览用）
    if (imMessage.media?.fileUrl != null &&
        imMessage.media!.fileUrl!.isNotEmpty) {
      metadata['fileUrl'] = imMessage.media!.fileUrl;
    }

    // 本地文件路径（优先从本地加载，服务器处理可能有延迟）
    if (imMessage.media?.localFilePath != null) {
      metadata['localFilePath'] = imMessage.media!.localFilePath;
    }

    // Phase 20: uploadTaskId 用于追踪上传状态
    // 使用 message.id 作为上传任务的追踪 ID（不是 MAM stanzaId）
    // 🔧 只有 sending 状态且没有 fileUrl（未上传完成）的消息才显示上传进度
    // 这样即使上传任务记录残留，有 fileUrl 的消息也不会显示上传遮罩
    if (imMessage.status == MessageStatus.sending &&
        (imMessage.media?.fileUrl == null || imMessage.media!.fileUrl.isEmpty)) {
      metadata['uploadTaskId'] = imMessage.id;
    }

    // 撤回状态
    if (imMessage.isRetracted) {
      metadata['isRetracted'] = true;
    }

    return metadata.isNotEmpty ? metadata : null;
  }

  /// 构建视频消息的 metadata
  ///
  /// 包含：远程 URL（回退用）、缩略图 URL、时长、本地文件路径、uploadTaskId、撤回状态、senderDisplayName
  static Map<String, dynamic>? _buildVideoMessageMetadata(ImMessage imMessage) {
    final metadata = <String, dynamic>{};

    // 群组消息发送者昵称（用于撤回消息显示"XXX撤回了一条消息"）
    if (imMessage.isGroupMessage && imMessage.senderNickname != null) {
      metadata['senderDisplayName'] = imMessage.senderNickname;
    }

    // 远程 URL（本地文件不存在时回退用）
    if (imMessage.media?.fileUrl != null &&
        imMessage.media!.fileUrl!.isNotEmpty) {
      metadata['fileUrl'] = imMessage.media!.fileUrl;
    }

    // 缩略图 URL (XEP-0385 SIMS)
    if (imMessage.media?.thumbnailUrl != null) {
      metadata['thumbnailUrl'] = imMessage.media!.thumbnailUrl;
    }

    // 本地缩略图路径（发送中显示，优先级低于远程 URL）
    if (imMessage.media?.localThumbnailPath != null) {
      metadata['localThumbnailPath'] = imMessage.media!.localThumbnailPath;
    }

    // 视频时长（毫秒）
    if (imMessage.media?.mediaDuration != null) {
      metadata['duration'] = imMessage.media!.mediaDuration;
    }

    // 本地文件路径（优先从本地播放，服务器处理可能有延迟）
    if (imMessage.media?.localFilePath != null) {
      metadata['localFilePath'] = imMessage.media!.localFilePath;
    }

    // Phase 20: uploadTaskId 用于追踪上传状态
    // 使用 message.id 作为上传任务的追踪 ID（不是 MAM stanzaId）
    // 🔧 只有 sending 状态且没有 fileUrl（未上传完成）的消息才显示上传进度
    if (imMessage.status == MessageStatus.sending &&
        (imMessage.media?.fileUrl == null || imMessage.media!.fileUrl.isEmpty)) {
      metadata['uploadTaskId'] = imMessage.id;
    }

    // 撤回状态
    if (imMessage.isRetracted) {
      metadata['isRetracted'] = true;
    }

    return metadata.isNotEmpty ? metadata : null;
  }

  /// 构建音频消息的 metadata
  ///
  /// 包含：远程 URL（回退用）、本地文件路径、撤回状态、senderDisplayName
  static Map<String, dynamic>? _buildAudioMessageMetadata(ImMessage imMessage) {
    final metadata = <String, dynamic>{};

    // 群组消息发送者昵称（用于撤回消息显示"XXX撤回了一条消息"）
    if (imMessage.isGroupMessage && imMessage.senderNickname != null) {
      metadata['senderDisplayName'] = imMessage.senderNickname;
    }

    // 远程 URL（本地文件不存在时回退用）
    if (imMessage.media?.fileUrl != null &&
        imMessage.media!.fileUrl!.isNotEmpty) {
      metadata['fileUrl'] = imMessage.media!.fileUrl;
    }

    // 本地文件路径（优先从本地播放，服务器处理可能有延迟）
    if (imMessage.media?.localFilePath != null) {
      metadata['localFilePath'] = imMessage.media!.localFilePath;
    }

    // 撤回状态
    if (imMessage.isRetracted) {
      metadata['isRetracted'] = true;
    }

    return metadata.isNotEmpty ? metadata : null;
  }

  /// 构建文件消息的 metadata
  ///
  /// 包含：远程 URL（回退用）、本地文件路径、撤回状态、senderDisplayName
  static Map<String, dynamic>? _buildFileMessageMetadata(ImMessage imMessage) {
    final metadata = <String, dynamic>{};

    // 群组消息发送者昵称（用于撤回消息显示"XXX撤回了一条消息"）
    if (imMessage.isGroupMessage && imMessage.senderNickname != null) {
      metadata['senderDisplayName'] = imMessage.senderNickname;
    }

    // 远程 URL（本地文件不存在时回退用）
    if (imMessage.media?.fileUrl != null &&
        imMessage.media!.fileUrl!.isNotEmpty) {
      metadata['fileUrl'] = imMessage.media!.fileUrl;
    }

    // 本地文件路径（优先从本地打开，服务器处理可能有延迟）
    if (imMessage.media?.localFilePath != null) {
      metadata['localFilePath'] = imMessage.media!.localFilePath;
    }

    // 撤回状态
    if (imMessage.isRetracted) {
      metadata['isRetracted'] = true;
    }

    return metadata.isNotEmpty ? metadata : null;
  }

  /// 构建文本消息的 metadata
  static Map<String, dynamic>? _buildTextMessageMetadata(ImMessage imMessage) {
    final metadata = <String, dynamic>{};

    // 群组消息发送者昵称
    if (imMessage.isGroupMessage && imMessage.senderNickname != null) {
      metadata['senderDisplayName'] = imMessage.senderNickname;
    }

    // 回复信息
    if (imMessage.isReplyMessage) {
      metadata['replyToBody'] = imMessage.reply?.replyToBody;
      metadata['replyToSenderName'] = imMessage.reply?.replyToSenderName;
    }

    // 编辑/撤回状态
    if (imMessage.isEdited) {
      metadata['isEdited'] = true;
      if (imMessage.lastEditedAt != null) {
        metadata['lastEditedAt'] =
            imMessage.lastEditedAt!.millisecondsSinceEpoch;
      }
    }

    if (imMessage.isRetracted) {
      metadata['isRetracted'] = true;
    }

    return metadata.isNotEmpty ? metadata : null;
  }

  /// 将 ImMessage 的 MessageStatus 映射到 flutter_chat_core 的 MessageStatus
  static chat_core.MessageStatus? _mapToChatCoreStatus(MessageStatus status) {
    switch (status) {
      case MessageStatus.sending:
      case MessageStatus.pendingSend:
        return chat_core.MessageStatus.sending;
      case MessageStatus.sent:
        return chat_core.MessageStatus.sent;
      case MessageStatus.delivered:
        return chat_core.MessageStatus.delivered;
      case MessageStatus.read:
        return chat_core.MessageStatus.seen;
      case MessageStatus.failed:
        return chat_core.MessageStatus.error;
    }
  }

  /// 批量转换 ImMessage 列表为 flutter_chat_core 的 Message 列表
  ///
  /// 自动过滤不应显示的消息（空消息、系统控制消息）
  ///
  /// [groupMemberResolver] - 群成员解析器，用于群聊消息判断 isSentByMe
  static List<chat_core.Message> toChatCoreMessages(
    List<ImMessage> imMessages,
    String currentUserId, {
    GroupMemberResolver? groupMemberResolver,
  }) {
    return imMessages
        .where((msg) => _shouldDisplayMessage(msg))
        .map((msg) => toChatCoreMessage(
              msg,
              currentUserId,
              groupMemberResolver: groupMemberResolver,
            ))
        .toList();
  }

  /// 解析消息是否由当前用户发送
  ///
  /// 群聊消息处理逻辑:
  /// 1. 从消息中获取 senderNickname（occupant JID 的 resource 部分）
  /// 2. 通过 groupMemberResolver 查找该 nickname 对应的真实 bare JID
  /// 3. 如果找到，比较真实 JID 与 currentUserId
  /// 4. 如果找不到（匿名成员或未同步），返回 false（显示为他人消息）
  ///
  /// 单聊消息直接使用存储的 isSentByMe 值
  static bool _resolveIsSentByMe(
    ImMessage imMessage,
    String currentUserId,
    GroupMemberResolver? groupMemberResolver,
  ) {
    // 🔧 修复：currentUserId 为空时（连接断开/登出），直接使用存储值
    // 避免后续 JidHelper.getJidLocalpart('') 抛出 ArgumentError
    if (currentUserId.isEmpty) {
      return imMessage.isSentByMe;
    }

    // 非群聊消息：直接使用存储值
    if (!imMessage.isGroupMessage) {
      return imMessage.isSentByMe;
    }

    // 群聊消息：如果没有解析器，使用存储值（fallback）
    if (groupMemberResolver == null) {
      return imMessage.isSentByMe;
    }

    // 获取发送者昵称
    final senderNickname = imMessage.senderNickname;
    if (senderNickname == null || senderNickname.isEmpty) {
      return imMessage.isSentByMe;
    }

    // 通过解析器获取真实 bare JID
    final resolvedBareJid = groupMemberResolver(senderNickname);

    if (resolvedBareJid == null) {
      // 无法解析时，fallback：直接从 fromJid 提取 occupant resource 对比
      // fromJid 格式：room@conference/nickname (如 class61@conference.domain/user70)
      // currentUserId 格式：user70@domain
      // 对比：nickname (user70) == localpart (user70)

      // 🔧 修复：检查 fromJid 是否为空，避免 JidHelper 抛出 ArgumentError
      if (imMessage.fromJid.isEmpty) {
        return imMessage.isSentByMe;
      }

      final occupantResource = JidHelper.getJidResource(imMessage.fromJid);
      final currentUserLocalpart = JidHelper.getJidLocalpart(currentUserId);

      if (occupantResource != null && currentUserLocalpart != null) {
        return occupantResource.toLowerCase() == currentUserLocalpart.toLowerCase();
      }

      // 如果连 fromJid 都无法解析，使用存储值 fallback
      return imMessage.isSentByMe;
    }

    // 比较真实 JID 与当前用户（忽略大小写）
    return resolvedBareJid.toLowerCase() == currentUserId.toLowerCase();
  }

  /// 判断消息是否应该显示在 UI 中
  static bool _shouldDisplayMessage(ImMessage message) {
    // 过滤空消息
    if (message.body.trim().isEmpty && message.media == null) {
      return false;
    }

    // 过滤特殊类型消息
    if (message.type == 'headline' || message.type == 'error') {
      return false;
    }

    return true;
  }

  /// 创建 User 对象（辅助方法）
  static chat_core.User createUser(
    String id, {
    String? displayName,
    String? avatarUrl,
  }) {
    return chat_core.User(
      id: id,
      name: displayName,
      imageSource: avatarUrl,
    );
  }
}
