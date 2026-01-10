/// Debug 统计面板组件
///
/// 显示流量、时延、错误、队列等统计信息
/// Phase 5: 添加初始化性能面板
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
