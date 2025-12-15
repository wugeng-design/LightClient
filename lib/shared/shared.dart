// 共享模块导出文件

// 领域枚举
export 'domain/enums/enums.dart';

// 领域实体
export 'domain/entities/user.dart';
export 'domain/entities/auth_result.dart';
export 'domain/entities/class_info.dart';
export 'domain/entities/class_members.dart';
export 'domain/entities/course.dart';
export 'domain/entities/chapter.dart';
export 'domain/entities/lesson.dart';
export 'domain/entities/attachment.dart';
export 'domain/entities/member_info.dart';

// 领域接口
export 'domain/repositories/class_repository.dart';
export 'domain/repositories/course_repository.dart';
export 'domain/repositories/lesson_repository.dart';

// 数据实现
export 'data/repositories/class_repository_impl.dart';
export 'data/repositories/course_repository_impl.dart';
export 'data/repositories/lesson_repository_impl.dart';

// 数据源
export 'data/datasources/class_remote_datasource.dart';
export 'data/datasources/course_remote_datasource.dart';
export 'data/datasources/lesson_remote_datasource.dart';

// 通用数据传输对象
export 'data/models/api_response.dart';

// 共享组件
export 'widgets/common/language_selector.dart';
export 'widgets/common/theme_toggle_button.dart';
export 'widgets/common/icons.dart';
export 'widgets/common/loading_widget.dart';
export 'widgets/common/avatar_widget.dart';
export 'widgets/common/safe_network_image.dart';

// 错误显示组件
export 'widgets/error_display_utils.dart';

// 调试工具
export 'widgets/debug/page_lifecycle_logger.dart';

// 基础设施Provider
export 'providers/shared_providers.dart';

// 工具类
export 'utils/role_utils.dart';
