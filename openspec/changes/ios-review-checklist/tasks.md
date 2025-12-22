# iOS 审核修复任务清单

## 任务概览

| 任务 | 优先级 | 预估改动 | 状态 |
|------|--------|----------|------|
| 实现账号删除功能 | P0 | 3 文件 | 待开始 |
| 添加隐私政策页面 | P0 | 2 文件 | 待开始 |
| 本地化权限描述 | P1 | 1 文件 | 待开始 |
| 添加用户协议 | P1 | 2 文件 | 待开始 |
| 完善关于页面 | P2 | 1 文件 | 待开始 |

---

## 任务 1: 实现账号删除功能 [P0]

### 1.1 添加国际化文本

**文件**: `lib/core/i18n/app_localizations.dart`

添加以下字段:
```dart
// 账号删除相关
String get deleteAccount => _localizedValues['deleteAccount'] ?? '删除账号';
String get deleteAccountTitle => _localizedValues['deleteAccountTitle'] ?? '删除账号';
String get deleteAccountWarning => _localizedValues['deleteAccountWarning'] ??
    '删除账号将永久清除您的所有数据，包括：\n\n• 个人信息\n• 学习记录\n• 聊天消息\n• 收藏内容\n\n此操作不可撤销！';
String get deleteAccountConfirm => _localizedValues['deleteAccountConfirm'] ?? '确认删除';
String get deleteAccountInputHint => _localizedValues['deleteAccountInputHint'] ?? '请输入"删除"确认';
String get deleteAccountSuccess => _localizedValues['deleteAccountSuccess'] ?? '账号已删除';
```

### 1.2 添加删除账号 API

**文件**: `lib/features/auth/data/datasources/auth_remote_datasource.dart`

```dart
/// 删除账号
Future<void> deleteAccount();
```

**文件**: `lib/features/auth/data/datasources/auth_remote_datasource_impl.dart`

```dart
@override
Future<void> deleteAccount() async {
  await _httpClient.delete('/api/v1/user/account');
}
```

### 1.3 添加删除账号 UseCase

**文件**: `lib/features/auth/domain/usecases/delete_account_usecase.dart`

```dart
import '../repositories/auth_repository.dart';

class DeleteAccountUseCase {
  final AuthRepository _repository;

  DeleteAccountUseCase(this._repository);

  Future<void> call() async {
    await _repository.deleteAccount();
  }
}
```

### 1.4 更新 AuthRepository

**文件**: `lib/features/auth/domain/repositories/auth_repository.dart`

```dart
/// 删除账号
Future<void> deleteAccount();
```

**文件**: `lib/features/auth/data/repositories/auth_repository_impl.dart`

```dart
@override
Future<void> deleteAccount() async {
  await _remoteDataSource.deleteAccount();
  // 清理本地数据
  await _localDataSource.clearAllData();
}
```

### 1.5 添加删除账号对话框

**文件**: `lib/features/profile/presentation/widgets/profile/profile_dialogs.dart`

在 `ProfileDialogs` 类中添加：

```dart
/// 显示删除账号确认对话框
static Future<void> showDeleteAccountDialog(
  BuildContext context,
  WidgetRef ref,
  AppLocalizations l10n,
) async {
  final TextEditingController controller = TextEditingController();
  bool isDeleting = false;

  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            const SizedBox(width: 8),
            Text(l10n.deleteAccountTitle),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.deleteAccountWarning,
              style: TextStyle(height: 1.5),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: controller,
              decoration: InputDecoration(
                hintText: l10n.deleteAccountInputHint,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: isDeleting ? null : () => Navigator.of(context).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: isDeleting || controller.text != '删除'
                ? null
                : () async {
                    setState(() => isDeleting = true);
                    try {
                      await ref.read(authProvider.notifier).deleteAccount();
                      Navigator.of(context).pop(true);
                    } catch (e) {
                      setState(() => isDeleting = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('删除失败: $e')),
                      );
                    }
                  },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: isDeleting
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.deleteAccountConfirm),
          ),
        ],
      ),
    ),
  );

  if (confirmed == true && context.mounted) {
    // 账号删除成功，跳转登录页
    context.go('/login');
  }
}
```

