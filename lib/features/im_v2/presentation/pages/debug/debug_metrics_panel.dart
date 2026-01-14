/// Debug 统计面板组件
///
/// 显示流量、时延、错误、队列等统计信息
/// Phase 5: 添加初始化性能面板
/// v2.9: 添加 v2 API 调用监控面板
library;

import 'package:flutter/material.dart';

import 'package:arise_edx/features/im_v2/core/config/im_config.dart';
import 'package:arise_edx/features/im_v2/core/monitoring/im_metrics.dart';

// ============================================================================
// Phase 5: 初始化性能面板
// ============================================================================

/// 初始化性能面板组件
class DebugInitPerformancePanel extends StatelessWidget {
  const DebugInitPerformancePanel({
    super.key,
    required this.perfCollector,
    required this.onReset,
  });

  final InitPerformanceCollector perfCollector;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final lastRecord = perfCollector.lastRecord;
    final avgStats = perfCollector.getAverageStats();

    return ExpansionTile(
      title: Row(
        children: [
          const Text('初始化性能'),
          if (lastRecord != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: lastRecord.success ? Colors.green : Colors.red,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${lastRecord.totalDurationMs}ms',
                style: const TextStyle(
                  fontSize: 11,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ],
      ),
      initiallyExpanded: false,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 最近一次记录
              if (lastRecord != null) ...[
                _buildLastRecordSection(lastRecord),
                const SizedBox(height: 12),
              ],
              // 平均统计
              _buildAverageSection(avgStats),
              const SizedBox(height: 8),
              // 重置按钮
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onReset,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('重置记录'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLastRecordSection(InitPerformanceRecord record) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '最近一次',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
            ),
            const SizedBox(width: 8),
            Text(
              record.success ? '✅ 成功' : '❌ 失败',
              style: TextStyle(
                fontSize: 11,
                color: record.success ? Colors.green : Colors.red,
              ),
            ),
            const Spacer(),
            Text(
              '总耗时: ${record.totalDurationMs}ms',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildPhaseTimeline(record),
      ],
    );
  }

  Widget _buildPhaseTimeline(InitPerformanceRecord record) {
    final phases = [
      (InitPhase.dbPreCreate, 'DB 预创建', Colors.blue),
      (InitPhase.xmppConnect, 'XMPP 连接', Colors.orange),
      (InitPhase.rosterSync, 'Roster 同步', Colors.purple),
      (InitPhase.bookmarksSync, 'Bookmarks 同步', Colors.teal),
      (InitPhase.mamSync, 'MAM 同步', Colors.indigo),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: phases.map((p) {
        final duration = record.phaseDurations[p.$1];
        if (duration == null) return const SizedBox.shrink();
        final percentage = (duration / record.totalDurationMs * 100).toStringAsFixed(0);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: p.$3.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: p.$3.withValues(alpha: 0.3)),
          ),
          child: Text(
            '${p.$2}: ${duration}ms ($percentage%)',
            style: TextStyle(fontSize: 10, color: p.$3),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAverageSection(Map<String, dynamic> avgStats) {
    final count = avgStats['count'] as int? ?? 0;
    if (count == 0) {
      return const Text(
        '暂无历史记录',
        style: TextStyle(fontSize: 11, color: Colors.grey),
      );
    }

    final successCount = avgStats['successCount'] as int? ?? 0;
    final avgTotalMs = avgStats['avgTotalMs'] as String? ?? '-';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '统计 ($successCount/$count 成功)',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        ),
        const SizedBox(height: 4),
        Text(
          '平均总耗时: ${avgTotalMs}ms',
          style: const TextStyle(fontSize: 11),
        ),
      ],
    );
  }
}

// ============================================================================
// 原有统计面板
// ============================================================================

/// 统计面板组件
class DebugMetricsPanel extends StatelessWidget {
  const DebugMetricsPanel({
    super.key,
    required this.metrics,
    required this.config,
    required this.onReset,
  });

  final ImMetricsCollector metrics;
  final ImConfig config;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final data = metrics.toJson();
    final warnings = metrics.checkThresholds(config);

    return ExpansionTile(
      title: Row(
        children: [
          const Text('统计信息'),
          if (warnings.isNotEmpty) ...[
            const SizedBox(width: 8),
            Badge(
              label: Text('${warnings.length}'),
              backgroundColor: Colors.orange,
              child: const Icon(Icons.warning_amber, size: 16),
            ),
          ],
        ],
      ),
      initiallyExpanded: false,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 警告
              if (warnings.isNotEmpty) ...[
                _buildWarningsSection(warnings),
                const SizedBox(height: 12),
              ],
              // 统计数据
              _buildMetricsGrid(data),
              const SizedBox(height: 8),
              // 重置按钮
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onReset,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('重置统计'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWarningsSection(List<String> warnings) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: warnings
            .map((w) => Text('⚠️ $w', style: const TextStyle(fontSize: 12)))
            .toList(),
      ),
    );
  }

