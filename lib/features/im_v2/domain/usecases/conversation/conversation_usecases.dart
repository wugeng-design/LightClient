/// 会话管理 UseCases
///
/// 包含会话相关的业务操作:
/// - 置顶/取消置顶
/// - 免打扰设置
/// - 新消息处理
/// - 标记已读
/// - 删除会话
/// - 刷新最后消息
library;

export 'pin_conversation_use_case.dart';
export 'toggle_mute_conversation_use_case.dart';
export 'handle_new_message_use_case.dart';
export 'mark_conversation_read_use_case.dart';
export 'delete_conversation_use_case.dart';
export 'refresh_last_message_use_case.dart';
