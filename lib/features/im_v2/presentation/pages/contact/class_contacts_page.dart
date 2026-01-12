/// 班级成员页面
///
/// 显示指定班级的成员列表，支持角色筛选
///
/// API: GET /api/v1/classes/{classId}/members
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/i18n/app_localizations.dart';
import '../../../../../shared/di/shared_dependency_injection.dart';
import '../../../../../shared/domain/entities/class_members.dart';
import '../../../../../shared/domain/entities/member_info.dart';
import '../../../domain/entities/contact_info.dart';
import '../../theme/im_design_tokens.dart';
import '../../widgets/base/im_avatar.dart';
import '../contact/contact_detail_page.dart';

/// 班级成员页面
class ClassContactsPage extends ConsumerStatefulWidget {
  const ClassContactsPage({
    super.key,
    required this.classId,
    required this.className,
  });

  /// 班级 ID
  final int classId;

  /// 班级名称（用于显示）
  final String className;

  @override
  ConsumerState<ClassContactsPage> createState() => _ClassContactsPageState();
}

class _ClassContactsPageState extends ConsumerState<ClassContactsPage> {
  List<ContactInfo>? _contacts;
  bool _isLoading = true;
  String? _errorMessage;

  /// 当前选中的角色筛选（null 表示全部）
  String? _selectedRole;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  Future<void> _loadContacts() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // API: GET /api/v1/classes/{classId}/members
      final datasource = ref.read(classRemoteDatasourceProvider);
      final membersDto = await datasource.getClassMembers(
        classId: widget.classId,
        roles: _selectedRole,
      );

      // 将 MemberInfo 转换为 ContactInfo
      final contacts = _convertToContactInfo(membersDto.toEntity());

      if (mounted) {
        setState(() {
          _contacts = contacts;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  /// 将 ClassMembers 转换为 ContactInfo 列表
  List<ContactInfo> _convertToContactInfo(ClassMembers members) {
    final result = <ContactInfo>[];

    // 添加高级教师
    for (final m in members.seniorTeachers) {
      result.add(_memberToContact(m, UserRole.seniorTeacher));
    }

    // 添加教师
    for (final m in members.teachers) {
      result.add(_memberToContact(m, UserRole.teacher));
    }

    // 添加班长
    for (final m in members.classMonitors) {
      result.add(_memberToContact(m, UserRole.classMonitor));
    }

    // 添加学生
    for (final m in members.students) {
      result.add(_memberToContact(m, UserRole.student));
    }

    return result;
  }

  ContactInfo _memberToContact(MemberInfo member, UserRole role) {
    return ContactInfo(
      uid: member.id,
      userBareJid: member.bareJid ?? '',
      nickname: member.nickname,
      avatar: member.avatar,
      gender: Gender.fromInt(member.gender ?? 0),
      role: role,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = ImDesignTokens.colorSchemeOf(context);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: _buildAppBar(colors, l10n),
      body: Column(
        children: [
          _buildRoleFilter(colors, l10n),
          Expanded(child: _buildBody(colors, l10n)),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ImColorScheme colors, AppLocalizations l10n) {
    return AppBar(
      backgroundColor: colors.surface,
      elevation: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios, color: colors.textPrimary),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Text(
        widget.className,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
      centerTitle: true,
    );
  }

  Widget _buildRoleFilter(ImColorScheme colors, AppLocalizations l10n) {
    return Container(
      color: colors.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _buildFilterChip(
              label: l10n.all,
              isSelected: _selectedRole == null,
              onTap: () => _onRoleChanged(null),
              colors: colors,
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              label: l10n.students,
              isSelected: _selectedRole == 'student',
              onTap: () => _onRoleChanged('student'),
              colors: colors,
            ),
            const SizedBox(width: 8),
            _buildFilterChip(
              label: l10n.teachers,
              isSelected: _selectedRole == 'teacher',
              onTap: () => _onRoleChanged('teacher'),
              colors: colors,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    required ImColorScheme colors,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? colors.primary : colors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? colors.primary : colors.divider,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected ? Colors.white : colors.textSecondary,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  void _onRoleChanged(String? role) {
    if (_selectedRole != role) {
      setState(() => _selectedRole = role);
      _loadContacts();
    }
  }

  Widget _buildBody(ImColorScheme colors, AppLocalizations l10n) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.error_outline, size: 48, color: colors.error),
            const SizedBox(height: 16),
            Text(
              l10n.loadFailed,
              style: TextStyle(color: colors.textSecondary),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadContacts,
              child: Text(l10n.retry),
            ),
          ],
        ),
      );
    }

    if (_contacts == null || _contacts!.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.people_outline, size: 48, color: colors.textTertiary),
            const SizedBox(height: 16),
            Text(
              l10n.noContacts,
              style: TextStyle(color: colors.textSecondary),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      itemCount: _contacts!.length,
      itemBuilder: (context, index) {
        final contact = _contacts![index];
        return _buildContactTile(contact, colors);
      },
    );
  }

  Widget _buildContactTile(ContactInfo contact, ImColorScheme colors) {
    return ListTile(
      leading: ImAvatar(
        bareJid: contact.userBareJid,
        name: contact.nickname,
        avatarUrl: contact.avatar,
        size: 40,
      ),
      title: Text(
        contact.nickname,
        style: TextStyle(
          color: colors.textPrimary,
          fontSize: 16,
        ),
      ),
      subtitle: contact.role != UserRole.student
          ? Text(
              _getRoleLabel(contact.role),
              style: TextStyle(
                color: colors.primary,
                fontSize: 12,
              ),
            )
          : null,
      trailing: Icon(
        Icons.chevron_right,
        color: colors.textTertiary,
      ),
      onTap: () => _navigateToContactDetail(contact),
    );
  }

  String _getRoleLabel(UserRole role) {
    final l10n = AppLocalizations.of(context);
    switch (role) {
      case UserRole.admin:
      case UserRole.superAdmin:
        return l10n.admin;
      case UserRole.teacher:
      case UserRole.seniorTeacher:
        return l10n.teacher;
      default:
        return '';
    }
  }

  void _navigateToContactDetail(ContactInfo contact) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ContactDetailPage(contact: contact)),
    );
  }
}
