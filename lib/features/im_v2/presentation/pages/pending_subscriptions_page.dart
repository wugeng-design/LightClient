/// 待审批订阅请求页面
///
/// 显示所有待处理的好友订阅请求
/// - 列表展示待审批用户
/// - 提供批准/拒绝操作
/// - 支持批量批准
///
/// 注意：此页面仅在 DEBUG 模式下显示（kImDebugBypassPermissions=true）
/// PRODUCTION 模式下订阅请求会自动处理
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/features/im_v2/core/jid_helper.dart';
import 'package:arise_edx/shared/widgets/overlay/overlay.dart';
import 'package:arise_edx/features/im_v2/data/coordinators/subscription_handler.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/subscription_provider.dart';
import 'package:arise_edx/features/im_v2/presentation/theme/im_design_tokens.dart';

/// 待审批订阅请求页面
class PendingSubscriptionsPage extends ConsumerWidget {
  const PendingSubscriptionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final pendingAsync = ref.watch(pendingSubscriptionsProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: const Text('好友请求'),
        backgroundColor: colors.surface,
        elevation: 0,
        actions: [
          // 批量批准按钮
          pendingAsync.maybeWhen(
            data: (list) => list.isNotEmpty
                ? TextButton(
                    onPressed: () => _approveAll(context, ref),
                    child: Text(
                      '全部通过',
                      style: TextStyle(color: colors.primary),
                    ),
                  )
                : null,
            orElse: () => null,
          ) ?? const SizedBox.shrink(),
        ],
      ),
      body: pendingAsync.when(
        data: (list) => _buildContent(context, ref, list, colors),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => _buildError(context, error, colors),
      ),
    );
  }

  /// 构建内容
  Widget _buildContent(
    BuildContext context,
    WidgetRef ref,
    List<PendingSubscription> list,
    ImColorScheme colors,
  ) {
    if (list.isEmpty) {
      return _buildEmpty(colors);
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: list.length,
      separatorBuilder: (_, __) => Divider(
        height: 1,
        indent: 72,
        color: colors.divider,
      ),
      itemBuilder: (context, index) {
        final request = list[index];
        return _buildRequestItem(context, ref, request, colors);
      },
    );
  }

  /// 构建空状态
  Widget _buildEmpty(ImColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.person_add_disabled,
            size: 64,
            color: colors.textSecondary.withOpacity(0.5),
          ),
          const SizedBox(height: 16),
          Text(
            '暂无好友请求',
            style: TextStyle(
              fontSize: 16,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'DEBUG 模式：订阅请求会显示在这里',
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary.withOpacity(0.7),
            ),
          ),
        ],
      ),
    );
  }

  /// 构建错误状态
  Widget _buildError(BuildContext context, Object error, ImColorScheme colors) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.error_outline, size: 48, color: colors.error),
          const SizedBox(height: 16),
          Text(
            '加载失败',
            style: TextStyle(color: colors.error),
          ),
          const SizedBox(height: 8),
          Text(
            error.toString(),
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 构建请求项
  Widget _buildRequestItem(
    BuildContext context,
    WidgetRef ref,
    PendingSubscription request,
    ImColorScheme colors,
  ) {
    final userId = JidHelper.getJidLocalpart(request.userBareJid) ?? '未知用户';
    final timeAgo = _formatTimeAgo(request.receivedAt);

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: CircleAvatar(
        backgroundColor: colors.primary.withOpacity(0.1),
        child: Text(
          userId.isNotEmpty ? userId[0].toUpperCase() : '?',
          style: TextStyle(
            color: colors.primary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      title: Text(
        '用户 $userId',
        style: TextStyle(
          fontWeight: FontWeight.w500,
          color: colors.textPrimary,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            request.userBareJid,
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary,
            ),
          ),
          Text(
            '请求订阅你的在线状态 · $timeAgo',
            style: TextStyle(
              fontSize: 12,
              color: colors.textSecondary.withOpacity(0.7),
            ),
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 拒绝按钮
          IconButton(
            icon: Icon(Icons.close, color: colors.error),
            onPressed: () => _denyRequest(context, ref, request.userBareJid),
            tooltip: '拒绝',
          ),
          // 批准按钮
          IconButton(
            icon: Icon(Icons.check, color: colors.primary),
            onPressed: () => _approveRequest(context, ref, request.userBareJid),
            tooltip: '同意',
          ),
        ],
      ),
    );
  }

  /// 格式化时间
  String _formatTimeAgo(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1) {
      return '刚刚';
    } else if (diff.inMinutes < 60) {
      return '${diff.inMinutes}分钟前';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}小时前';
    } else {
      return '${diff.inDays}天前';
    }
  }

  /// 批准请求
  void _approveRequest(BuildContext context, WidgetRef ref, String bareJid) {
    ref.read(subscriptionActionsProvider).approve(bareJid);
    AppToast.success(context, '已同意 ${JidHelper.getJidLocalpart(bareJid)} 的请求');
  }

  /// 拒绝请求
  void _denyRequest(BuildContext context, WidgetRef ref, String bareJid) {
    ref.read(subscriptionActionsProvider).deny(bareJid);
    AppToast.info(context, '已拒绝 ${JidHelper.getJidLocalpart(bareJid)} 的请求');
  }

  /// 批准所有请求
  void _approveAll(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认'),
        content: const Text('确定要通过所有好友请求吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              ref.read(subscriptionActionsProvider).approveAll();
              AppToast.success(context, '已通过所有请求');
            },
            child: const Text('确定'),
          ),
        ],
      ),
    );
  }
}
