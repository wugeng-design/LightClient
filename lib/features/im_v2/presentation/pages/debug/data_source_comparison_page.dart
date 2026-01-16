/// 数据源对比调试页面
///
/// 同时展示 XMPP 本地数据和 API 原始数据的会话列表，
/// 便于对比数据差异，排查数据不一致问题。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comparison_conversation_list_panel.dart';
import 'comparison_data_source_providers.dart';
import 'comparison_metrics_panel.dart';

/// 数据源对比调试页面
///
/// 包含三个 Tab：
/// - XMPP：本地 XMPP 数据（Bookmarks + 消息记录）
/// - API：API 返回的原始业务数据
/// - 对比指标：两者的差异分析
///
/// 功能特点：
/// - 并行获取两个数据源的数据
/// - 一致性问题分析和展示
/// - 用于排查 UI 不显示某些群的问题
class DataSourceComparisonPage extends ConsumerStatefulWidget {
  const DataSourceComparisonPage({super.key});

  @override
  ConsumerState<DataSourceComparisonPage> createState() =>
      _DataSourceComparisonPageState();
}

class _DataSourceComparisonPageState
    extends ConsumerState<DataSourceComparisonPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('XMPP vs API 数据对比'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            _buildTab('XMPP', Icons.storage, Colors.blue),
            _buildTab('API', Icons.cloud, Colors.green),
            const Tab(
              icon: Icon(Icons.analytics, size: 18),
              text: '对比指标',
            ),
          ],
        ),
        actions: [
          // 刷新按钮
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _onRefresh,
            tooltip: '刷新所有数据源',
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildXmppPanel(),
          _buildApiPanel(),
          const ComparisonMetricsPanel(),
        ],
      ),
      // 底部状态栏
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  /// 构建 Tab 标签
  Widget _buildTab(String label, IconData icon, Color color) {
    return Tab(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(color: color, fontSize: 12),
          ),
        ],
      ),
    );
  }

  /// 构建 XMPP 面板
  Widget _buildXmppPanel() {
    final conversationsAsync = ref.watch(xmppComparisonConversationsProvider);

    return ComparisonConversationListPanel(
      sourceName: 'XMPP',
      sourceDescription: '本地 Bookmarks + 消息记录',
      sourceColor: Colors.blue,
      conversationsAsync: conversationsAsync,
      onRefresh: () => ref.invalidate(xmppComparisonConversationsProvider),
    );
  }

  /// 构建 API 面板
  Widget _buildApiPanel() {
    final conversationsAsync = ref.watch(apiComparisonConversationsProvider);

    return ComparisonConversationListPanel(
      sourceName: 'API',
      sourceDescription: 'API 返回的原始业务数据',
      sourceColor: Colors.green,
      conversationsAsync: conversationsAsync,
      onRefresh: () => ref.invalidate(apiComparisonConversationsProvider),
    );
  }

  /// 构建底部状态栏
  Widget _buildBottomBar() {
    final metrics = ref.watch(comparisonMetricsProvider);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(
          top: BorderSide(color: Colors.grey[200]!),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // XMPP 状态
            _buildStatusChip(
              'XMPP',
              metrics.xmpp.count,
              metrics.xmpp.isLoading,
              metrics.xmpp.hasError,
              Colors.blue,
            ),
            const SizedBox(width: 8),
            // API 状态
            _buildStatusChip(
              'API',
              metrics.api.count,
              metrics.api.isLoading,
              metrics.api.hasError,
              Colors.green,
            ),
            const Spacer(),
            // 一致性状态
            if (metrics.allLoaded)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: metrics.isConsistent
                      ? Colors.green.withValues(alpha: 0.2)
                      : Colors.orange.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      metrics.isConsistent ? Icons.check : Icons.warning,
                      size: 14,
                      color: metrics.isConsistent ? Colors.green : Colors.orange,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      metrics.isConsistent
                          ? '一致'
                          : '${metrics.issueCount} 差异',
                      style: TextStyle(
                        fontSize: 12,
                        color:
                            metrics.isConsistent ? Colors.green : Colors.orange,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 构建状态标签
  Widget _buildStatusChip(
    String label,
    int count,
    bool isLoading,
    bool hasError,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLoading)
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: color,
              ),
            )
          else if (hasError)
            Icon(Icons.error, size: 14, color: Colors.red)
          else
            Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: FontWeight.bold,
              ),
            ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  /// 刷新所有数据源
  void _onRefresh() {
    ref.invalidate(xmppComparisonConversationsProvider);
    ref.invalidate(apiComparisonConversationsProvider);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('正在刷新所有数据源...'),
        duration: Duration(seconds: 1),
      ),
    );
  }
}
