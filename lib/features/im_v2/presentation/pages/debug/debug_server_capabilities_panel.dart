/// Debug 服务器能力检测面板
///
/// 检测 XMPP 服务器支持的功能，包括：
/// - OMEMO 加密支持
/// - PubSub 支持
/// - MAM 支持
/// - 其他 XEP 扩展
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:arise_edx/features/im_v2/core/events/im_event_base.dart';
import 'package:arise_edx/features/im_v2/domain/events/im_event.dart';

/// OMEMO 加密需要的功能列表
class OmemoRequirements {
  static const String pubsub = 'http://jabber.org/protocol/pubsub';
  static const String pubsubPublish = 'http://jabber.org/protocol/pubsub#publish';
  static const String pubsubPep = 'http://jabber.org/protocol/pubsub#pep';
  static const String omemo = 'eu.siacs.conversations.axolotl';
  static const String omemoDevices = 'eu.siacs.conversations.axolotl.devicelist';
  static const String omemoBundles = 'eu.siacs.conversations.axolotl.bundles';

  /// 基础功能（必须）
  static const List<String> required = [pubsub, pubsubPublish];

  /// OMEMO 特定功能（可选，但如果有说明服务器原生支持）
  static const List<String> omemoSpecific = [omemo, omemoDevices, omemoBundles];

  /// 所有需要检测的功能
  static const List<String> all = [...required, ...omemoSpecific];
}

/// 常见 XEP 功能描述
const Map<String, String> _featureDescriptions = {
  // OMEMO 相关
  'http://jabber.org/protocol/pubsub': 'PubSub (XEP-0060)',
  'http://jabber.org/protocol/pubsub#publish': 'PubSub 发布',
  'http://jabber.org/protocol/pubsub#pep': 'PEP 个人事件',
  'eu.siacs.conversations.axolotl': 'OMEMO 加密',
  'eu.siacs.conversations.axolotl.devicelist': 'OMEMO 设备列表',
  'eu.siacs.conversations.axolotl.bundles': 'OMEMO 密钥包',

  // MAM
  'urn:xmpp:mam:2': 'MAM 消息归档 v2',
  'urn:xmpp:mam:1': 'MAM 消息归档 v1',

  // 消息功能
  'urn:xmpp:receipts': '消息回执',
  'urn:xmpp:message-correct:0': '消息编辑',
  'urn:xmpp:chat-markers:0': '聊天标记',
  'urn:xmpp:carbons:2': '消息同步 (Carbons)',
  'urn:xmpp:sid:0': 'Stanza ID',

  // MUC
  'http://jabber.org/protocol/muc': 'MUC 群聊',
  'http://jabber.org/protocol/muc#stable_id': 'MUC 稳定 ID',

  // 其他
  'http://jabber.org/protocol/disco#info': '服务发现 Info',
  'http://jabber.org/protocol/disco#items': '服务发现 Items',
  'urn:xmpp:ping': 'Ping',
  'vcard-temp': 'vCard',
  'jabber:iq:roster': 'Roster 好友列表',
  'urn:xmpp:blocking': '黑名单',
};

/// 服务器能力检测面板
class DebugServerCapabilitiesPanel extends StatefulWidget {
  const DebugServerCapabilitiesPanel({
    super.key,
    required this.serverJid,
    required this.onQueryServer,
    required this.eventStream,
  });

  /// 服务器 JID
  final String serverJid;

  /// 查询服务器 disco#info 的回调
  final Future<void> Function(String targetJid) onQueryServer;

  /// 事件流，用于接收 ServiceDiscovered 事件
  final Stream<IMEventBase> eventStream;

  @override
  State<DebugServerCapabilitiesPanel> createState() =>
      _DebugServerCapabilitiesPanelState();
}

