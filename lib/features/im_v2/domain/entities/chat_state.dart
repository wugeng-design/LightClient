/// 聊天状态枚举（XEP-0085: Chat State Notifications）
///
/// 定义用户在聊天中的活动状态

/// 聊天状态枚举
///
/// 符合XEP-0085规范的5种聊天状态
enum ChatState {
  /// 活跃状态
  ///
  /// 用户正在积极参与对话
  /// 触发条件：用户发送消息、接收并关注消息
  active,

  /// 正在输入
  ///
  /// 用户正在撰写消息
  /// 触发条件：用户在输入框中输入文字
  composing,

  /// 暂停输入
  ///
  /// 用户停止输入但未离开聊天
  /// 触发条件：用户停止输入超过一定时间（通常30秒）
  paused,

  /// 不活跃
  ///
  /// 用户在聊天窗口中但长时间未活动
  /// 触发条件：用户在聊天中长时间无操作（通常2分钟）
  inactive,

  /// 离开
  ///
  /// 用户离开了聊天窗口
  /// 触发条件：用户关闭聊天窗口或切换到其他聊天
  gone,
}

/// ChatState扩展方法
extension ChatStateExtension on ChatState {
  /// 获取XEP-0085标准的XML标签名
  String get tagName {
    switch (this) {
      case ChatState.active:
        return 'active';
      case ChatState.composing:
        return 'composing';
      case ChatState.paused:
        return 'paused';
      case ChatState.inactive:
        return 'inactive';
      case ChatState.gone:
        return 'gone';
    }
  }

  /// 从XML标签名解析ChatState
  static ChatState? fromTagName(String tagName) {
    switch (tagName.toLowerCase()) {
      case 'active':
        return ChatState.active;
      case 'composing':
        return ChatState.composing;
      case 'paused':
        return ChatState.paused;
      case 'inactive':
        return ChatState.inactive;
      case 'gone':
        return ChatState.gone;
      default:
        return null;
    }
  }

  /// 获取用户友好的中文描述
  String get displayName {
    switch (this) {
      case ChatState.active:
        return '活跃';
      case ChatState.composing:
        return '正在输入...';
      case ChatState.paused:
        return '暂停输入';
      case ChatState.inactive:
        return '不活跃';
      case ChatState.gone:
        return '已离开';
    }
  }

  /// 判断状态是否表示用户正在输入
  bool get isTyping => this == ChatState.composing;

  /// 判断状态是否表示用户在线
  bool get isOnline => this != ChatState.gone;
}
