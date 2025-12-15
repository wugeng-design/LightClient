import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/core.dart';

/// 语言选择器组件
class LanguageSelector extends ConsumerWidget {
  const LanguageSelector({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = AppTheme.of(ref);
    final currentLocale = ref.watch(localeProvider);
    final localeNotifier = ref.read(localeProvider.notifier);
    final supportedLocales = ref.watch(supportedLocalesProvider);
    final l10n = AppLocalizations.of(context);

    return PopupMenuButton<Locale>(
      icon: Icon(Icons.language, color: theme.textPrimary, size: 20),
      tooltip: l10n.languageSettings,
      onSelected: (Locale locale) {
        // 热切换语言
        localeNotifier.changeLocale(locale);
      },
      itemBuilder: (BuildContext context) => supportedLocales.map((locale) {
        final isSelected = currentLocale.languageCode == locale.languageCode;
        final flag = _getLanguageFlag(locale);
        final name = _getLanguageName(locale);

        return PopupMenuItem<Locale>(
          value: locale,
          child: Row(
            children: [
              Text(flag, style: TextStyle(fontSize: 16)),
              const SizedBox(width: 8),
              Text(
                name,
                style: TextStyle(
                  color: isSelected ? theme.primary : theme.textPrimary,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  /// 获取语言国旗
  String _getLanguageFlag(Locale locale) {
    switch (locale.languageCode) {
      case 'zh':
        return '🇨🇳';
      case 'en':
        return '🇺🇸';
      default:
        return '🌐';
    }
  }

  /// 获取语言名称
  String _getLanguageName(Locale locale) {
    switch (locale.languageCode) {
      case 'zh':
        return '中文';
      case 'en':
        return 'English';
      default:
        return locale.languageCode.toUpperCase();
    }
  }
}
