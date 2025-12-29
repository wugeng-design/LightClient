/// Data 层适配器
///
/// 将 Data 层实现适配为 Domain 层接口，遵循 Clean Architecture 的依赖规则：
/// - Domain 层定义接口（无外部依赖）
/// - Data 层提供具体实现
/// - 适配器桥接两者，避免直接修改现有代码
///
/// **适配器列表**:
/// - [MediaValidatorAdapter] - 媒体校验服务
/// - [ImageProcessorAdapter] - 图片处理服务
/// - [MediaUploadQueueAdapter] - 媒体上传服务
library;

export 'media_validator_adapter.dart';
export 'image_processor_adapter.dart';
export 'media_upload_queue_adapter.dart';