### 1.6 在 Profile 页面添加入口

**文件**: `lib/features/profile/presentation/pages/profile_page.dart`

在"账号安全"部分添加：

```dart
ProfileSettingsSection(
  theme: theme,
  title: l10n.accountSecurity,
  items: [
    ProfileSettingItem(
      icon: Icons.lock_outline,
      title: l10n.changePassword,
      onTap: () => context.push('/change-password'),
    ),
    ProfileSettingItem(
      icon: Icons.delete_forever_outlined,
      title: l10n.deleteAccount,
      iconColor: Colors.red,
      textColor: Colors.red,
      onTap: () => ProfileDialogs.showDeleteAccountDialog(
        context,
        ref,
        l10n,
      ),
    ),
  ],
),
```

### 1.7 更新 AuthProvider

**文件**: `lib/features/auth/presentation/providers/auth_provider.dart`

```dart
/// 删除账号
Future<void> deleteAccount() async {
  final deleteAccountUseCase = ref.read(deleteAccountUseCaseProvider);
  await deleteAccountUseCase();

  // 清理状态
  state = const AuthState.unauthenticated();
}
```

---

## 任务 2: 添加隐私政策页面 [P0]

### 2.1 创建隐私政策页面

**文件**: `lib/features/profile/presentation/pages/privacy_policy_page.dart`

```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/core.dart';

/// 隐私政策页面
class PrivacyPolicyPage extends ConsumerWidget {
  const PrivacyPolicyPage({super.key});

  // TODO: 替换为实际的隐私政策 URL
  static const String privacyPolicyUrl = 'https://your-domain.com/privacy';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.privacyPolicy),
        backgroundColor: theme.surface,
        actions: [
          IconButton(
            icon: Icon(Icons.open_in_browser),
            onPressed: () => _openInBrowser(),
          ),
        ],
      ),
      body: _buildContent(theme, l10n),
    );
  }

  Widget _buildContent(AppThemeExtension theme, AppLocalizations l10n) {
    // 可以使用 WebView 或 内嵌文本
    // 这里使用内嵌文本示例
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Arise Edx 隐私政策',
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: theme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '更新日期：2024年12月',
            style: TextStyle(color: theme.textSecondary),
          ),
          const SizedBox(height: 24),

          _buildSection(
            theme,
            '一、信息收集',
            '''我们收集以下类型的信息：

1. 账号信息：注册时提供的邮箱、密码（加密存储）
2. 个人资料：昵称、头像等您选择提供的信息
3. 学习数据：课程进度、作业提交记录
4. 通讯数据：与其他用户的即时消息（端到端加密）
5. 设备信息：设备型号、操作系统版本（用于优化体验）''',
          ),

          _buildSection(
            theme,
            '二、信息使用',
            '''我们使用收集的信息用于：

1. 提供、维护和改进我们的服务
2. 个性化您的学习体验
3. 与您沟通服务相关信息
4. 保障账号安全''',
          ),

          _buildSection(
            theme,
            '三、信息共享',
            '''我们不会出售您的个人信息。仅在以下情况共享：

1. 获得您的明确同意
2. 法律要求
3. 保护用户或公众安全''',
          ),

          _buildSection(
            theme,
            '四、数据安全',
            '''我们采取行业标准的安全措施保护您的数据，包括：

1. SSL/TLS 加密传输
2. 敏感数据加密存储
3. 定期安全审计''',
          ),

          _buildSection(
            theme,
            '五、您的权利',
            '''您可以：

1. 访问和更新您的个人信息
2. 删除您的账号和数据
3. 导出您的数据
4. 撤回同意''',
          ),

          _buildSection(
            theme,
            '六、联系我们',
            '''如有隐私相关问题，请联系：

邮箱：privacy@ariseedx.com
地址：[公司地址]''',
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Widget _buildSection(AppThemeExtension theme, String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: theme.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: TextStyle(
              fontSize: 15,
              height: 1.6,
              color: theme.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openInBrowser() async {
    final uri = Uri.parse(privacyPolicyUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}
```

