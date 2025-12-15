/// 消息输入相关数据模型
///
/// 包含：
/// - EditingMessageInfo: 编辑消息信息
/// - ReplyingMessageInfo: 回复消息信息
/// - MentionableMember: 可提及的成员数据
/// - MentionDetectionResult: @提及检测结果
library;

/// Phase 14: 编辑消息信息
///
/// 用于传递正在编辑的消息详情给 MessageInputArea
class EditingMessageInfo {
  /// 消息 ID
  final String messageId;

  /// 原始消息内容
  final String originalText;

  const EditingMessageInfo({
    required this.messageId,
    required this.originalText,
  });
}

/// Phase 14.3: 回复消息信息
///
/// 用于传递正在回复的消息详情给 MessageInputArea
class ReplyingMessageInfo {
  /// 消息 ID
  final String messageId;

  /// 发送者名称
  final String senderName;

  /// 消息内容（用于预览）
  final String messageBody;

  const ReplyingMessageInfo({
    required this.messageId,
    required this.senderName,
    required this.messageBody,
  });
}

// ===========================================================================
// Phase 13: @提及相关数据模型
// ===========================================================================

/// 可提及的成员数据
///
/// 用于群聊中的 @提及功能
class MentionableMember {
  const MentionableMember({
    required this.userBareJid,
    required this.nickname,
    this.avatarUrl,
  });

  /// 用户 bareJid（不含 resource 部分）
  ///
  /// 例如: `user@server.com`（不是 `user@server.com/mobile`）
  final String userBareJid;

  /// 昵称 (显示名 + 插入到消息中)
  final String nickname;

  /// 头像 URL
  final String? avatarUrl;
}

/// @提及检测结果
///
/// 表示当前输入框中 @提及的状态
class MentionDetectionResult {
  const MentionDetectionResult({
    required this.isActive,
    required this.query,
    required this.startIndex,
  });

  /// 是否正在输入 @提及
  final bool isActive;

  /// @ 后面的查询文本
  final String query;

  /// @ 符号的位置索引
  final int startIndex;

  /// 空结果 (没有检测到 @)
  static const empty = MentionDetectionResult(
    isActive: false,
    query: '',
    startIndex: -1,
  );
}
