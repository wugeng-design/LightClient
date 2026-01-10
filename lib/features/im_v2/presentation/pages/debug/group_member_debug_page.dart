/// 群成员调试页面
///
/// 显示群成员的完整调试信息：
/// - 群成员表数据（GroupMembers）
/// - JID 解析信息
/// - 业务用户信息（ImUserCache）
///
/// 入口：长按群成员头像进入
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/group_member.dart';
import '../../providers/group/group_members_provider.dart'
    show resolveBareJidFromMemberXmppJid, smartUserCacheProvider;
import '../../providers/user/im_session_provider.dart' show imXmppDomainRequiredProvider;
import '../../theme/im_design_tokens.dart';

/// 群成员调试页面
class GroupMemberDebugPage extends ConsumerWidget {
  const GroupMemberDebugPage({
    super.key,
    required this.member,
    required this.groupBareJid,
  });

  /// 群成员信息
  final ImGroupMember member;

  /// 群组 bareJid
  final String groupBareJid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final xmppDomain = ref.watch(imXmppDomainRequiredProvider);
    final smartCacheAsync = ref.watch(smartUserCacheProvider(member.memberXmppJid));

    return Scaffold(
      appBar: AppBar(
        title: const Text('群成员调试信息'),
        actions: [
          IconButton(
            icon: const Icon(Icons.copy_all),
            tooltip: '复制全部',
            onPressed: () => _copyAll(context, ref),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 群成员表信息
          _buildGroupMemberCard(colors),
          const SizedBox(height: 16),

          // JID 解析信息
          _buildJidAnalysisCard(colors, xmppDomain),
          const SizedBox(height: 16),

          // 业务信息
          smartCacheAsync.when(
            data: (smartCache) => _buildBusinessInfoCard(colors, smartCache),
            loading: () => const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (e, s) => _buildErrorCard(colors, e.toString()),
          ),
        ],
      ),
    );
  }

