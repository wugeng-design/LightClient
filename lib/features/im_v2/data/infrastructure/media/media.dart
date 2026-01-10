/// Media Processing - Barrel Export
///
/// 媒体处理模块的统一导出文件
///
/// 包含：
/// - 音频/视频/图片处理器
/// - EXIF 元数据提取
/// - Magic Bytes 文件类型检测
/// - 文件缓存服务
library;

// 处理器
export 'audio_processor.dart';
export 'video_processor.dart';
export 'image_processor.dart';

// 元数据
export 'exif_processor.dart';
export 'media_metadata.dart';

// 文件工具
export 'file_magic_bytes.dart';
export 'image_header_parser.dart';
export 'file_cache_service.dart';