### 2.2 添加路由

**文件**: `lib/app/router/app_router.dart`

```dart
GoRoute(
  path: '/privacy-policy',
  name: RouteNames.privacyPolicy,
  builder: (context, state) => const PrivacyPolicyPage(),
),
```

### 2.3 在 Profile 页面添加入口

**文件**: `lib/features/profile/presentation/pages/profile_page.dart`

在"更多功能"部分添加：

```dart
ProfileSettingsSection(
  theme: theme,
  title: l10n.more,
  items: [
    ProfileSettingItem(
      icon: Icons.privacy_tip_outlined,
      title: l10n.privacyPolicy,
      onTap: () => context.push('/privacy-policy'),
    ),
    ProfileSettingItem(
      icon: Icons.description_outlined,
      title: l10n.userAgreement,
      onTap: () => context.push('/user-agreement'),
    ),
    ProfileSettingItem(
      icon: Icons.help_outline,
      title: l10n.feedbackTitle,
      onTap: () => context.push('/feedback'),
    ),
    ProfileSettingItem(
      icon: Icons.info_outline,
      title: l10n.aboutUs,
      onTap: () => context.push('/about'),
    ),
  ],
),
```

### 2.4 添加国际化文本

```dart
String get privacyPolicy => _localizedValues['privacyPolicy'] ?? '隐私政策';
String get userAgreement => _localizedValues['userAgreement'] ?? '用户协议';
```

---

## 任务 3: 本地化权限描述 [P1]

### 3.1 创建/更新中文权限描述

**文件**: `ios/Runner/zh-Hans.lproj/InfoPlist.strings`

```
/* 相机权限 */
NSCameraUsageDescription = "需要访问相机以拍摄照片和视频";

/* 麦克风权限 */
NSMicrophoneUsageDescription = "需要访问麦克风以录制视频音频";

/* 相册读取权限 */
NSPhotoLibraryUsageDescription = "需要访问相册以选择图片和视频";

/* 相册写入权限 */
NSPhotoLibraryAddUsageDescription = "需要访问相册以保存图片和视频";
```

### 3.2 确保 Xcode 项目配置正确

在 Xcode 中确认 `zh-Hans` 本地化已添加到 `InfoPlist.strings`。

---

## 任务 4: 添加用户协议 [P1]

与隐私政策类似，创建 `UserAgreementPage`。

**文件**: `lib/features/profile/presentation/pages/user_agreement_page.dart`

内容结构：
1. 服务条款
2. 用户行为规范
3. 知识产权
4. 免责声明
5. 争议解决

---

## 任务 5: 完善关于页面 [P2]

**文件**: `lib/features/profile/presentation/pages/about_page.dart`

移除 `TODO` 注释和占位文案，替换为正式内容。

---

## 后端 API 需求

### 删除账号 API

```
DELETE /api/v1/user/account
Authorization: Bearer {token}

Response:
{
  "success": true,
  "message": "账号已删除"
}
```

需要后端处理：
1. 删除用户记录
2. 删除关联的学习数据
3. 删除 IM 相关数据（或标记为已删除）
4. 清理上传的文件
5. 注销登录 token

---

## 验收标准

### 账号删除功能
- [ ] Profile 页面显示"删除账号"入口
- [ ] 点击后显示警告对话框
- [ ] 需输入"删除"确认
- [ ] 调用 API 成功后清理本地数据
- [ ] 跳转到登录页

### 隐私政策
- [ ] Profile 页面显示"隐私政策"入口
- [ ] 可查看隐私政策内容
- [ ] 可在浏览器中打开

### 权限描述
- [ ] 中文系统下权限弹窗显示中文描述
- [ ] 英文系统下权限弹窗显示英文描述
