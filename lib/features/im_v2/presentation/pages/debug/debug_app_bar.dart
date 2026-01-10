/// Debug 页面 AppBar 组件
///
/// 显示连接状态、错误计数、操作按钮
library;

import 'package:flutter/material.dart' hide ConnectionState;

import 'package:arise_edx/features/im_v2/domain/events/im_event.dart'
    show ConnectionState;
import 'package:arise_edx/features/im_v2/presentation/providers/connection/connection_provider.dart'
    show ImConnectionState;
import 'package:arise_edx/features/im_v2/presentation/providers/conversation/transient_state_provider.dart';

/// Debug AppBar 组件
class DebugAppBar extends StatelessWidget implements PreferredSizeWidget {
  const DebugAppBar({
    super.key,
    required this.connectionState,
    required this.transientState,
    required this.onShowErrors,
    required this.onReconnect,
    required this.onDisconnect,
    this.onClearDatabase,
  });

  final ImConnectionState connectionState;
  final ImTransientState transientState;
  final VoidCallback onShowErrors;
  final VoidCallback onReconnect;
  final VoidCallback onDisconnect;
  final VoidCallback? onClearDatabase;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: const Text('IM V2 Debug (New Providers)'),
      actions: [
        // 连接状态指示
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Center(
            child: Row(
              children: [
                Icon(
                  Icons.circle,
                  size: 12,
                  color: _getConnectionColor(connectionState.status),
                ),
                const SizedBox(width: 4),
                Text(
                  _getConnectionText(connectionState),
                  style: const TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        // 错误计数
        if (transientState.errorCount > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Badge(
              label: Text('${transientState.errorCount}'),
              child: IconButton(
                icon: const Icon(Icons.error_outline),
                onPressed: onShowErrors,
                tooltip: '查看错误详情',
              ),
            ),
          ),
        // 清理数据库按钮
        IconButton(
          icon: const Icon(Icons.delete_forever, color: Colors.red),
          onPressed: onClearDatabase,
          tooltip: '清理数据库',
        ),
        // 操作按钮
        if (connectionState.status == ConnectionState.disconnected ||
            connectionState.status == ConnectionState.error)
          TextButton(onPressed: onReconnect, child: const Text('重连')),
        if (connectionState.isConnected)
          TextButton(onPressed: onDisconnect, child: const Text('断开')),
      ],
    );
  }

  Color _getConnectionColor(ConnectionState status) {
    switch (status) {
      case ConnectionState.connected:
        return Colors.green;
      case ConnectionState.connecting:
      case ConnectionState.reconnecting:
        return Colors.orange;
      case ConnectionState.error:
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _getConnectionText(ImConnectionState state) {
    if (state.isReconnecting && state.reconnectAttempts > 0) {
      return 'reconnecting (${state.reconnectAttempts}/2)';
    }
    return state.status.toString().split('.').last;
  }
}
