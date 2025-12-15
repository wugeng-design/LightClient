/// 密码输入框组件
///
/// 功能职责：
/// - 提供统一的密码输入界面
/// - 支持密码显示/隐藏切换
/// - 提供密码验证功能
/// - 支持自定义样式和验证规则
///
/// 使用场景：
/// - 登录页面
/// - 注册页面
/// - 修改密码页面
/// - 任何需要密码输入的地方

import 'package:flutter/material.dart';

class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String labelText;
  final String? Function(String?)? validator;
  final InputDecoration? decoration;
  final TextStyle? style;
  final bool enabled;
  final VoidCallback? onChanged;

  const PasswordField({
    super.key,
    required this.controller,
    this.labelText = '密码',
    this.validator,
    this.decoration,
    this.style,
    this.enabled = true,
    this.onChanged,
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscureText = true;

  void _toggleObscureText() {
    setState(() {
      _obscureText = !_obscureText;
    });
  }

  @override
  Widget build(BuildContext context) {
    // 构建显示/隐藏密码的按钮
    final suffixIcon = IconButton(
      icon: Icon(_obscureText ? Icons.visibility_off : Icons.visibility),
      onPressed: _toggleObscureText,
    );

    // 如果提供了自定义 decoration，合并 suffixIcon
    final decoration = widget.decoration != null
        ? widget.decoration!.copyWith(suffixIcon: suffixIcon)
        : InputDecoration(
            labelText: widget.labelText,
            prefixIcon: const Icon(Icons.lock),
            suffixIcon: suffixIcon,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          );

    return TextFormField(
      controller: widget.controller,
      obscureText: _obscureText,
      enabled: widget.enabled,
      style: widget.style,
      onChanged: widget.onChanged != null ? (_) => widget.onChanged!() : null,
      decoration: decoration,
      validator: widget.validator ?? _defaultValidator,
    );
  }

  String? _defaultValidator(String? value) {
    if (value == null || value.isEmpty) {
      return '请输入${widget.labelText}';
    }
    if (value.length < 6) {
      return '${widget.labelText}长度不能少于6位';
    }
    return null;
  }
}
