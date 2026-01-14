/// IM Debug 工具页面
///
/// 简化版，仅保留数据清理和设置功能
/// - 清理 IM 数据库
/// - Debug 设置开关
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:arise_edx/core/storage/storage_manager.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_debug_settings.dart';
import 'package:arise_edx/features/im_v2/core/logging/im_logger.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart' show apiCallMetricsProvider;
import 'package:arise_edx/shared/widgets/overlay/overlay.dart';

import '../../domain/events/im_event.dart' as im;
import 'debug/data_source_comparison_page.dart';
import 'debug/debug_lifecycle_panel.dart';
import 'debug/debug_metrics_panel.dart' show DebugApiMetricsPanel;
import 'debug/debug_server_capabilities_panel.dart';
import 'debug/im_api_test_page.dart';
import '../providers/connection/connection_provider.dart';
import '../providers/connection/im_module_provider.dart';
import '../providers/user/im_session_provider.dart';

/// IM Debug 工具页面
class ImDebugPageV2 extends ConsumerStatefulWidget {
  const ImDebugPageV2({super.key});

  @override
  ConsumerState<ImDebugPageV2> createState() => _ImDebugPageV2State();
}

class _ImDebugPageV2State extends ConsumerState<ImDebugPageV2> {
  bool _destructiveMigrationEnabled = false;
  bool _autoLoginEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadDebugSettings();
  }

  Future<void> _loadDebugSettings() async {
    await ImDebugSettings.initialize();
    if (mounted) {
      setState(() {
        _destructiveMigrationEnabled =
            ImDebugSettings.destructiveMigrationEnabled;
        _autoLoginEnabled = ImDebugSettings.autoLoginEnabled;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final connectionState = ref.watch(connectionProvider);
    final session = ref.watch(imSessionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('IM Debug 工具'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 连接状态信息
          _buildStatusCard(connectionState, session),
          const SizedBox(height: 16),

          // 生命周期监控面板
          const Card(
            child: DebugLifecyclePanel(),
          ),
          const SizedBox(height: 16),

          // v2 API 调用监控面板
          Card(
            child: DebugApiMetricsPanel(
              apiMetrics: ref.watch(apiCallMetricsProvider),
              onReset: () {
                ref.read(apiCallMetricsProvider).reset();
                setState(() {});
              },
            ),
          ),
          const SizedBox(height: 16),

          // 服务器能力检测面板
          if (session != null) _buildServerCapabilitiesCard(session),
          if (session != null) const SizedBox(height: 16),

          // Debug 设置
          _buildSettingsCard(),
          const SizedBox(height: 16),

          // 调试工具
          _buildDebugToolsCard(),
          const SizedBox(height: 16),

          // 数据清理
          _buildCleanupCard(),
        ],
      ),
    );
  }

  /// 状态信息卡片
  Widget _buildStatusCard(ImConnectionState connectionState, ImSession? session) {
    final statusColor = switch (connectionState.status) {
      im.ConnectionState.connected => Colors.green,
      im.ConnectionState.connecting || im.ConnectionState.reconnecting => Colors.orange,
      im.ConnectionState.error => Colors.red,
      _ => Colors.grey,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.info_outline),
                const SizedBox(width: 8),
                const Text(
                  '连接状态',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _buildInfoRow('状态', connectionState.status.name, color: statusColor),
            if (session != null) ...[
              _buildInfoRow('用户 ID', '${session.userId}'),
              _buildInfoRow('用户 JID', session.userBareJid),
            ],
            if (connectionState.connectedJid != null)
              _buildInfoRow('连接 JID', connectionState.connectedJid!),
            if (connectionState.errorMessage != null)
              _buildInfoRow('错误', connectionState.errorMessage!, isError: true),
          ],
        ),
      ),
    );
  }

  /// 服务器能力检测卡片
  Widget _buildServerCapabilitiesCard(ImSession session) {
    // 从 userBareJid 提取服务器 JID
    final serverJid = session.userBareJid.split('@').lastOrNull ?? '';
    if (serverJid.isEmpty) return const SizedBox.shrink();

    // 获取 EventBus 和 SendCoordinator
    final eventBus = ref.watch(imEventBusProvider);
    final sendCoordinator = ref.watch(imSendCoordinatorProvider);

    if (eventBus == null || sendCoordinator == null) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('IM 模块未初始化'),
        ),
      );
    }

    return Card(
      child: DebugServerCapabilitiesPanel(
        serverJid: serverJid,
        onQueryServer: (targetJid) => sendCoordinator.queryDiscoInfo(targetJid),
        eventStream: eventBus.stream,
      ),
    );
  }

  /// 设置卡片
  Widget _buildSettingsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.settings),
                const SizedBox(width: 8),
                const Text(
                  'Debug 设置',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              secondary: const Icon(Icons.login, color: Colors.blue),
              title: const Text('IM 自动登录'),
              subtitle: const Text('Auth 登录后自动连接 IM'),
              value: _autoLoginEnabled,
              onChanged: (value) async {
                await ImDebugSettings.setAutoLoginEnabled(value);
                setState(() {
                  _autoLoginEnabled = value;
                });
                if (mounted) {
                  AppToast.success(
                    context,
                    value ? '已启用自动登录' : '已禁用自动登录',
                  );
                }
              },
            ),
            SwitchListTile(
              secondary: const Icon(Icons.warning_amber, color: Colors.orange),
              title: const Text('Schema 变化时清空数据库'),
              subtitle: const Text('数据库版本变化时自动删库重建'),
              value: _destructiveMigrationEnabled,
              onChanged: (value) async {
                await ImDebugSettings.setDestructiveMigrationEnabled(value);
                setState(() {
                  _destructiveMigrationEnabled = value;
                });
                if (mounted) {
                  AppToast.success(
                    context,
                    value ? '已启用，下次启动生效' : '已禁用',
                  );
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  /// 调试工具卡片
  Widget _buildDebugToolsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.bug_report, color: Colors.purple),
                const SizedBox(width: 8),
                const Text(
                  '调试工具',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.compare_arrows, color: Colors.blue),
              title: const Text('数据源对比'),
              subtitle: const Text('同时查看 XMPP/Hybrid/API 三种数据源'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const DataSourceComparisonPage(),
                ),
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.api, color: Colors.green),
              title: const Text('API 接口测试'),
              subtitle: const Text('测试 IM API 请求和响应'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const ImApiTestPage(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 清理卡片
  Widget _buildCleanupCard() {
    final session = ref.watch(imSessionProvider);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.delete_sweep, color: Colors.red),
                const SizedBox(width: 8),
                const Text(
                  '数据清理',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ListTile(
              leading: const Icon(Icons.delete_forever, color: Colors.red),
              title: const Text('清理当前用户 IM 数据'),
              subtitle: Text(session != null
                  ? '将删除 ${session.userBareJid} 的所有数据'
                  : '需要先登录'),
              enabled: session != null,
              onTap: session != null
                  ? () => _clearDatabase(session.userId, session.userBareJid)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value,
      {bool isError = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(color: Colors.grey, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                color: isError ? Colors.red : color,
                fontWeight: color != null ? FontWeight.bold : null,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 清理所有 IM 数据
  Future<void> _clearDatabase(int userId, String bareJid) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清理 IM 数据'),
        content: Text(
          '确定要删除 $bareJid 的所有 IM 数据吗？\n\n'
          '这将清理：\n'
          '• IM 数据库（消息、会话、联系人）\n'
          '• IM 缓存（图片、文件）\n\n'
          '删除后需要重启应用！',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('确定删除'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final storageManager = StorageManager();
      await storageManager.clearImData(userId, userBareJid: bareJid);
      imLog('已清理 IM 数据: $bareJid', tag: 'DebugPage');

      if (mounted) {
        AppToast.success(context, 'IM 数据已清理，请重启应用');
      }
    } catch (e) {
      if (mounted) {
        AppToast.error(context, '清理失败: $e');
      }
    }
  }
}
