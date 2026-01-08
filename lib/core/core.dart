// 核心模块统一导出
//
// 设计理念：
// - 提供统一的入口点访问所有核心功能
// - 简化导入语句，避免深层路径
// - 保持模块化结构，便于维护

// 配置模块
export 'config/app_constants.dart'; // 品牌 + 业务限制
export 'config/app_settings.dart';  // 运行时设置（服务器、XMPP传输）
export 'config/dist_config.dart';   // 分发配置（编译时常量）

// 常量模块
export 'constants/app_assets.dart';

// 错误处理模块
export 'error/app_error.dart';

// HTTP模块
export 'http/http.dart';

// 配置存储模块
export 'storage/app_config_storage.dart';

// 存储服务模块
export 'storage/secure_storage_service.dart';
export 'storage/storage_manager.dart';

// 主题系统
export 'themes/themes.dart';

// 国际化模块
export 'i18n/app_localizations.dart';
export 'i18n/locale_provider.dart';

// UI组件模块 (已移动到shared/widgets)
// export 'ui/error_display_utils.dart';
// export 'ui/error_display_widget.dart';
// export 'ui/session_expired_banner.dart';

// 日志系统模块
export 'logging/logger.dart';

// 工具模块
export 'utils/safe_json_parser.dart';
export 'utils/safe_value.dart';
export 'utils/url_validator.dart';

// 共享模块（包含通用DTO）
export '../shared/shared.dart';
