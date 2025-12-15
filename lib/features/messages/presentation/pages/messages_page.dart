import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../im_v2/presentation/pages/conversation_list_page.dart';

/// 消息页面 - 聊天会话管理中心
///
/// 使用 IM v2 的会话列表页面
class MessagesPage extends ConsumerWidget {
  const MessagesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const ConversationListPage();
  }
}
