/// 通过用户ID发起聊天对话框
///
/// 允许用户输入其他用户的ID来发起私聊
/// 解决通讯录中没有联系人时无法发起聊天的问题
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../shared/di/shared_dependency_injection.dart';
import '../../../core/logging/im_logger.dart';
import '../../../core/utils/jid_helper.dart';
import '../../../domain/entities/contact_info.dart';
import '../../providers/contact/contact_list_provider.dart';
import '../../providers/conversation/conversation_provider.dart'; // v18: apiUsersDaoProvider
import '../../providers/user/im_permission_provider.dart';
import '../../providers/user/im_session_provider.dart';
import '../../pages/chat/chat_detail_page.dart';

/// 显示通过用户ID发起聊天的对话框
///
/// 返回 true 如果成功发起聊天，否则返回 false
Future<bool> showStartChatByIdDialog(BuildContext context, WidgetRef ref) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => _StartChatByIdDialog(ref: ref),
  );
  return result ?? false;
}

class _StartChatByIdDialog extends StatefulWidget {
  final WidgetRef ref;

  const _StartChatByIdDialog({required this.ref});

  @override
  State<_StartChatByIdDialog> createState() => _StartChatByIdDialogState();
}

class _StartChatByIdDialogState extends State<_StartChatByIdDialog> {
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const textSecondary = Color(0xFF666666);

    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      elevation: 0,
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 40),
      child: SizedBox(
        width: 284,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // 标题
                const Text(
                  '发起私聊',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w500,
                    color: textDark,
                    height: 1.375,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 副标题
                const Text(
                  '输入对方的用户ID或JID',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    color: textSecondary,
                    height: 1.57,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                // 输入框
                TextFormField(
                  controller: _controller,
                  autofocus: true,
                  keyboardType: TextInputType.text,
                  inputFormatters: [
                    // 允许数字和 @ 符号（JID格式）
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9@._-]')),
                  ],
                  decoration: InputDecoration(
                    hintText: '例如: 123 或 user1@domain',
                    hintStyle: const TextStyle(color: textSecondary),
                    filled: true,
                    fillColor: const Color(0xFFF5F5F5),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    errorText: _errorMessage,
                    errorStyle: const TextStyle(color: Color(0xFFE53935)),
                  ),
                  style: const TextStyle(color: textDark),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return '请输入用户ID';
                    }
                    return null;
                  },
                  onFieldSubmitted: (_) => _onConfirm(),
                ),
                const SizedBox(height: 8),
                const Text(
                  '提示：可输入纯数字用户ID或完整JID地址',
                  style: TextStyle(
                    color: textSecondary,
                    fontSize: 12,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                // 按钮行
                Row(
                  children: [
                    // 取消按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: _isLoading ? null : () => Navigator.pop(context, false),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: Text(
                            '取消',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                              color: _isLoading ? textSecondary : primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // 确定按钮
                    Expanded(
                      child: GestureDetector(
                        onTap: _isLoading ? null : _onConfirm,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: primaryBlue,
                                  ),
                                )
                              : const Text(
                                  '确定',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                    color: primaryBlue,
                                  ),
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onConfirm() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final input = _controller.text.trim();
      final session = widget.ref.read(imSessionProvider);

      if (session == null) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'IM 会话未初始化，请重新登录';
        });
        return;
      }

      // v2.7.1: 解析输入并构建 bareJid
      String userBareJid;

      if (input.contains('@')) {
        // 完整JID格式
        userBareJid = JidHelper.normalizeBareJid(input);
      } else {
        // 纯数字或用户名：构建JID（从当前用户 JID 获取 domain）
        userBareJid = session.buildJid(input);
      }

      // v18: 从 ApiUsers 查询 uid（业务数据）
      int userId = 0;
      final apiUsersDao = widget.ref.read(apiUsersDaoProvider);
      final apiUser = await apiUsersDao.getByBareJid(userBareJid);
      if (apiUser != null && apiUser.uid != null) {
        userId = apiUser.uid!;
      }

      // 检查权限
      final checkUseCase =
          widget.ref.read(checkCanStartConversationUseCaseProvider);
      final (canStart, reason) = checkUseCase.check(userId);

      if (!canStart) {
        setState(() {
          _isLoading = false;
          _errorMessage = reason ?? '无法与该用户发起聊天';
        });
        return;
      }

      // v18: 优先从 ApiUsers 获取用户信息
      String nickname = input;
      String? avatarUrl;

      if (apiUser != null) {
        // 从业务数据获取
        nickname = apiUser.name ?? input;
        avatarUrl = apiUser.avatar;
      } else if (userId > 0) {
        // 缓存未命中且有 uid，尝试从后端获取
        try {
          final userRepository = widget.ref.read(userRepositoryProvider);
          final user = await userRepository.getUserById(userId);
          nickname = user.nickname.isNotEmpty ? user.nickname : user.email;
          avatarUrl = user.avatar;
        } catch (e) {
          // 获取用户信息失败，使用默认值
          imLogWarn('获取用户信息失败: $e', tag: 'StartChat');
        }
      }

      // 创建联系人信息
      final contactInfo = ContactInfo(
        userBareJid: userBareJid,
        nickname: nickname,
        avatar: avatarUrl,
        uid: userId,
      );

      // 获取或创建会话
      final conversation = await widget.ref.read(
        getOrCreateConversationProvider(contactInfo).future,
      );

      if (!mounted) return;

      // 关闭对话框
      Navigator.pop(context, true);

      // 导航到聊天详情页
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatDetailPage(conversation: conversation),
        ),
      );
    } catch (e) {
      setState(() {
        _isLoading = false;
        _errorMessage = '发起聊天失败: $e';
      });
    }
  }
}
