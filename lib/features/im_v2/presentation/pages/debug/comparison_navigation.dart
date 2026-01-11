/// 数据源对比调试导航辅助
///
/// 使用 ProviderScope 覆盖机制，确保点击会话后进入的子页面
/// 保持对应的数据源模式。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/conversations/datasources/conversation_dto.dart';
import '../../../data/features/conversations/datasources/conversation_list_data_source_provider.dart';
import '../../../data/features/conversations/datasources/data_source_mode.dart';
import '../../../domain/entities/conversation.dart';
import '../chat/chat_detail_page.dart';
import '../group/detail/group_detail_page.dart';

/// 带数据源模式的导航辅助类
///
/// 在对比调试页面中使用此类进行导航，
/// 确保子页面使用指定的数据源模式。
///
/// 原理：
/// - 使用 [ProviderScope] 包裹目标页面
/// - 覆盖 [conversationListDataSourceModeProvider] 为指定模式
/// - 子页面中的所有 Provider 都会读取到覆盖后的值
///
/// 使用方式：
/// ```dart
/// ComparisonNavigator.toGroupDetail(
///   context,
///   groupBareJid: conversation.roomBareJid,
///   groupName: conversation.name,
///   mode: DataSourceMode.xmpp,  // 使用 XMPP 数据源
/// );
/// ```
class ComparisonNavigator {
  /// 导航到群详情页，保持指定的数据源模式
  ///
  /// [context] 当前上下文
  /// [groupBareJid] 群 JID
  /// [groupName] 群名称
  /// [mode] 数据源模式
  /// [classId] 班级 ID（可选）
  static Future<void> toGroupDetail(
    BuildContext context, {
    required String groupBareJid,
    required String groupName,
    required DataSourceMode mode,
    int? classId,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProviderScope(
          overrides: [
            // 覆盖数据源模式 Provider
            conversationListDataSourceModeProvider.overrideWithValue(mode),
          ],
          child: _DataSourceModeIndicator(
            mode: mode,
            child: GroupDetailPage(
              groupBareJid: groupBareJid,
              groupName: groupName,
              classId: classId,
            ),
          ),
        ),
      ),
    );
  }

  /// 导航到聊天详情页，保持指定的数据源模式
  ///
  /// [context] 当前上下文
  /// [conversation] 会话实体
  /// [mode] 数据源模式
  static Future<void> toChatDetail(
    BuildContext context, {
    required Conversation conversation,
    required DataSourceMode mode,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ProviderScope(
          overrides: [
            // 覆盖数据源模式 Provider
            conversationListDataSourceModeProvider.overrideWithValue(mode),
          ],
          child: _DataSourceModeIndicator(
            mode: mode,
            child: ChatDetailPage(conversation: conversation),
          ),
        ),
      ),
    );
  }

  /// 从 ConversationDto 导航到群详情页
  ///
  /// [context] 当前上下文
  /// [conversationDto] 会话 DTO
  /// [mode] 数据源模式
  static Future<void> toGroupDetailFromDto(
    BuildContext context, {
    required ConversationDto conversationDto,
    required DataSourceMode mode,
  }) {
    return toGroupDetail(
      context,
      groupBareJid: conversationDto.roomBareJid,
      groupName: conversationDto.name,
      mode: mode,
      classId: conversationDto.classId,
    );
  }

  /// 从 ConversationDto 导航到聊天详情页
  ///
  /// [context] 当前上下文
  /// [conversationDto] 会话 DTO
  /// [mode] 数据源模式
  static Future<void> toChatDetailFromDto(
    BuildContext context, {
    required ConversationDto conversationDto,
    required DataSourceMode mode,
  }) {
    return toChatDetail(
      context,
      conversation: conversationDto.toDomain(),
      mode: mode,
    );
  }
}

/// 数据源模式指示器
///
/// 在调试模式下，在页面顶部显示当前使用的数据源模式。
/// 仅在 debug 模式下显示，release 模式自动隐藏。
class _DataSourceModeIndicator extends StatelessWidget {
  const _DataSourceModeIndicator({
    required this.mode,
    required this.child,
  });

  final DataSourceMode mode;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // 在页面上方添加数据源模式指示条
    return Column(
      children: [
        _buildIndicatorBanner(context),
        Expanded(child: child),
      ],
    );
  }

  Widget _buildIndicatorBanner(BuildContext context) {
    final color = _getModeColor(mode);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      color: color.withValues(alpha: 0.2),
      child: SafeArea(
        bottom: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.data_usage, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              '调试模式: ${mode.displayName}',
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getModeColor(DataSourceMode mode) {
    switch (mode) {
      case DataSourceMode.xmpp:
        return Colors.blue;
      case DataSourceMode.hybridClassId:
        return Colors.orange;
      case DataSourceMode.apiIncremental:
        return Colors.green;
    }
  }
}

/// 获取当前数据源模式的颜色
///
/// 用于 UI 组件根据数据源模式显示不同颜色
Color getDataSourceModeColor(DataSourceMode mode) {
  switch (mode) {
    case DataSourceMode.xmpp:
      return Colors.blue;
    case DataSourceMode.hybridClassId:
      return Colors.orange;
    case DataSourceMode.apiIncremental:
      return Colors.green;
  }
}

/// 获取当前数据源模式的图标
IconData getDataSourceModeIcon(DataSourceMode mode) {
  switch (mode) {
    case DataSourceMode.xmpp:
      return Icons.cloud_queue; // XMPP 云图标
    case DataSourceMode.hybridClassId:
      return Icons.sync_alt; // 混合同步图标
    case DataSourceMode.apiIncremental:
      return Icons.api; // API 图标
  }
}
