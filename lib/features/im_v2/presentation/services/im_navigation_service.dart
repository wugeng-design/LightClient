import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/config/dist_config.dart';
import '../../core/utils/jid_helper.dart';
import '../../data/features/conversations/services/conversation_data_ensurer_provider.dart';
import '../pages/chat/chat_detail_page.dart';
import '../pages/group/create_group_page.dart';
import '../providers/connection/connection_provider.dart' show connectedImJidProvider;
import '../providers/contact/contact_list_provider.dart';
import '../providers/conversation/conversation_provider.dart';

/// IM 导航服务
///
/// 提供从应用其他模块跳转到 IM 聊天的统一入口
///
/// 使用示例:
/// ```dart
/// // 跳转到班级群聊（交作业、课时讨论）
/// await ImNavigationService.openGroupChat(
///   context: context,
///   ref: ref,
///   groupBareJid: classBareJid,
///   groupName: className,
/// );
///
/// // 跳转到私聊（联系老师）
/// await ImNavigationService.openPrivateChat(
///   context: context,
///   ref: ref,
///   userBareJid: teacherBareJid,
///   userName: teacherName,
/// );
/// ```
class ImNavigationService {
  ImNavigationService._();

  // TODO: 临时测试群组，后端实现 classBareJid 后移除
  static const _debugTestGroupBareJid = 'testing_ange@conference.114.55.60.47';
  static const _debugTestGroupName = '测试群组 (testing_ange)';

  /// 打开群聊
  ///
  /// [groupBareJid] 群组 bareJid（如 classBareJid）
  /// [groupName] 群组名称（用于创建临时会话显示）
  /// [avatarUrl] 群组头像（可选）
  ///
  /// 返回 true 表示成功跳转，false 表示失败
  static Future<bool> openGroupChat({
    required BuildContext context,
    required WidgetRef ref,
    required String? groupBareJid,
    String? groupName,
    String? avatarUrl,
  }) async {
    // 群组 JID 为空时的处理
    if (groupBareJid == null || groupBareJid.isEmpty) {
      // 仅在调试模式下跳转到测试群组
      if (DistConfig.shouldShowDebugFeatures) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('⚠️ 调试模式：classBareJid 为空，跳转到测试群组'),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 2),
          ),
        );

        return _navigateToChat(
          context: context,
          ref: ref,
          bareJid: _debugTestGroupBareJid,
          name: _debugTestGroupName,
          avatarUrl: avatarUrl,
          isGroup: true,
        );
      }

      // 审核/Release 模式：显示错误提示
      _showError(context, '无法打开群聊：群组信息不完整');
      return false;
    }

    return _navigateToChat(
      context: context,
      ref: ref,
      bareJid: groupBareJid,
      name: groupName ?? '群聊',
      avatarUrl: avatarUrl,
      isGroup: true,
    );
  }

  /// 打开私聊
  ///
  /// [userBareJid] 用户 bareJid
  /// [userName] 用户昵称
  /// [avatarUrl] 用户头像（可选）
  ///
  /// 返回 true 表示成功跳转，false 表示失败
  static Future<bool> openPrivateChat({
    required BuildContext context,
    required WidgetRef ref,
    required String? userBareJid,
    String? userName,
    String? avatarUrl,
  }) async {
    if (userBareJid == null || userBareJid.isEmpty) {
      _showError(context, '无法打开聊天：用户信息不完整');
      return false;
    }

    return _navigateToChat(
      context: context,
      ref: ref,
      bareJid: userBareJid,
      name: userName ?? '聊天',
      avatarUrl: avatarUrl,
      isGroup: false,
    );
  }

  /// 通用导航方法
  static Future<bool> _navigateToChat({
    required BuildContext context,
    required WidgetRef ref,
    required String bareJid,
    required String name,
    String? avatarUrl,
    required bool isGroup,
  }) async {
    try {
      // 规范化 JID
      final normalizedJid = JidHelper.normalizeBareJid(bareJid);

      // 尝试获取已有会话
      final repository = ref.read(conversationRepositoryProvider);
      var conversation = await repository.getConversationByJid(normalizedJid);

      // 如果会话不存在或名称为空，使用 ConversationDataEnsurer 确保数据完整
      // 这会触发 API 同步，将数据写入 ApiGroups/ApiUsers 表
      // 场景：ensureExists() 创建的会话只有 bareJid，没有 name
      final needsDataEnrich = conversation == null ||
          conversation.name.isEmpty ||
          conversation.name == normalizedJid;

      if (needsDataEnrich) {
        final dataEnsurer = ref.read(conversationDataEnsurerProvider);
        conversation = await dataEnsurer.ensureConversationData(
          conversationJid: normalizedJid,
          fallbackName: name,
          fallbackAvatarUrl: avatarUrl,
        );
      }

      if (!context.mounted) return false;

      // 导航到聊天页面
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatDetailPage(conversation: conversation!),
        ),
      );

      return true;
    } catch (e) {
      if (context.mounted) {
        _showError(context, '打开聊天失败：$e');
      }
      return false;
    }
  }

  /// 显示错误提示
  static void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: Colors.red,
      ),
    );
  }

  /// 打开创建群聊页面
  ///
  /// 自动同步并加载联系人列表，排除当前用户
  ///
  /// 返回创建的群组 roomBareJid，取消则返回 null
  static Future<String?> openCreateGroup({
    required BuildContext context,
    required WidgetRef ref,
  }) async {
    try {
      // 1. 同步联系人数据
      final syncOps = ref.read(contactSyncOperationsProvider);
      await syncOps.sync();

      // 2. 获取所有联系人
      final contactRepository = ref.read(contactRepositoryProvider);
      final contacts = await contactRepository.getAllContacts();

      // 3. 获取当前用户 JID，排除自己
      final currentUserBareJid = ref.read(connectedImJidProvider) ?? '';

      // 4. 转换为 SelectableContact（排除自己和系统账号）
      final selectableContacts = contacts
          .where((c) =>
              !JidHelper.equalsBareJid(c.userBareJid, currentUserBareJid) &&
              c.uid > 0) // 系统账号 uid=0，过滤掉
          .map((c) => SelectableContact(
                userBareJid: c.userBareJid,
                userId: c.uid,
                name: c.nickname,
                avatarUrl: c.avatar,
              ))
          .toList();

      if (!context.mounted) return null;

      // 5. 导航到创建群聊页面
      final result = await Navigator.of(context).push<String>(
        MaterialPageRoute(
          builder: (_) => CreateGroupPage(contacts: selectableContacts),
        ),
      );

      return result;
    } catch (e) {
      if (context.mounted) {
        _showError(context, '加载联系人失败：$e');
      }
      return null;
    }
  }
}
