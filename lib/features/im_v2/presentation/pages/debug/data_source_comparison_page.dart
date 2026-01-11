/// 数据源对比调试页面
///
/// 同时展示三种数据源（XMPP / Hybrid / API）的会话列表，
/// 便于对比数据差异。点击群聊后，子页面保持对应的数据源模式。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/features/conversations/datasources/data_source_mode.dart';
import 'comparison_conversation_list_panel.dart';
import 'comparison_data_source_providers.dart';
import 'comparison_metrics_panel.dart';
import 'comparison_navigation.dart';

/// 数据源对比调试页面
///
/// 包含四个 Tab：
/// - XMPP：纯 XMPP 数据源的会话列表
/// - 混合：ClassId + XMPP 混合数据源的会话列表
/// - API：全 API 增量数据源的会话列表
/// - 对比指标：三者的差异分析
///
/// 功能特点：
/// - 并行获取三个数据源的数据
/// - 点击会话时保持对应的数据源模式
/// - 一致性问题分析和展示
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
    _tabController = TabController(length: 4, vsync: this);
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
        title: const Text('数据源对比调试'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            _buildTab(DataSourceMode.xmpp),
            _buildTab(DataSourceMode.hybridClassId),
            _buildTab(DataSourceMode.apiIncremental),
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
          _buildHybridPanel(),
          _buildApiPanel(),
          const ComparisonMetricsPanel(),
        ],
      ),
      // 底部状态栏
      bottomNavigationBar: _buildBottomBar(),
    );
  }

  /// 构建 Tab 标签
  Widget _buildTab(DataSourceMode mode) {
    final color = getDataSourceModeColor(mode);
    final icon = getDataSourceModeIcon(mode);

    return Tab(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(
            mode.displayName.replaceAll(' + XMPP', ''),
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
      mode: DataSourceMode.xmpp,
      conversationsAsync: conversationsAsync,
      onRefresh: () => ref.invalidate(xmppComparisonConversationsProvider),
    );
  }

  /// 构建 Hybrid 面板
  Widget _buildHybridPanel() {
    final conversationsAsync = ref.watch(hybridComparisonConversationsProvider);

    return ComparisonConversationListPanel(
      mode: DataSourceMode.hybridClassId,
      conversationsAsync: conversationsAsync,
      onRefresh: () => ref.invalidate(hybridComparisonConversationsProvider),
    );
  }

  /// 构建 API 面板
  Widget _buildApiPanel() {
    final conversationsAsync = ref.watch(apiComparisonConversationsProvider);

    return ComparisonConversationListPanel(
      mode: DataSourceMode.apiIncremental,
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
            // Hybrid 状态
            _buildStatusChip(
              '混合',
              metrics.hybrid.count,
              metrics.hybrid.isLoading,
              metrics.hybrid.hasError,
              Colors.orange,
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
    ref.invalidate(hybridComparisonConversationsProvider);
    ref.invalidate(apiComparisonConversationsProvider);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('正在刷新所有数据源...'),
        duration: Duration(seconds: 1),
      ),
    );
  }
}
