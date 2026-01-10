/// Debug 错误详情对话框
///
/// 显示错误详情，支持清除单个或全部错误
library;

import 'package:flutter/material.dart';

import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';
import 'package:arise_edx/features/im_v2/presentation/providers/conversation/transient_state_provider.dart';

/// 错误详情对话框
class DebugErrorDialog extends StatelessWidget {
  const DebugErrorDialog({
    super.key,
    required this.lastError,
    required this.onClearSingle,
    required this.onClearAll,
  });

  final SystemError lastError;
  final VoidCallback onClearSingle;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Row(
        children: [
          Icon(
            _getErrorIcon(lastError.severity),
            color: _getErrorColor(lastError.severity),
          ),
          const SizedBox(width: 8),
          Text('${lastError.severity.name.toUpperCase()} Error'),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDetailRow('来源', lastError.source),
            _buildDetailRow('消息', lastError.message),
            _buildDetailRow('可恢复', lastError.recoverable ? '是' : '否'),
            _buildDetailRow('时间', lastError.timestamp.toString()),
            if (lastError.stackTrace != null) ...[
              const SizedBox(height: 8),
              const Text('堆栈跟踪:', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  lastError.stackTrace.toString(),
                  style: const TextStyle(fontSize: 10, fontFamily: 'monospace'),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            onClearSingle();
            Navigator.of(context).pop();
          },
          child: const Text('清除'),
        ),
        TextButton(
          onPressed: () {
            onClearAll();
            Navigator.of(context).pop();
          },
          child: const Text('全部清除'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 60,
            child: Text('$label:', style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  IconData _getErrorIcon(ErrorSeverity severity) {
    switch (severity) {
      case ErrorSeverity.info:
        return Icons.info_outline;
      case ErrorSeverity.warning:
        return Icons.warning_amber;
      case ErrorSeverity.error:
        return Icons.error_outline;
      case ErrorSeverity.fatal:
        return Icons.dangerous;
    }
  }

  Color _getErrorColor(ErrorSeverity severity) {
    switch (severity) {
      case ErrorSeverity.info:
        return Colors.blue;
      case ErrorSeverity.warning:
        return Colors.orange;
      case ErrorSeverity.error:
        return Colors.red;
      case ErrorSeverity.fatal:
        return Colors.purple;
    }
  }
}

/// 显示错误详情对话框
void showDebugErrorDialog(
  BuildContext context, {
  required ImTransientState transientState,
  required VoidCallback onClearSingle,
  required VoidCallback onClearAll,
}) {
  final lastError = transientState.lastError;
  if (lastError == null) {
    onClearAll();
    return;
  }

  showDialog(
    context: context,
    builder: (context) => DebugErrorDialog(
      lastError: lastError,
      onClearSingle: onClearSingle,
      onClearAll: onClearAll,
    ),
  );
}
