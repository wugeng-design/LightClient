/// 文件图标工具类
///
/// 根据文件扩展名返回对应的图标类型
library;

/// 文件图标类型
enum FileIconType {
  pdf,
  word,
  excel,
  powerpoint,
  text,
  archive,
  code,
  generic,
}

/// 文件图标工具
class FileIconUtils {
  FileIconUtils._();

  /// 获取文件图标类型
  ///
  /// 根据文件扩展名返回图标类型
  static FileIconType getIconType(String fileName) {
    final extension = fileName.split('.').last.toLowerCase();

    switch (extension) {
      // 文档
      case 'pdf':
        return FileIconType.pdf;
      case 'doc':
      case 'docx':
        return FileIconType.word;
      case 'xls':
      case 'xlsx':
        return FileIconType.excel;
      case 'ppt':
      case 'pptx':
        return FileIconType.powerpoint;
      case 'txt':
      case 'md':
        return FileIconType.text;

      // 压缩包
      case 'zip':
      case 'rar':
      case '7z':
      case 'tar':
      case 'gz':
        return FileIconType.archive;

      // 代码
      case 'dart':
      case 'js':
      case 'ts':
      case 'py':
      case 'java':
      case 'swift':
      case 'kt':
        return FileIconType.code;

      default:
        return FileIconType.generic;
    }
  }
}
