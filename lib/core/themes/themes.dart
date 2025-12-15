// 主题系统统一导出
//
// 设计理念：
// - 只暴露外部需要的 API
// - 隐藏内部实现细节
// - 提供简洁的访问方式

// 主题访问API - 外部主要使用这个
export 'access/theme_access.dart';

// 主题扩展 - 组件需要作为参数类型
export 'core/theme_extension.dart';

// 主题数据 - app.dart 需要
export 'state/theme_provider.dart' show AppThemeData, themeModeProvider;

// 主题尺寸和字体
export 'dimensions.dart';
export 'typography.dart';
