/// API 测试成员列表面板
///
/// 横向滚动显示群成员列表，点击成员弹出操作菜单。
library;

import 'package:flutter/material.dart';

import '../../widgets/base/im_avatar.dart';
import 'api_test_models.dart';

/// 成员列表面板
class ApiTestMemberPanel extends StatelessWidget {
  const ApiTestMemberPanel({
    super.key,
    required this.members,
    required this.selectedUserId,
    required this.onSelect,
    this.isLoading = false,
    this.total = 0,
  });

  final List<ApiMemberDto> members;
  final int? selectedUserId;
  final ValueChanged<ApiMemberDto?> onSelect;
  final bool isLoading;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.grey[50],
        border: Border(
          top: BorderSide(color: Colors.grey[200]!),
          bottom: BorderSide(color: Colors.grey[200]!),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 标题栏
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                const Icon(Icons.people, size: 16, color: Colors.purple),
                const SizedBox(width: 4),
                Text(
                  '群成员',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey[700],
                  ),
                ),
                if (total > 0) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.purple.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '$total人',
                      style:
                          const TextStyle(fontSize: 10, color: Colors.purple),
                    ),
                  ),
                ],
                const Spacer(),
                if (selectedUserId != null)
                  TextButton.icon(
                    onPressed: () => onSelect(null),
                    icon: const Icon(Icons.close, size: 14),
                    label: const Text('取消选择', style: TextStyle(fontSize: 11)),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 成员列表
          SizedBox(
            height: 80,
            child: _buildMemberList(context),
          ),
        ],
      ),
    );
  }

  Widget _buildMemberList(BuildContext context) {
    if (isLoading) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (members.isEmpty) {
      return Center(
        child: Text(
          '点击「获取成员」加载',
          style: TextStyle(fontSize: 12, color: Colors.grey[500]),
        ),
      );
    }

    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      itemCount: members.length,
      itemBuilder: (context, index) {
        final member = members[index];
        final isSelected = member.userId == selectedUserId;

        return _MemberChip(
          member: member,
          isSelected: isSelected,
          onTap: () => onSelect(member),
        );
      },
    );
  }
}

/// 成员卡片
class _MemberChip extends StatelessWidget {
  const _MemberChip({
    required this.member,
    required this.isSelected,
    required this.onTap,
  });

  final ApiMemberDto member;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 64,
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: isSelected
              ? Theme.of(context).colorScheme.primaryContainer
              : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: isSelected
              ? Border.all(
                  color: Theme.of(context).colorScheme.primary,
                  width: 2,
                )
              : Border.all(color: Colors.grey[300]!),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.3),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // 头像
            Stack(
              children: [
                ImAvatar.small(
                  bareJid: member.bareJid,
                  name: member.displayName,
                  avatarUrl: member.userAvatar,
                ),
                // 角色标记
                if (member.role > 0)
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: member.role == 2 ? Colors.orange : Colors.green,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: Icon(
                        member.role == 2 ? Icons.star : Icons.shield,
                        size: 8,
                        color: Colors.white,
                      ),
                    ),
                  ),
                // 禁言标记
                if (member.muted)
                  Positioned(
                    left: 0,
                    bottom: 0,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                      child: const Icon(
                        Icons.mic_off,
                        size: 8,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            // 名称
            Text(
              member.displayName,
              style: TextStyle(
                fontSize: 10,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
            // 角色
            Text(
              member.displayRoleName,
              style: TextStyle(
                fontSize: 8,
                color: _getRoleColor(member.role),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _getRoleColor(int role) {
    switch (role) {
      case 2:
        return Colors.orange;
      case 1:
        return Colors.green;
      default:
        return Colors.grey;
    }
  }
}
