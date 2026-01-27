import 'package:flutter/material.dart';

/// 文件类型枚举
enum FileType {
  word,
  excel,
  ppt,
  pdf,
  text,
  video,
  audio,
  image,
  archive,
  folder,
  unknown,
}

/// 文件类型图标组件
///
/// 使用 PNG 图片渲染文件类型图标
/// 支持 Word、Excel、PPT、PDF、Text、Video、Audio、Image、Archive、Folder、Unknown 类型
class FileTypeIcon extends StatelessWidget {
  const FileTypeIcon({
    super.key,
    required this.type,
    this.size = 28,
  });

  /// 通过文件名自动识别类型
  factory FileTypeIcon.fromFileName(String fileName, {double size = 28}) {
    return FileTypeIcon(
      type: _getFileType(fileName),
      size: size,
    );
  }

  /// 文件类型
  final FileType type;

  /// 图标大小（默认 28）
  final double size;

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      _getAssetPath(type),
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }

  /// 根据文件名获取文件类型
  static FileType _getFileType(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();

    switch (extension) {
      case 'doc':
      case 'docx':
        return FileType.word;
      case 'xls':
      case 'xlsx':
        return FileType.excel;
      case 'ppt':
      case 'pptx':
        return FileType.ppt;
      case 'pdf':
        return FileType.pdf;
      case 'txt':
      case 'md':
      case 'rtf':
        return FileType.text;
      case 'mp4':
      case 'mov':
      case 'avi':
      case 'mkv':
      case 'wmv':
      case 'flv':
        return FileType.video;
      case 'jpg':
      case 'jpeg':
      case 'png':
      case 'gif':
      case 'bmp':
      case 'webp':
      case 'svg':
        return FileType.image;
      case 'mp3':
      case 'wav':
      case 'aac':
      case 'flac':
      case 'm4a':
      case 'ogg':
      case 'wma':
        return FileType.audio;
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
      case 'bz2':
        return FileType.archive;
      default:
        return FileType.unknown;
    }
  }

  /// 获取图标资源路径
  static String _getAssetPath(FileType type) {
    const basePath = 'assets/file_type_icons';
    switch (type) {
      case FileType.word:
        return '$basePath/ic_file_word.png';
      case FileType.excel:
        return '$basePath/ic_file_excel.png';
      case FileType.ppt:
        return '$basePath/ic_file_ppt.png';
      case FileType.pdf:
        return '$basePath/ic_file_pdf.png';
      case FileType.text:
        return '$basePath/ic_file_text.png';
      case FileType.video:
        return '$basePath/ic_file_video.png';
      case FileType.audio:
        return '$basePath/ic_file_audio.png';
      case FileType.image:
        return '$basePath/ic_file_image.png';
      case FileType.archive:
        return '$basePath/ic_archive_full.png';
      case FileType.folder:
        return '$basePath/ic_file_unknown.png'; // 文件夹使用 unknown 图标
      case FileType.unknown:
        return '$basePath/ic_file_unknown.png';
    }
  }
}
