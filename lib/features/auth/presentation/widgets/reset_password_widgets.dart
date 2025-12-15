import 'package:flutter/material.dart';

/// 重置密码页面颜色常量
class ResetPasswordColors {
  static const primaryBlue = Color(0xFF166FFF);
  static const textDark = Color(0xFF222222);
  static const hintGray = Color(0xFF999999);
  static const background = Color(0xFFF6F7FB);
}

/// 重置密码页背景组件
///
/// 与登录页使用相同的渐变背景样式
class ResetPasswordBackground extends StatelessWidget {
  const ResetPasswordBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: ResetPasswordColors.background,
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
                    Color(0x80166FFF),
                    ResetPasswordColors.background,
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

/// 表单标签行组件
///
/// Figma 设计稿: icon 18px, text 17px
class FormLabelRow extends StatelessWidget {
  const FormLabelRow({
    super.key,
    required this.text,
    required this.icon,
    this.color = ResetPasswordColors.textDark,
  });

  final String text;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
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
}

/// 认证页面输入框装饰构建器
///
/// Figma 设计稿: 圆角 30px, 白色背景
class AuthInputDecoration {
  /// 基础输入框装饰
  static InputDecoration basic({
    required String hint,
    Color hintColor = ResetPasswordColors.hintGray,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: hintColor, fontSize: 17),
      filled: true,
      fillColor: Colors.white,
      border: _border,
      enabledBorder: _border,
      focusedBorder: _border,
      errorBorder: _errorBorder,
      focusedErrorBorder: _errorBorder,
      contentPadding: const EdgeInsets.symmetric(horizontal: 25, vertical: 14),
    );
  }

  /// 带后缀的输入框装饰
  static InputDecoration withSuffix({
    required String hint,
    required Widget suffix,
    Color hintColor = ResetPasswordColors.hintGray,
  }) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: hintColor, fontSize: 17),
      filled: true,
      fillColor: Colors.white,
      border: _border,
      enabledBorder: _border,
      focusedBorder: _border,
      errorBorder: _errorBorder,
      focusedErrorBorder: _errorBorder,
      contentPadding: const EdgeInsets.symmetric(horizontal: 25, vertical: 14),
      suffixIcon: Padding(
        padding: const EdgeInsets.only(right: 25),
        child: suffix,
      ),
      suffixIconConstraints: const BoxConstraints(minHeight: 22),
    );
  }

  static final _border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(30),
    borderSide: BorderSide.none,
  );

  static final _errorBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(30),
    borderSide: const BorderSide(color: Colors.red, width: 1),
  );
}

/// 获取验证码按钮
class GetVerificationCodeButton extends StatelessWidget {
  const GetVerificationCodeButton({
    super.key,
    required this.countdownSeconds,
    required this.isSending,
    required this.buttonText,
    this.onPressed,
  });

  final int countdownSeconds;
  final bool isSending;
  final String buttonText;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isDisabled = isSending || countdownSeconds > 0;

    return GestureDetector(
      onTap: isDisabled ? null : onPressed,
      child: Text(
        countdownSeconds > 0 ? '${countdownSeconds}s' : buttonText,
        style: TextStyle(
          fontSize: 17,
          color: isDisabled
              ? ResetPasswordColors.hintGray
              : ResetPasswordColors.textDark,
        ),
      ),
    );
  }
}
