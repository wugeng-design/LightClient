import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../../shared/widgets/overlay/overlay.dart';
import '../../providers/mock/mock_conversation_provider.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/business/conversation_tile.dart';

/// ConversationTile 组件验证页面
///
/// 用于开发时快速验证 ConversationTile 的各种状态
class ConversationTileDemoPage extends ConsumerWidget {
  const ConversationTileDemoPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    // ignore: deprecated_member_use_from_same_package
    final conversations = ref.watch(mockConversationProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('ConversationTile 验证'),
        backgroundColor: colors.surface,
      ),
      body: ListView.separated(
        itemCount: conversations.length,
        separatorBuilder: (context, index) => Divider(
          height: 1,
          color: colors.divider,
        ),
        itemBuilder: (context, index) {
          final conversation = conversations[index];
          return ConversationTile(
            conversation: conversation,
            onTap: () {
              AppToast.info(context, '点击了: ${conversation.name}');
            },
          );
        },
      ),
    );
  }
}
