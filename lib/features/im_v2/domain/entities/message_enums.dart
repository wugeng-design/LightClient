/// 消息相关枚举定义
///
/// 包含消息状态和内容类型的枚举

/// 消息状态枚举
enum MessageStatus {
  /// 发送中（本地创建，等待发送）
  sending,

  /// 已发送（成功发送到服务器）
  sent,

  /// 已送达（对方收到消息，需要服务器支持）
  delivered,

  /// 已读（对方已读消息，需要XEP-0333支持）
  read,

  /// 发送失败
  failed,
}

/// 消息内容类型枚举
enum MessageContentType {
  /// 纯文本消息
  text,

  /// 图片消息
  image,

  /// 文件消息
  file,

  /// 音频消息
  audio,

  /// 视频消息
  video,

  /// 系统消息（如：xxx加入了群聊）
  system,
}
