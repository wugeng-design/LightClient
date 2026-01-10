/// Debug 事件日志组件
///
/// 显示 IM 事件日志，支持过滤、清空、复制
/// 功能增强：
/// - 事件类型颜色标识
/// - 搜索过滤
/// - 展开/折叠详情
library;

import 'package:flutter/material.dart';

import 'package:arise_edx/features/im_v2/core/utils/jid_helper.dart';
import 'debug_helpers.dart';

/// 事件日志组件
class DebugEventLog extends StatefulWidget {
  const DebugEventLog({
    super.key,
    required this.logs,
    required this.currentConversation,
    required this.filterByConversation,
    required this.scrollController,
    required this.onFilterChanged,
    required this.onClear,
    required this.onCopy,
  });

  final List<DebugLogEntry> logs;
  final String? currentConversation;
  final bool filterByConversation;
  final ScrollController scrollController;
  final ValueChanged<bool> onFilterChanged;
  final VoidCallback onClear;
  final VoidCallback onCopy;

  @override
  State<DebugEventLog> createState() => _DebugEventLogState();
}

class _DebugEventLogState extends State<DebugEventLog> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  String? _selectedEventType;

  // 事件类型列表
  static const _eventTypes = [
    'ConnectionStateChanged',
    'MessageReceived',
    'MessageStatusUpdated',
    'ChatStateChanged',
    'PresenceChanged',
    'SystemError',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredLogs = _getFilteredLogs();

    return Column(
      children: [
        _buildToolbar(),
        const Divider(height: 1),
        Expanded(
          child: filteredLogs.isEmpty
              ? _buildEmptyState()
              : ListView.builder(
                  controller: widget.scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  itemCount: filteredLogs.length,
                  itemBuilder: (context, index) {
                    final log = filteredLogs[index];
                    return _DebugLogTile(log: log);
                  },
                ),
        ),
        _buildFooter(filteredLogs.length),
      ],
    );
  }

  List<DebugLogEntry> _getFilteredLogs() {
    var logs = widget.logs.toList();

    // 会话过滤
    if (widget.filterByConversation && widget.currentConversation != null) {
      logs = logs
          .where((log) =>
              log.conversationBareJid == null ||
              JidHelper.equalsBareJid(log.conversationBareJid!, widget.currentConversation!))
          .toList();
    }

    // 事件类型过滤
    if (_selectedEventType != null) {
      logs = logs.where((log) => log.type == _selectedEventType).toList();
    }

    // 搜索过滤
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      logs = logs
          .where((log) =>
              log.type.toLowerCase().contains(query) ||
              log.details.toLowerCase().contains(query))
          .toList();
    }

    return logs;
  }

  Widget _buildToolbar() {
    return Container(
      padding: const EdgeInsets.all(8),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Column(
        children: [
          // 搜索框
          TextField(
            controller: _searchController,
            decoration: InputDecoration(
              hintText: '搜索日志...',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
            ),
            style: const TextStyle(fontSize: 13),
            onChanged: (value) => setState(() => _searchQuery = value),
          ),
          const SizedBox(height: 8),
          // 过滤选项
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                // 会话过滤
                FilterChip(
                  label: const Text('仅当前会话'),
                  selected: widget.filterByConversation,
                  onSelected: widget.onFilterChanged,
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 8),
                // 事件类型过滤
                ..._eventTypes.map((type) => Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: FilterChip(
                        label: Text(_getShortEventName(type)),
                        selected: _selectedEventType == type,
                        onSelected: (selected) {
                          setState(() {
                            _selectedEventType = selected ? type : null;
                          });
                        },
                        visualDensity: VisualDensity.compact,
                        backgroundColor: _getEventColor(type).withValues(alpha: 0.1),
                        selectedColor: _getEventColor(type).withValues(alpha: 0.3),
                      ),
                    )),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 48,
            color: Colors.grey[400],
          ),
          const SizedBox(height: 8),
          Text(
            _searchQuery.isNotEmpty || _selectedEventType != null
                ? '没有匹配的日志'
                : '暂无日志',
            style: TextStyle(color: Colors.grey[600]),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(int filteredCount) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border(
          top: BorderSide(color: Theme.of(context).dividerColor),
        ),
      ),
      child: Row(
        children: [
          Text(
            '显示 $filteredCount / ${widget.logs.length} 条',
            style: const TextStyle(fontSize: 11, color: Colors.grey),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: widget.onClear,
            icon: const Icon(Icons.delete_outline, size: 16),
            label: const Text('清空'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(fontSize: 12),
            ),
          ),
          TextButton.icon(
            onPressed: widget.onCopy,
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('复制'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              textStyle: const TextStyle(fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  String _getShortEventName(String type) {
    return switch (type) {
      'ConnectionStateChanged' => '连接',
      'MessageReceived' => '消息',
      'MessageStatusUpdated' => '状态',
      'ChatStateChanged' => '输入',
      'PresenceChanged' => '在线',
      'SystemError' => '错误',
      _ => type,
    };
  }

  Color _getEventColor(String type) {
    return switch (type) {
      'ConnectionStateChanged' => Colors.blue,
      'MessageReceived' => Colors.green,
      'MessageStatusUpdated' => Colors.teal,
      'ChatStateChanged' => Colors.purple,
      'PresenceChanged' => Colors.orange,
      'SystemError' => Colors.red,
      _ => Colors.grey,
    };
  }
}

/// 单条日志展示组件
class _DebugLogTile extends StatefulWidget {
  const _DebugLogTile({required this.log});

  final DebugLogEntry log;

  @override
  State<_DebugLogTile> createState() => _DebugLogTileState();
}

class _DebugLogTileState extends State<_DebugLogTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final color = _getEventColor(widget.log.type);

    return InkWell(
      onTap: () => setState(() => _expanded = !_expanded),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(color: color, width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                // 时间
                Text(
                  _formatTime(widget.log.time),
                  style: const TextStyle(
                    fontSize: 10,
                    fontFamily: 'monospace',
                    color: Colors.grey,
                  ),
                ),
                const SizedBox(width: 8),
                // 事件类型标签
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    _getShortEventName(widget.log.type),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ),
                const Spacer(),
                // 展开/折叠图标
                Icon(
                  _expanded ? Icons.expand_less : Icons.expand_more,
                  size: 16,
                  color: Colors.grey,
                ),
              ],
            ),
            // 详情
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                widget.log.details,
                style: const TextStyle(fontSize: 11),
                maxLines: _expanded ? null : 1,
                overflow: _expanded ? null : TextOverflow.ellipsis,
              ),
            ),
            // 展开时显示更多信息
            if (_expanded && widget.log.conversationBareJid != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '会话: ${widget.log.conversationBareJid}',
                  style: TextStyle(
                    fontSize: 10,
                    color: Colors.grey[600],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    return '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:'
        '${time.second.toString().padLeft(2, '0')}.'
        '${time.millisecond.toString().padLeft(3, '0')}';
  }

  String _getShortEventName(String type) {
    return switch (type) {
      'ConnectionStateChanged' => '连接',
      'MessageReceived' => '收消息',
      'MessageStatusUpdated' => '状态更新',
      'ChatStateChanged' => '输入状态',
      'PresenceChanged' => '在线状态',
      'SystemError' => '错误',
      _ => type.replaceAll('Changed', '').replaceAll('Updated', ''),
    };
  }

  Color _getEventColor(String type) {
    return switch (type) {
      'ConnectionStateChanged' => Colors.blue,
      'MessageReceived' => Colors.green,
      'MessageStatusUpdated' => Colors.teal,
      'ChatStateChanged' => Colors.purple,
      'PresenceChanged' => Colors.orange,
      'SystemError' => Colors.red,
      _ => Colors.grey,
    };
  }
}
