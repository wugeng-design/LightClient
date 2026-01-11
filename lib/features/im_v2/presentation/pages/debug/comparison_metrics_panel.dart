/// 对比指标面板
///
/// 显示三个数据源的对比指标和一致性问题列表。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'comparison_data_source_providers.dart';
import 'comparison_models.dart';

/// 对比指标面板
///
/// 显示：
/// - 三列对比表格（XMPP / Hybrid / API）
/// - 一致性问题列表（高亮差异）
/// - 刷新按钮
class ComparisonMetricsPanel extends ConsumerWidget {
  const ComparisonMetricsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final metrics = ref.watch(comparisonMetricsProvider);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 概览卡片
          _buildOverviewCard(context, metrics),
          const SizedBox(height: 16),

          // 三列对比表格
          _buildComparisonTable(context, metrics),
          const SizedBox(height: 16),

          // 一致性问题列表
          _buildIssuesList(context, metrics),
        ],
      ),
    );
  }

  /// 构建概览卡片
  Widget _buildOverviewCard(BuildContext context, ComparisonMetrics metrics) {
    final isConsistent = metrics.isConsistent;
    final allLoaded = metrics.allLoaded;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isConsistent ? Icons.check_circle : Icons.warning,
                  color: isConsistent ? Colors.green : Colors.orange,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Text(
                  isConsistent ? '数据一致' : '发现 ${metrics.issueCount} 个差异',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isConsistent ? Colors.green : Colors.orange,
                  ),
                ),
                const Spacer(),
                if (!allLoaded)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              allLoaded
                  ? '所有数据源已加载完成'
                  : '正在加载数据源...',
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey[600],
              ),
            ),
            if (metrics.comparedAt != null) ...[
              const SizedBox(height: 4),
              Text(
                '上次对比: ${_formatDateTime(metrics.comparedAt!)}',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 构建对比表格
  Widget _buildComparisonTable(BuildContext context, ComparisonMetrics metrics) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '数据源对比',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Table(
              border: TableBorder.all(
                color: Colors.grey[300]!,
                width: 1,
              ),
              columnWidths: const {
                0: FlexColumnWidth(1.5),
                1: FlexColumnWidth(1),
                2: FlexColumnWidth(1),
                3: FlexColumnWidth(1),
              },
              children: [
                // 表头
                _buildTableHeader(),
                // 会话数
                _buildTableRow(
                  '会话数',
                  metrics.xmpp,
                  metrics.hybrid,
                  metrics.api,
                  (state) => state.count.toString(),
                ),
                // 状态
                _buildTableRow(
                  '状态',
                  metrics.xmpp,
                  metrics.hybrid,
                  metrics.api,
                  (state) => state.isLoading
                      ? '加载中'
                      : state.hasError
                          ? '错误'
                          : '就绪',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 构建表头
  TableRow _buildTableHeader() {
    return TableRow(
      decoration: BoxDecoration(color: Colors.grey[100]),
      children: [
        _buildTableCell('指标', isHeader: true),
        _buildTableCell('XMPP', isHeader: true, color: Colors.blue),
        _buildTableCell('Hybrid', isHeader: true, color: Colors.orange),
        _buildTableCell('API', isHeader: true, color: Colors.green),
      ],
    );
  }

  /// 构建表格行
  TableRow _buildTableRow(
    String label,
    DataSourceState xmpp,
    DataSourceState hybrid,
    DataSourceState api,
    String Function(DataSourceState) getValue,
  ) {
    return TableRow(
      children: [
        _buildTableCell(label),
        _buildTableCell(
          getValue(xmpp),
          color: xmpp.hasError ? Colors.red : null,
        ),
        _buildTableCell(
          getValue(hybrid),
          color: hybrid.hasError ? Colors.red : null,
        ),
        _buildTableCell(
          getValue(api),
          color: api.hasError ? Colors.red : null,
        ),
      ],
    );
  }

  /// 构建表格单元格
  Widget _buildTableCell(
    String text, {
    bool isHeader = false,
    Color? color,
  }) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: isHeader ? 13 : 12,
          fontWeight: isHeader ? FontWeight.bold : FontWeight.normal,
          color: color,
        ),
      ),
    );
  }

  /// 构建一致性问题列表
  Widget _buildIssuesList(BuildContext context, ComparisonMetrics metrics) {
    final issues = metrics.issues;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  '一致性问题',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: issues.isEmpty
                        ? Colors.green.withValues(alpha: 0.2)
                        : Colors.orange.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${issues.length}',
                    style: TextStyle(
                      fontSize: 12,
                      color: issues.isEmpty ? Colors.green : Colors.orange,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (issues.isEmpty)
              _buildEmptyIssues()
            else
              _buildIssueItems(issues),
          ],
        ),
      ),
    );
  }

  /// 构建空问题状态
  Widget _buildEmptyIssues() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24),
      alignment: Alignment.center,
      child: Column(
        children: [
          Icon(Icons.check_circle, size: 48, color: Colors.green[400]),
          const SizedBox(height: 8),
          Text(
            '三个数据源完全一致',
            style: TextStyle(fontSize: 14, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  /// 构建问题列表项
  Widget _buildIssueItems(List<ConsistencyIssue> issues) {
    // 按类型分组
    final groupedIssues = <ConsistencyIssueType, List<ConsistencyIssue>>{};
    for (final issue in issues) {
      groupedIssues.putIfAbsent(issue.type, () => []).add(issue);
    }

    return Column(
      children: groupedIssues.entries.map((entry) {
        return _buildIssueGroup(entry.key, entry.value);
      }).toList(),
    );
  }

  /// 构建问题分组
  Widget _buildIssueGroup(
    ConsistencyIssueType type,
    List<ConsistencyIssue> issues,
  ) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Row(
        children: [
          _getIssueTypeIcon(type),
          const SizedBox(width: 8),
          Text(
            type.displayName,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.grey[200],
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '${issues.length}',
              style: const TextStyle(fontSize: 11),
            ),
          ),
        ],
      ),
      children: issues.map((issue) => _buildIssueItem(issue)).toList(),
    );
  }

  /// 构建单个问题项
  Widget _buildIssueItem(ConsistencyIssue issue) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey[50],
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.grey[200]!),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // JID
            Text(
              issue.jid,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                fontFamily: 'monospace',
              ),
            ),
            const SizedBox(height: 4),
            // 描述
            Text(
              issue.description,
              style: TextStyle(fontSize: 12, color: Colors.grey[600]),
            ),
            // 各数据源值
            if (issue.xmppValue != null ||
                issue.hybridValue != null ||
                issue.apiValue != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  if (issue.xmppValue != null)
                    _buildValueChip('XMPP', issue.xmppValue!, Colors.blue),
                  if (issue.hybridValue != null)
                    _buildValueChip('Hybrid', issue.hybridValue!, Colors.orange),
                  if (issue.apiValue != null)
                    _buildValueChip('API', issue.apiValue!, Colors.green),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// 构建值标签
  Widget _buildValueChip(String source, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$source: ',
            style: TextStyle(fontSize: 10, color: color),
          ),
          Text(
            value.length > 20 ? '${value.substring(0, 20)}...' : value,
            style: TextStyle(
              fontSize: 10,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  /// 获取问题类型图标
  Widget _getIssueTypeIcon(ConsistencyIssueType type) {
    IconData icon;
    Color color;

    switch (type) {
      case ConsistencyIssueType.missing:
        icon = Icons.remove_circle_outline;
        color = Colors.red;
      case ConsistencyIssueType.extra:
        icon = Icons.add_circle_outline;
        color = Colors.orange;
      case ConsistencyIssueType.nameMismatch:
        icon = Icons.text_fields;
        color = Colors.purple;
      case ConsistencyIssueType.memberCountMismatch:
        icon = Icons.people;
        color = Colors.blue;
      case ConsistencyIssueType.roleMismatch:
        icon = Icons.admin_panel_settings;
        color = Colors.teal;
      case ConsistencyIssueType.fieldMismatch:
        icon = Icons.compare_arrows;
        color = Colors.grey;
    }

    return Icon(icon, size: 18, color: color);
  }

  /// 格式化日期时间
  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.hour.toString().padLeft(2, '0')}:'
        '${dateTime.minute.toString().padLeft(2, '0')}:'
        '${dateTime.second.toString().padLeft(2, '0')}';
  }
}
