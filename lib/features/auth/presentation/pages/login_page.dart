import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/config/app_settings.dart';
import '../../../../core/i18n/app_localizations.dart';
import '../../../../shared/debug/build_info_page.dart';
import '../../../../shared/debug/env_switch_page.dart';
import '../../../../shared/widgets/overlay/overlay.dart';
import '../../../im_v2/presentation/pages/debug/debug_lifecycle_panel.dart';
import '../../../im_v2/presentation/services/push_initializer.dart';
import '../providers/auth_provider.dart';
import '../widgets/password_field.dart';

/// 登录页面
///
/// 基于 Figma 设计稿 (973:14714)
/// 响应式布局：移动端全屏 / 桌面端卡片居中
class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width >= 840;

    return Scaffold(
      body: Stack(
        children: [
          _LoginBackground(
            child: isDesktop
                ? _buildDesktopLayout(context)
                : _buildMobileLayout(context),
          ),
          // 内部测试模式显示环境切换入口
          if (AppSettings.canModifyConfig)
            _buildEnvSwitchButton(context),
          // 编译信息入口（非审核模式，Release 也显示）
          if (shouldShowBuildInfo) _buildBuildInfoButton(context),
          // IM 生命周期监控入口（非审核模式）
          if (shouldShowBuildInfo) _buildLifecycleButton(context),
        ],
      ),
    );
  }

  /// 构建环境切换按钮 - 仅内部测试模式可见 (DIST=internal)
  Widget _buildEnvSwitchButton(BuildContext context) {
    final env = AppSettings.current;
    final envLabel = switch (env) {
      ServerEnv.dev => 'DEV',
      ServerEnv.staging => 'STG',
      ServerEnv.prod => 'PROD',
    };
    final envColor = switch (env) {
      ServerEnv.dev => Colors.orange,
      ServerEnv.staging => Colors.purple,
      ServerEnv.prod => Colors.green,
    };

    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      right: 16,
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const EnvSwitchPage()),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: envColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: envColor.withValues(alpha: 0.3)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bug_report, size: 14, color: envColor),
              const SizedBox(width: 4),
              Text(
                envLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: envColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 构建编译信息按钮 - 非审核模式可见（Release 也显示）
  Widget _buildBuildInfoButton(BuildContext context) {
    return Positioned(
      top: MediaQuery.of(context).padding.top + 8,
      left: 16,
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const BuildInfoPage()),
        ),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Icon(
            Icons.info_outline,
            size: 18,
            color: Colors.black54,
          ),
        ),
      ),
    );
  }

  /// 构建 IM 生命周期监控按钮 - 用于查看登出后组件状态
  Widget _buildLifecycleButton(BuildContext context) {
    return Positioned(
      bottom: MediaQuery.of(context).padding.bottom + 16,
      left: 16,
      child: GestureDetector(
        onTap: () => _showLifecyclePanel(context),
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.blue.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.monitor_heart_outlined, size: 16, color: Colors.blue),
              SizedBox(width: 4),
              Text(
                'IM',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Colors.blue,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 显示 IM 生命周期监控面板
  void _showLifecyclePanel(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.3,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => Column(
          children: [
            // 拖动指示器
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[300],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // 标题
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(Icons.monitor_heart_outlined, color: Colors.blue),
                  SizedBox(width: 8),
                  Text(
                    'IM 生命周期监控',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // 生命周期面板
            const Expanded(
              child: SingleChildScrollView(
                child: Card(
                  margin: EdgeInsets.all(8),
                  child: DebugLifecyclePanel(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Card(
          elevation: 8,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: _buildForm(context),
          ),
        ),
      ),
    );
  }

  Widget _buildMobileLayout(BuildContext context) {
    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Figma 设计稿基于 874px 高度，内容区域 730px (去掉状态栏54px和navbar 90px)
          // 使用比例计算各元素位置
          final contentHeight = constraints.maxHeight;

          // 使用 SingleChildScrollView 防止小屏幕溢出
          return SingleChildScrollView(
            child: Padding(
              // Figma: left 30px, right 30px (屏幕宽 402px, 内容宽 342px)
              padding: const EdgeInsets.symmetric(horizontal: 30),
              child: _buildForm(context, contentHeight),
            ),
          );
        },
      ),
    );
  }

  Widget _buildForm(BuildContext context, [double? contentHeight]) {
    final l10n = AppLocalizations.of(context);

    // Figma 设计稿颜色 (973:14714)
    const primaryBlue = Color(0xFF166FFF);
    const textDark = Color(0xFF222222);
    const hintGray = Color(0xFF999999);

    // Figma 设计稿基准高度 (内容区域，去掉状态栏和 navbar)
    // 页面高度 874px - 状态栏 54px - navbar 90px = 730px
    const figmaContentHeight = 730.0;

    // Figma 设计稿中的绝对位置（相对于状态栏底部）
    // 标题 top: 121px - 54px = 67px
    // 邮箱标签 top: 223px - 54px = 169px
    // 邮箱输入框 top: 265px - 54px = 211px
    // 密码标签 top: 347px - 54px = 293px
    // 密码输入框 top: 389px - 54px = 335px
    // 忘记密码 top: 459px - 54px = 405px
    // 登录按钮 top: 662px - 54px = 608px
    // 登录按钮 bottom: 712px - 54px = 658px
    // 底部空间: 730px - 658px = 72px

    // 计算比例因子（用于适配不同屏幕高度）
    final scale = contentHeight != null ? contentHeight / figmaContentHeight : 1.0;

    // 使用比例计算间距
    final topPadding = 67.0 * scale; // 标题顶部间距
    final titleToEmailLabel = 102.0 * scale; // 标题到邮箱标签
    final labelToInput = 20.0 * scale; // 标签到输入框
    final emailToPasswordLabel = 32.0 * scale; // 邮箱输入框到密码标签
    final inputToForgot = 20.0 * scale; // 密码输入框到忘记密码
    final bottomPadding = 72.0 * scale; // 登录按钮底部到底部

    // 计算表单固定元素总高度
    // 标题(22) + 邮箱标签(22) + 邮箱输入(50) + 密码标签(22) + 密码输入(50) + 忘记密码(22) + 登录按钮(50)
    const fixedHeight = 22.0 + 22.0 + 50.0 + 22.0 + 50.0 + 22.0 + 50.0; // = 238px

    // 计算间距总高度
    final spacingHeight = topPadding +
        titleToEmailLabel +
        labelToInput +
        emailToPasswordLabel +
        labelToInput +
        inputToForgot +
        bottomPadding;

    // 剩余空间用于 Spacer（忘记密码到登录按钮之间）
    final remainingSpace = contentHeight != null
        ? (contentHeight - fixedHeight - spacingHeight).clamp(20.0, double.infinity)
        : 150.0; // 默认最小间距

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Figma: top 121px (减去 SafeArea ~54px ≈ 67px)
          SizedBox(height: topPadding),
          // 欢迎标题 - Figma: 22px, Medium
          Text(
            l10n.loginWelcome,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w500,
              color: textDark,
            ),
          ),
          // Figma: 邮箱标签 top 223px, 标题 top 121px, 差值 102px
          SizedBox(height: titleToEmailLabel),

          // 邮箱标签 - Figma: 17px, icon 18px
          _buildLabel(l10n.email, Icons.email_outlined, textDark),
          // Figma: 输入框 top 265px, 标签 top 223px, 差值 42px - 22px(标签高度) = 20px
          SizedBox(height: labelToInput),
          // 邮箱输入框 - Figma: 圆角 30px, 高度 50px, 白色背景
          TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(fontSize: 17, color: textDark),
            decoration: _buildInputDecoration(l10n.emailHint, hintGray),
            validator: (value) {
              if (value == null || value.isEmpty) return l10n.emailRequired;
              if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(value)) {
                return l10n.emailInvalid;
              }
              return null;
            },
          ),
          // Figma: 密码标签 top 347px, 邮箱输入框 bottom 315px, 差值 32px
          SizedBox(height: emailToPasswordLabel),

          // 密码标签
          _buildLabel(l10n.password, Icons.lock_outline, textDark),
          SizedBox(height: labelToInput),
          // 密码输入框
          PasswordField(
            controller: _passwordController,
            labelText: '',
            style: const TextStyle(fontSize: 17, color: textDark),
            decoration: _buildPasswordDecoration(l10n.emailHint, hintGray),
            validator: (value) {
              if (value == null || value.isEmpty) return l10n.passwordRequired;
              if (value.length < 6) return l10n.passwordTooShort;
              return null;
            },
          ),
          // Figma: 忘记密码 top 459px, 密码输入框 bottom 439px, 差值 20px
          SizedBox(height: inputToForgot),

          // 忘记密码 - Figma: 15px, right aligned
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => context.push('/reset-password'),
              style: TextButton.styleFrom(
                foregroundColor: textDark,
                padding: EdgeInsets.zero,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                l10n.forgotPassword,
                style: const TextStyle(fontSize: 15),
              ),
            ),
          ),

          // 动态间距：忘记密码到登录按钮之间
          SizedBox(height: remainingSpace),

          // 登录按钮 - Figma: 圆角 30px, 高度 50px, #166FFF
          SizedBox(
            width: double.infinity,
            height: 50,
            child: ElevatedButton(
              onPressed: _isLoading ? null : _handleLogin,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
                elevation: 0,
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      l10n.login,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),

          // Figma: 登录按钮底部到 navbar 顶部约 72px
          SizedBox(height: bottomPadding),
        ],
      ),
    );
  }

  /// 构建标签行 - Figma: icon 18px, text 17px
  Widget _buildLabel(String text, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w400,
            color: color,
          ),
        ),
      ],
    );
  }

  /// 构建输入框装饰 - Figma: 圆角 30px, 白色背景, 无边框
  InputDecoration _buildInputDecoration(String hint, Color hintColor) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: hintColor, fontSize: 17),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide.none,
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: Colors.red, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: Colors.red, width: 1),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 25, vertical: 14),
    );
  }

  /// 构建密码输入框装饰 - Figma: 圆角 30px, 白色背景, 无边框
  InputDecoration _buildPasswordDecoration(String hint, Color hintColor) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: hintColor, fontSize: 17),
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: BorderSide.none,
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: Colors.red, width: 1),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(30),
        borderSide: const BorderSide(color: Colors.red, width: 1),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 25, vertical: 14),
      // PasswordField 会自动添加 suffixIcon
    );
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      // 异常驱动模式：成功直接更新 state，失败抛出异常
      await ref.read(authProvider.notifier).login(
            _emailController.text.trim(),
            _passwordController.text,
          );

      if (mounted) {
        // 检查是否首次登录需要修改密码
        final authState = ref.read(authProvider);
        if (authState.isFirstLogin) {
          // 首次登录，跳转到修改密码页面
          AppToast.info(context, AppLocalizations.of(context).firstLoginChangePassword);
          context.go('/change-password');
        } else {
          // 登录成功后检查通知权限（带 context 显示弹窗）
          // ignore: use_build_context_synchronously
          await PushInitializer.requestNotificationPermission(context);
          // 正常登录，跳转到首页
          if (mounted) context.go('/');
        }
      }
    } catch (e) {
      // 登录失败，显示友好的错误提示
      if (mounted) {
        final errorMessage = _formatLoginError(e);
        AppToast.error(context, errorMessage);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// 格式化登录错误信息为用户友好的提示
  String _formatLoginError(Object error) {
    final l10n = AppLocalizations.of(context);

    // 如果是 Exception，优先使用其消息（已经被 ServerErrorMessages 格式化过）
    if (error is Exception) {
      final message = error.toString();
      // Exception.toString() 格式为 "Exception: 消息内容"
      if (message.startsWith('Exception: ')) {
        final extractedMessage = message.substring(11);
        if (extractedMessage.isNotEmpty) {
          return extractedMessage;
        }
      }
    }

    final errorStr = error.toString().toLowerCase();

    // 根据错误类型返回友好提示
    if (errorStr.contains('401') ||
        errorStr.contains('unauthorized') ||
        errorStr.contains('invalid') ||
        errorStr.contains('incorrect')) {
      return l10n.loginInvalidCredentials;
    }

    if (errorStr.contains('network') ||
        errorStr.contains('connection') ||
        errorStr.contains('timeout') ||
        errorStr.contains('socket')) {
      return l10n.networkError;
    }

    if (errorStr.contains('server') || errorStr.contains('500')) {
      return l10n.serverError;
    }

    // 默认提示
    return l10n.loginFailed;
  }
}

/// 登录页背景 - Figma 设计稿 (973:14714)
///
/// 结构：
/// - 基础背景：#F6F7FB
/// - 顶部渐变叠加层：#166FFF (50% opacity) → #F6F7FB，高度 212px
class _LoginBackground extends StatelessWidget {
  const _LoginBackground({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF6F7FB), // 基础背景色
      child: Stack(
        children: [
          // 顶部渐变叠加层
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 212,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x80166FFF), // #166FFF with 50% opacity
                    Color(0xFFF6F7FB), // 渐变到基础背景色
                  ],
                ),
              ),
            ),
          ),
          // 内容
          child,
        ],
      ),
    );
  }
}
