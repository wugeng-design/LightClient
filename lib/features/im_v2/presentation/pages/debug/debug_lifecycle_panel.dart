/// Debug 生命周期监控面板
///
/// 显示 IM 组件的生命周期状态：
/// - 已注册的组件及其状态
/// - 活跃的异步任务
/// - 最近的断开操作记录
/// - 资源泄漏检测
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'package:arise_edx/features/im_v2/core/monitoring/im_lifecycle_monitor.dart';

/// 生命周期监控面板
class DebugLifecyclePanel extends StatefulWidget {
  const DebugLifecyclePanel({super.key});

  @override
  State<DebugLifecyclePanel> createState() => _DebugLifecyclePanelState();
}

class _DebugLifecyclePanelState extends State<DebugLifecyclePanel> {
  StreamSubscription<void>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = ImLifecycleMonitor.instance.onStateChange.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final monitor = ImLifecycleMonitor.instance;
    final hasLeaks = monitor.hasLeaks;

    return ExpansionTile(
      title: Row(
        children: [
          const Text('生命周期监控'),
          const SizedBox(width: 8),
          // 状态指示器
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: hasLeaks
                  ? Colors.red
                  : monitor.isDisconnecting
                      ? Colors.orange
                      : Colors.green,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              hasLeaks
                  ? 'LEAK'
                  : monitor.isDisconnecting
                      ? 'STOPPING'
                      : 'OK',
              style: const TextStyle(
                fontSize: 10,
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 4),
          // 组件计数
          Text(
            '${monitor.activeComponents.length} 组件',
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
            ),
          ),
          // 任务计数
          if (monitor.activeTasks.isNotEmpty) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.blue,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${monitor.activeTasks.length} 任务',
                style: const TextStyle(
                  fontSize: 10,
                  color: Colors.white,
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
              // 组件状态
              _buildComponentsSection(monitor),
              const SizedBox(height: 12),

              // 活跃任务
              _buildActiveTasksSection(monitor),
              const SizedBox(height: 12),

              // 最近断开记录
              _buildDisconnectRecordsSection(monitor),
              const SizedBox(height: 8),

              // 重置按钮
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    onPressed: () {
                      ImLifecycleMonitor.instance.reset();
                      setState(() {});
                    },
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('重置'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildComponentsSection(ImLifecycleMonitor monitor) {
    final components = monitor.allComponents;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '组件状态',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 4),
        if (components.isEmpty)
          Text(
            '无已注册组件',
            style: TextStyle(color: Colors.grey[500], fontSize: 12),
          )
        else
          ...components.map((c) => _buildComponentTile(c)),
      ],
    );
  }

  Widget _buildComponentTile(ComponentInfo component) {
    final statusColor = switch (component.status) {
      ComponentStatus.active => Colors.green,
      ComponentStatus.stopping => Colors.orange,
      ComponentStatus.disposed => Colors.grey,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          // 状态指示点
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: statusColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          // 组件名
          Expanded(
            child: Text(
              component.name,
              style: TextStyle(
                fontSize: 12,
                color: component.isActive ? null : Colors.grey,
                decoration: component.status == ComponentStatus.disposed
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
          ),
          // 任务数
          if (component.hasActiveTasks)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
              decoration: BoxDecoration(
                color: Colors.blue[100],
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${component.activeTaskCount} 任务',
                style: TextStyle(fontSize: 10, color: Colors.blue[800]),
              ),
            ),
          const SizedBox(width: 8),
          // 存活时间
          Text(
            _formatDuration(component.lifetime),
            style: TextStyle(fontSize: 11, color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveTasksSection(ImLifecycleMonitor monitor) {
    final tasks = monitor.activeTasks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '活跃任务',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            if (tasks.isNotEmpty) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${tasks.length}',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        if (tasks.isEmpty)
          Text(
            '无活跃任务',
            style: TextStyle(color: Colors.grey[500], fontSize: 12),
          )
        else
          ...tasks.map((t) => _buildTaskTile(t)),
      ],
    );
  }

  Widget _buildTaskTile(TaskInfo task) {
    final isLongRunning = task.duration.inMinutes > 1;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          // 运行指示
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation(
                isLongRunning ? Colors.orange : Colors.blue,
              ),
            ),
          ),
          const SizedBox(width: 8),
          // 任务名
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.name,
                  style: TextStyle(
                    fontSize: 12,
                    color: isLongRunning ? Colors.orange[800] : null,
                  ),
                ),
                Text(
                  task.description,
                  style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                ),
              ],
            ),
          ),
          // 运行时间
          Text(
            _formatDuration(task.duration),
            style: TextStyle(
              fontSize: 11,
              color: isLongRunning ? Colors.orange : Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDisconnectRecordsSection(ImLifecycleMonitor monitor) {
    final records = monitor.disconnectRecords;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '断开记录',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 4),
        if (records.isEmpty)
          Text(
            '无断开记录',
            style: TextStyle(color: Colors.grey[500], fontSize: 12),
          )
        else
          ...records.take(3).map((r) => _buildDisconnectTile(r)),
      ],
    );
  }

  Widget _buildDisconnectTile(DisconnectRecord record) {
    final hasError = record.error != null;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: hasError ? Colors.red[50] : Colors.grey[100],
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: hasError ? Colors.red[200]! : Colors.grey[300]!,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                hasError ? Icons.error_outline : Icons.check_circle_outline,
                size: 14,
                color: hasError ? Colors.red : Colors.green,
              ),
              const SizedBox(width: 4),
              Text(
                _formatTime(record.startedAt),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: hasError ? Colors.red : Colors.green,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${record.totalDuration.inMilliseconds}ms',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          if (record.stepDurations.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 2,
              children: record.stepDurations.entries.map((e) {
                return Text(
                  '${e.key}: ${e.value.inMilliseconds}ms',
                  style: TextStyle(fontSize: 10, color: Colors.grey[600]),
                );
              }).toList(),
            ),
          ],
          if (hasError) ...[
            const SizedBox(height: 4),
            Text(
              record.error!,
              style: TextStyle(fontSize: 10, color: Colors.red[700]),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  String _formatDuration(Duration d) {
    if (d.inHours > 0) {
      return '${d.inHours}h ${d.inMinutes % 60}m';
    } else if (d.inMinutes > 0) {
      return '${d.inMinutes}m ${d.inSeconds % 60}s';
    } else if (d.inSeconds > 0) {
      return '${d.inSeconds}.${(d.inMilliseconds % 1000) ~/ 100}s';
    } else {
      return '${d.inMilliseconds}ms';
    }
  }

  String _formatTime(DateTime t) {
    return '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}:'
        '${t.second.toString().padLeft(2, '0')}';
  }
}
