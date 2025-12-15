import 'package:flutter/material.dart';
import '../core/i18n/app_localizations.dart';
import '../core/themes/core/theme_extension.dart';

/// 启动画面组件
///
/// 基于 Figma 设计稿 (1442:10158)
/// 品牌: 光遇Light
/// Slogan: 让陪伴 更有温度
///
/// 注意: 闪屏页背景为固定的浅色图片，因此始终使用 light 主题颜色
/// 以确保文字可读性，不随用户主题设置变化
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  // 使用 light 主题颜色（因为背景是固定的浅色图片）
  static const _theme = AppThemeExtension.light;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 背景图片 - 光线效果
          Positioned.fill(
            child: Image.asset(
              'assets/images/splash/splash_background.png',
              fit: BoxFit.cover,
            ),
          ),

          // 主体内容
          SafeArea(
            child: Column(
              children: [
                const Spacer(flex: 2),

                // App Logo
                Image.asset(
                  'assets/images/splash/app_logo.png',
                  width: 118,
                  height: 118,
                ),
                const SizedBox(height: 10),

                // App 名称
                Text(
                  l10n.splashAppName,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w500,
                    color: _theme.textPrimary,
                  ),
                ),

                const Spacer(flex: 5),

                // Slogan
                Padding(
                  padding: const EdgeInsets.only(bottom: 60),
                  child: Text(
                    l10n.splashSlogan,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      color: _theme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