  /// 群成员表信息卡片
  Widget _buildGroupMemberCard(ImColorScheme colors) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(colors, Icons.group, '群成员表 (GroupMembers)'),
            const SizedBox(height: 12),
            _buildInfoRow('roomBareJid', member.roomBareJid, colors),
            _buildInfoRow('memberXmppJid', member.memberXmppJid, colors),
            _buildInfoRow('nickname', member.nickname, colors),
            _buildInfoRow('role', member.role.name, colors),
            _buildInfoRow('isOnline', member.isOnline.toString(), colors,
                valueColor: member.isOnline ? Colors.green : Colors.grey),
            _buildInfoRow('isAnonymous', member.isAnonymous.toString(), colors,
                valueColor: member.isAnonymous ? Colors.orange : Colors.grey),
            _buildInfoRow('joinedAt', member.joinedAt?.toIso8601String() ?? 'null', colors),
            _buildInfoRow('avatar', member.avatar ?? 'null', colors),
          ],
        ),
      ),
    );
  }

  /// JID 解析信息卡片
  Widget _buildJidAnalysisCard(ImColorScheme colors, String xmppDomain) {
    final memberJid = member.memberXmppJid;
    final isBareJid = JidHelper.isBareJid(memberJid);
    final isOccupantFullJid = JidHelper.isOccupantFullJid(memberJid);
    final resolvedBareJid = resolveBareJidFromMemberXmppJid(memberJid, xmppDomain);

    String? nickname;
    if (isOccupantFullJid) {
      nickname = JidHelper.getNickname(memberJid);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(colors, Icons.link, 'JID 解析信息'),
            const SizedBox(height: 12),
            _buildInfoRow('原始 JID', memberJid, colors),
            _buildInfoRow('isBareJid', isBareJid.toString(), colors,
                valueColor: isBareJid ? Colors.green : Colors.grey),
            _buildInfoRow('isOccupantFullJid', isOccupantFullJid.toString(), colors,
                valueColor: isOccupantFullJid ? Colors.orange : Colors.grey),
            if (isOccupantFullJid) ...[
              _buildInfoRow('提取的 nickname', nickname ?? 'null', colors),
            ],
            const Divider(height: 24),
            _buildInfoRow('推断的 bareJid', resolvedBareJid ?? '无法推断', colors,
                valueColor: resolvedBareJid != null ? Colors.blue : Colors.red),
            if (resolvedBareJid != null)
              _buildInfoRow(
                '映射方式',
                isBareJid ? '直接使用' : 'nickname@xmppDomain',
                colors,
              ),
          ],
        ),
      ),
    );
  }

  /// 业务信息卡片
  Widget _buildBusinessInfoCard(
    ImColorScheme colors,
    ({String? resolvedBareJid, dynamic userCache})? smartCache,
  ) {
    final userCache = smartCache?.userCache;
    final hasBusinessInfo = userCache != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(
              colors,
              Icons.person,
              '业务信息 (ImUserCache)',
              trailing: hasBusinessInfo
                  ? const Icon(Icons.check_circle, color: Colors.green, size: 20)
                  : const Icon(Icons.cancel, color: Colors.red, size: 20),
            ),
            const SizedBox(height: 12),
            if (!hasBusinessInfo) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber, color: Colors.orange, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        smartCache?.resolvedBareJid != null
                            ? '未找到业务信息\n推断的 bareJid: ${smartCache!.resolvedBareJid}'
                            : '无法推断 bareJid，无法查询业务信息',
                        style: TextStyle(color: colors.textSecondary, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              _buildInfoRow('bareJid', userCache.bareJid, colors),
              _buildInfoRow('uid', userCache.uid?.toString() ?? 'null', colors),
              _buildInfoRow('nickname', userCache.nickname ?? 'null', colors),
              _buildInfoRow('avatar', userCache.avatar ?? 'null', colors),
              _buildInfoRow('gender', userCache.gender ?? 'null', colors),
              _buildInfoRow('updatedAt', userCache.updatedAt?.toIso8601String() ?? 'null', colors),
            ],
          ],
        ),
      ),
    );
  }

  /// 错误卡片
  Widget _buildErrorCard(ImColorScheme colors, String error) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader(colors, Icons.error, '加载失败'),
            const SizedBox(height: 12),
            Text(error, style: const TextStyle(color: Colors.red)),
          ],
        ),
      ),
    );
  }

  /// Section 标题
  Widget _buildSectionHeader(
    ImColorScheme colors,
    IconData icon,
    String title, {
    Widget? trailing,
  }) {
    return Row(
      children: [
        Icon(icon, color: colors.primary, size: 20),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: colors.textPrimary,
            ),
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  /// 信息行
  Widget _buildInfoRow(
    String label,
    String value,
    ImColorScheme colors, {
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: TextStyle(color: colors.textSecondary, fontSize: 13),
            ),
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
              },
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 13,
                  color: valueColor ?? colors.textPrimary,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 复制全部信息
  void _copyAll(BuildContext context, WidgetRef ref) {
    final xmppDomain = ref.read(imXmppDomainRequiredProvider);
    final resolvedBareJid = resolveBareJidFromMemberXmppJid(member.memberXmppJid, xmppDomain);

    final buffer = StringBuffer();
    buffer.writeln('=== 群成员调试信息 ===\n');

    buffer.writeln('【群成员表 (GroupMembers)】');
    buffer.writeln('roomBareJid: ${member.roomBareJid}');
    buffer.writeln('memberXmppJid: ${member.memberXmppJid}');
    buffer.writeln('nickname: ${member.nickname}');
    buffer.writeln('role: ${member.role.name}');
    buffer.writeln('isOnline: ${member.isOnline}');
    buffer.writeln('isAnonymous: ${member.isAnonymous}');
    buffer.writeln('joinedAt: ${member.joinedAt?.toIso8601String() ?? "null"}');
    buffer.writeln('avatar: ${member.avatar ?? "null"}');
    buffer.writeln();

    buffer.writeln('【JID 解析】');
    buffer.writeln('原始 JID: ${member.memberXmppJid}');
    buffer.writeln('isBareJid: ${JidHelper.isBareJid(member.memberXmppJid)}');
    buffer.writeln('isOccupantFullJid: ${JidHelper.isOccupantFullJid(member.memberXmppJid)}');
    buffer.writeln('推断的 bareJid: ${resolvedBareJid ?? "无法推断"}');
    buffer.writeln();

    // v18: VCard 只存储 XMPP 数据，业务数据（uid, gender）在 ApiUsers 表
    final smartCache = ref.read(smartUserCacheProvider(member.memberXmppJid)).valueOrNull;
    if (smartCache?.userCache != null) {
      final userCache = smartCache!.userCache!;
      buffer.writeln('【VCard (XMPP)】');
      buffer.writeln('bareJid: ${userCache.bareJid}');
      buffer.writeln('nickname: ${userCache.nickname}');
      buffer.writeln('fullName: ${userCache.fullName}');
      buffer.writeln('avatar: ${userCache.avatar}');
    } else {
      buffer.writeln('【VCard (XMPP)】');
      buffer.writeln('未找到 VCard 信息');
    }

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制调试信息')),
    );
  }
}