  Widget _buildMetricsGrid(Map<String, dynamic> data) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _buildMetricsSection('流量', [
            '入站: ${data['traffic']['inbound']['count']} 条',
            '出站: ${data['traffic']['outbound']['count']} 条',
          ]),
        ),
        Expanded(
          child: _buildMetricsSection('时延', [
            '平均: ${data['latency']['avg_ms']} ms',
            'P95: ${data['latency']['p95_ms']} ms',
          ]),
        ),
        Expanded(
          child: _buildMetricsSection('错误', [
            '总数: ${data['errors']['total']}',
            '错误率: ${data['errors']['rate']}',
          ]),
        ),
        Expanded(
          child: _buildMetricsSection('队列', [
            '最大深度: ${data['queue']['max_depth']}',
            '待处理: ${data['queue']['pending']}',
          ]),
        ),
      ],
    );
  }

  Widget _buildMetricsSection(String title, List<String> items) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        ),
        const SizedBox(height: 4),
        ...items.map((item) => Text(item, style: const TextStyle(fontSize: 11))),
      ],
    );
  }
}

// ============================================================================
// v2.9: API 调用监控面板
// ============================================================================

/// v2 API 调用监控面板
///
/// 显示 v2 API 的调用统计：
/// - 各端点的调用次数、成功率、平均时延
/// - 最近调用记录
class DebugApiMetricsPanel extends StatelessWidget {
  const DebugApiMetricsPanel({
    super.key,
    required this.apiMetrics,
    required this.onReset,
  });

  final ApiCallMetricsCollector apiMetrics;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final data = apiMetrics.toJson();
    final recentCalls = apiMetrics.recentCalls;

    return ExpansionTile(
      title: Row(
        children: [
          const Text('v2 API 调用'),
          const SizedBox(width: 8),
          _buildTotalCallsBadge(data),
        ],
      ),
      initiallyExpanded: false,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 端点统计
              _buildEndpointStatsSection(data),
              const SizedBox(height: 12),
              // 最近调用记录
              if (recentCalls.isNotEmpty) ...[
                _buildRecentCallsSection(recentCalls),
                const SizedBox(height: 8),
              ],
              // 重置按钮
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: onReset,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('重置统计'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTotalCallsBadge(Map<String, dynamic> data) {
    final endpoints = data['endpoints'] as Map<String, dynamic>;
    int totalCalls = 0;
    for (final stats in endpoints.values) {
      totalCalls += (stats['totalCalls'] as int?) ?? 0;
    }

    if (totalCalls == 0) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.blue,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$totalCalls',
        style: const TextStyle(
          fontSize: 11,
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildEndpointStatsSection(Map<String, dynamic> data) {
    final endpoints = data['endpoints'] as Map<String, dynamic>;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '端点统计',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        ),
        const SizedBox(height: 8),
        ...ApiEndpoint.values.map((e) {
          final stats = endpoints[e.name] as Map<String, dynamic>?;
          if (stats == null) return const SizedBox.shrink();

          final totalCalls = stats['totalCalls'] as int? ?? 0;
          if (totalCalls == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${_getEndpointDisplayName(e)}: 无调用',
                style: const TextStyle(fontSize: 11, color: Colors.grey),
              ),
            );
          }

          final successRate = stats['successRate'] as String? ?? '0%';
          final avgDurationMs = stats['avgDurationMs'] as String? ?? '0';

          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    _getEndpointDisplayName(e),
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    '次数: $totalCalls',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    '成功: $successRate',
                    style: TextStyle(
                      fontSize: 11,
                      color: successRate == '100.0%' ? Colors.green : Colors.orange,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    '时延: ${avgDurationMs}ms',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  String _getEndpointDisplayName(ApiEndpoint endpoint) {
    switch (endpoint) {
      case ApiEndpoint.conversationList:
        return '会话列表';
      case ApiEndpoint.conversationByJid:
        return 'by-jid';
      case ApiEndpoint.members:
        return '群成员';
    }
  }

  Widget _buildRecentCallsSection(List<ApiCallRecord> recentCalls) {
    // 显示最近 5 条记录
    final displayCalls = recentCalls.reversed.take(5).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '最近调用 (${recentCalls.length})',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
        ),
        const SizedBox(height: 4),
        ...displayCalls.map((call) {
          final timeStr = _formatTime(call.timestamp);
          final statusIcon = call.success ? '✓' : '✗';
          final statusColor = call.success ? Colors.green : Colors.red;

          return Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              children: [
                Text(
                  statusIcon,
                  style: TextStyle(fontSize: 11, color: statusColor),
                ),
                const SizedBox(width: 4),
                Text(
                  timeStr,
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${_getEndpointDisplayName(call.endpoint)} ${call.param ?? ''}',
                    style: const TextStyle(fontSize: 10),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${call.durationMs}ms',
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:'
        '${time.second.toString().padLeft(2, '0')}';
  }
}
