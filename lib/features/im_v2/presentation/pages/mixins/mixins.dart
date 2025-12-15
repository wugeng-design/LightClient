/// ChatDetailPage Mixins
///
/// Phase 12 架构设计：将功能分离为独立的 Mixin
/// Phase 优化: 代码拆分重构 (2025-12-07)
///
/// 使用方式：
/// ```dart
/// import 'mixins/mixins.dart';
///
/// class _ChatDetailPageState extends ChatDetailStateBase
///     with ChatPaginationMixin, ChatTypingStateMixin, ChatDraftMixin,
///          ChatMessageActionsMixin, ChatMultiSelectMixin,
///          ChatScrollModeMixin, ChatMessageListMixin,
///          ChatEventHandlersMixin {
///   // 主页面逻辑（<300行）
/// }
/// ```
export 'chat_detail_base.dart';
export 'chat_pagination_mixin.dart';
export 'chat_typing_state_mixin.dart';
export 'chat_draft_mixin.dart';
export 'chat_message_actions_mixin.dart';
export 'chat_multi_select_mixin.dart';
export 'chat_scroll_mode_mixin.dart';
export 'chat_message_list_mixin.dart';
export 'chat_builders_factory.dart';
export 'message_bubble_builders.dart';
export 'chat_event_handlers_mixin.dart';