class _DebugServerCapabilitiesPanelState
    extends State<DebugServerCapabilitiesPanel> {
  Set<String> _discoveredFeatures = {};
  List<ServiceIdentity> _identities = [];
  bool _isLoading = false;
  String? _error;
  DateTime? _lastQueryTime;
  StreamSubscription<IMEventBase>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = widget.eventStream.listen(_handleEvent);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _handleEvent(IMEventBase event) {
    if (event is ServiceDiscovered && event.userBareJid == widget.serverJid) {
      if (mounted) {
        setState(() {
          _discoveredFeatures = event.features;
          _identities = event.identities
              .map((i) => ServiceIdentity(i.category, i.type, name: i.name))
              .toList();
          _isLoading = false;
          _lastQueryTime = DateTime.now();
          _error = null;
        });
      }
    }
  }

  Future<void> _queryServer() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      await widget.onQueryServer(widget.serverJid);
      // 等待响应（通过事件流）
      await Future.delayed(const Duration(seconds: 5));
      if (_isLoading && mounted) {
        setState(() {
          _isLoading = false;
          _error = '查询超时，服务器未响应';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      title: Row(
        children: [
          const Text('服务器能力检测'),
          const SizedBox(width: 8),
          if (_isLoading)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else if (_discoveredFeatures.isNotEmpty)
            _buildOmemoStatus(),
        ],
      ),
      initiallyExpanded: false,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 服务器信息
              _buildServerInfo(),
              const SizedBox(height: 12),

              // OMEMO 支持检测
              _buildOmemoSection(),
              const SizedBox(height: 12),

              // 所有功能列表
              if (_discoveredFeatures.isNotEmpty) ...[
                _buildAllFeaturesSection(),
                const SizedBox(height: 12),
              ],

              // 错误信息
              if (_error != null) ...[
                _buildErrorSection(),
                const SizedBox(height: 12),
              ],

              // 操作按钮
              _buildActions(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildOmemoStatus() {
    final hasOmemoSupport = _checkOmemoSupport();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: hasOmemoSupport ? Colors.green : Colors.orange,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        hasOmemoSupport ? 'OMEMO ✓' : 'OMEMO ✗',
        style: const TextStyle(
          fontSize: 10,
          color: Colors.white,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildServerInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '服务器',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.serverJid,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ),
          ],
        ),
        if (_identities.isNotEmpty) ...[
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: _identities.map((i) {
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.blue[50],
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.blue[200]!),
                ),
                child: Text(
                  '${i.category}/${i.type}${i.name != null ? ' (${i.name})' : ''}',
                  style: TextStyle(fontSize: 10, color: Colors.blue[800]),
                ),
              );
            }).toList(),
          ),
        ],
        if (_lastQueryTime != null) ...[
          const SizedBox(height: 4),
          Text(
            '最后查询: ${_formatTime(_lastQueryTime!)}',
            style: TextStyle(fontSize: 10, color: Colors.grey[500]),
          ),
        ],
      ],
    );
  }

  Widget _buildOmemoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'OMEMO 加密支持',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
        ),
        const SizedBox(height: 8),
        if (_discoveredFeatures.isEmpty)
          Text(
            '点击"查询服务器"获取能力信息',
            style: TextStyle(fontSize: 12, color: Colors.grey[500]),
          )
        else ...[
          // 基础要求
          const Text(
            '基础要求:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 4),
          ...OmemoRequirements.required.map((f) => _buildFeatureRow(f)),
          const SizedBox(height: 8),

          // OMEMO 特定
          const Text(
            'OMEMO 特定:',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 4),
          ...OmemoRequirements.omemoSpecific.map((f) => _buildFeatureRow(f)),

          // 结论
          const SizedBox(height: 8),
          _buildOmemoConclusion(),
        ],
      ],
    );
  }

  Widget _buildFeatureRow(String feature) {
    final hasFeature = _discoveredFeatures.contains(feature);
    final description = _featureDescriptions[feature] ?? feature;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(
            hasFeature ? Icons.check_circle : Icons.cancel,
            size: 16,
            color: hasFeature ? Colors.green : Colors.red,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              description,
              style: TextStyle(
                fontSize: 12,
                color: hasFeature ? null : Colors.grey,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOmemoConclusion() {
    final hasRequired =
        OmemoRequirements.required.every(_discoveredFeatures.contains);
    final hasOmemoSpecific =
        OmemoRequirements.omemoSpecific.any(_discoveredFeatures.contains);

    String message;
    Color color;
    IconData icon;

    if (hasRequired && hasOmemoSpecific) {
      message = '服务器完整支持 OMEMO 加密';
      color = Colors.green;
      icon = Icons.verified;
    } else if (hasRequired) {
      message = '服务器支持 PubSub，可实现 OMEMO（需客户端实现）';
      color = Colors.orange;
      icon = Icons.warning;
    } else {
      message = '服务器不支持 OMEMO 所需的 PubSub 功能';
      color = Colors.red;
      icon = Icons.error;
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAllFeaturesSection() {
    // 按类别分组
    final categorized = <String, List<String>>{};
    final uncategorized = <String>[];

    for (final feature in _discoveredFeatures) {
      final desc = _featureDescriptions[feature];
      if (desc != null) {
        final category = _getFeatureCategory(feature);
        categorized.putIfAbsent(category, () => []).add(feature);
      } else {
        uncategorized.add(feature);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              '所有功能',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.blue,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                '${_discoveredFeatures.length}',
                style: const TextStyle(
                  fontSize: 10,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // 已知功能
        ...categorized.entries.map((e) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                e.key,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: Colors.grey[700],
                ),
              ),
              const SizedBox(height: 2),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: e.value.map((f) => _buildFeatureChip(f)).toList(),
              ),
              const SizedBox(height: 8),
            ],
          );
        }),

        // 未分类功能
        if (uncategorized.isNotEmpty) ...[
          Text(
            '其他 (${uncategorized.length})',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Colors.grey[700],
            ),
          ),
          const SizedBox(height: 2),
          Container(
            constraints: const BoxConstraints(maxHeight: 100),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: uncategorized.map((f) {
                  return GestureDetector(
                    onTap: () => _copyToClipboard(f),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(2),
                      ),
                      child: Text(
                        f.length > 40 ? '${f.substring(0, 40)}...' : f,
                        style: TextStyle(fontSize: 9, color: Colors.grey[600]),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFeatureChip(String feature) {
    final description = _featureDescriptions[feature] ?? feature;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.green[50],
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.green[200]!),
      ),
      child: Text(
        description,
        style: TextStyle(fontSize: 10, color: Colors.green[800]),
      ),
    );
  }

  Widget _buildErrorSection() {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.red[50],
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.red[200]!),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 16, color: Colors.red[700]),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _error!,
              style: TextStyle(fontSize: 12, color: Colors.red[700]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActions() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (_discoveredFeatures.isNotEmpty)
          TextButton.icon(
            onPressed: () => _copyAllFeatures(),
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('复制全部'),
          ),
        const SizedBox(width: 8),
        ElevatedButton.icon(
          onPressed: _isLoading ? null : _queryServer,
          icon: _isLoading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.search, size: 16),
          label: Text(_isLoading ? '查询中...' : '查询服务器'),
        ),
      ],
    );
  }

  bool _checkOmemoSupport() {
    return OmemoRequirements.required.every(_discoveredFeatures.contains);
  }

  String _getFeatureCategory(String feature) {
    if (feature.contains('omemo') || feature.contains('axolotl')) {
      return '加密';
    } else if (feature.contains('pubsub') || feature.contains('pep')) {
      return 'PubSub';
    } else if (feature.contains('mam')) {
      return '消息归档';
    } else if (feature.contains('muc')) {
      return '群聊';
    } else if (feature.contains('disco')) {
      return '服务发现';
    } else if (feature.contains('message') ||
        feature.contains('receipt') ||
        feature.contains('carbon') ||
        feature.contains('chat')) {
      return '消息功能';
    } else {
      return '其他';
    }
  }

  void _copyToClipboard(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制: $text'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _copyAllFeatures() {
    final text = _discoveredFeatures.join('\n');
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制 ${_discoveredFeatures.length} 个功能'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  String _formatTime(DateTime t) {
    return '${t.hour.toString().padLeft(2, '0')}:'
        '${t.minute.toString().padLeft(2, '0')}:'
        '${t.second.toString().padLeft(2, '0')}';
  }
}
