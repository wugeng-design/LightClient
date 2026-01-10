/// 媒体模块
///
/// 统一管理媒体处理、上传、适配器
///
/// 子模块:
/// - processing/ - 媒体文件处理（音频、视频、图片、EXIF）
/// - upload/ - 文件上传服务（分片、队列、重试）
/// - adapters/ - UseCase 层适配器
library;

export 'processing/processing.dart';
export 'upload/upload.dart';
export 'adapters/adapters.dart';
