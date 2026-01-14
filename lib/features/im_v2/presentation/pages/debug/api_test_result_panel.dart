/// API 测试结果显示面板
///
/// 显示 JSON 格式化的响应结果，支持复制。
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'api_test_models.dart';

/// 结果显示面板
class ApiTestResultPanel extends StatelessWidget {
  const ApiTestResultPanel({
    super.key,
    required this.result,
    this.onClear,
  });

  final ApiTestResult? result;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey[900],
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 头部状态栏
          _buildHeader(context),
          // 响应内容
          Expanded(child: _buildContent(context)),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.grey[850],
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
      ),
      child: Row(
        children: [
          // 状态图标
          if (result != null) ...[
            Icon(
              result!.success ? Icons.check_circle : Icons.error,
              size: 16,
              color: result!.success ? Colors.green : Colors.red,
            ),
            const SizedBox(width: 6),
            Text(
              result!.success ? '成功' : '失败',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: result!.success ? Colors.green : Colors.red,
              ),
            ),
            if (result!.statusCode != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: _getStatusColor(result!.statusCode!)
                      .withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  '${result!.statusCode}',
                  style: TextStyle(
                    fontSize: 10,
                    color: _getStatusColor(result!.statusCode!),
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
            if (result!.duration != null) ...[
              const SizedBox(width: 8),
              Text(
                '${result!.duration!.inMilliseconds}ms',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.grey[400],
                ),
              ),
            ],
          ] else ...[
            Icon(Icons.code, size: 16, color: Colors.grey[500]),
            const SizedBox(width: 6),
            Text(
              '响应结果',
              style: TextStyle(fontSize: 12, color: Colors.grey[400]),
            ),
          ],
          const Spacer(),
          // 操作按钮
          if (result?.response != null) ...[
            IconButton(
              icon: const Icon(Icons.copy, size: 16),
              color: Colors.grey[400],
              onPressed: () => _copyToClipboard(context),
              tooltip: '复制',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
            const SizedBox(width: 8),
          ],
          if (onClear != null && result != null)
            IconButton(
              icon: const Icon(Icons.clear, size: 16),
              color: Colors.grey[400],
              onPressed: onClear,
              tooltip: '清空',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
        ],
      ),
    );
  }

  Widget _buildContent(BuildContext context) {
    if (result == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.inbox, size: 48, color: Colors.grey[700]),
            const SizedBox(height: 8),
            Text(
              '执行操作后查看结果',
              style: TextStyle(color: Colors.grey[500], fontSize: 12),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 请求信息
          if (result!.requestInfo != null) ...[
            _buildSectionHeader('📤 Request', Colors.blue),
            const SizedBox(height: 8),
            _buildRequestInfo(result!.requestInfo!),
            const SizedBox(height: 16),
          ],

          // 响应信息
          _buildSectionHeader('📥 Response', Colors.green),
          const SizedBox(height: 8),

          // 错误信息
          if (result!.errorMessage != null && !result!.success) ...[
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 16),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      result!.errorMessage!,
                      style: const TextStyle(color: Colors.red, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            if (result!.response != null) ...[
              const SizedBox(height: 12),
              _buildJsonView(result!.response!),
            ],
          ] else if (result!.response != null) ...[
            _buildJsonView(result!.response!),
          ] else ...[
            Text(
              '无响应内容',
              style: TextStyle(color: Colors.grey[500], fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }

  /// 构建区块标题
  Widget _buildSectionHeader(String title, Color color) {
    return Row(
      children: [
        Container(
          width: 3,
          height: 14,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }

  /// 构建请求信息
  Widget _buildRequestInfo(ApiRequestInfo info) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.2)),
      ),
      child: SelectableText(
        info.toFormattedString(),
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          color: Colors.white70,
          height: 1.4,
        ),
      ),
    );
  }

  Widget _buildJsonView(String json) {
    try {
      final formattedJson = _formatJson(json);
      return SelectableText(
        formattedJson,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          color: Colors.white70,
          height: 1.4,
        ),
      );
    } catch (_) {
      return SelectableText(
        json,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 11,
          color: Colors.white70,
        ),
      );
    }
  }

  String _formatJson(String json) {
    try {
      final decoded = jsonDecode(json);
      const encoder = JsonEncoder.withIndent('  ');
      return encoder.convert(decoded);
    } catch (_) {
      return json;
    }
  }

  Color _getStatusColor(int statusCode) {
    if (statusCode >= 200 && statusCode < 300) {
      return Colors.green;
    } else if (statusCode >= 400 && statusCode < 500) {
      return Colors.orange;
    } else if (statusCode >= 500) {
      return Colors.red;
    }
    return Colors.grey;
  }

  void _copyToClipboard(BuildContext context) {
    if (result?.response == null) return;

    Clipboard.setData(ClipboardData(text: result!.response!));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已复制到剪贴板'),
        duration: Duration(seconds: 1),
      ),
    );
  }
}
