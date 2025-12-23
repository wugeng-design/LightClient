/// Debug 功能 - Stub 实现（Release/审核模式）
///
/// 这些是空实现，确保 Release 和审核构建中不包含 debug 代码。
/// 通过条件导出，debug 代码在编译时被完全排除。
library;

import 'package:flutter/material.dart';

// =============================================================================
// Debug 页面 Stubs
// =============================================================================

/// Auth Debug 页面 - Stub
class AuthDebugPage extends StatelessWidget {
  const AuthDebugPage({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// IM Debug 页面 - Stub
class ImDebugPageV2 extends StatelessWidget {
  const ImDebugPageV2({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// 未读消息 Debug 页面 - Stub
class DebugUnreadMessagesPage extends StatelessWidget {
  const DebugUnreadMessagesPage({
    super.key,
    required String conversationBareJid,
    required String conversationName,
    required int unreadCount,
  });

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// 群成员 Debug 页面 - Stub
class GroupMemberDebugPage extends StatelessWidget {
  const GroupMemberDebugPage({
    super.key,
    required dynamic member,
    required String groupBareJid,
  });

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

// =============================================================================
// Debug 对话框/方法 Stubs
// =============================================================================

/// 显示头像 Debug 对话框 - Stub（空操作）
void showAvatarDebugDialog({
  required BuildContext context,
  required String authorId,
  String? nickname,
  String? resolvedBareJid,
  dynamic matchedMember,
  required String matchStatus,
}) {
  // No-op in release/review mode
}

/// 显示 Debug 信息对话框 - Stub（空操作）
void showDebugInfoDialog({
  required BuildContext context,
  required String title,
  required Map<String, dynamic> info,
}) {
  // No-op in release/review mode
}
