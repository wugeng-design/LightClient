part of 'im_event.dart';

// =============================================================================
// 媒体文件事件
// =============================================================================
//
// 使用场景:
// - FileUploadProgress: 文件上传进度条、上传完成后发送URL
// - BitsOfBinaryReceived: 小型内联数据（如表情包、小图标）
//
// 文件传输方式:
// - HTTP Upload (XEP-0363): 大文件，先上传到服务器，再发送URL
// - Bits of Binary (XEP-0231): 小数据，直接内嵌在消息中
//
// 典型流程:
// 1. 选择文件 → FileUploadProgress(0, totalBytes)
// 2. 上传中 → FileUploadProgress(bytesSent, totalBytes)
// 3. 上传完成 → FileUploadProgress(total, total, downloadUrl)
// 4. 发送消息包含downloadUrl
// =============================================================================

/// File upload progress/completion (XEP-0363)
class FileUploadProgress extends IMEvent {
  final String messageId;
  final int bytesSent;
  final int totalBytes;
  final String? downloadUrl; // Set when upload completes
  final DateTime _timestamp;

  FileUploadProgress(
    this.messageId,
    this.bytesSent,
    this.totalBytes, {
    this.downloadUrl,
  }) : _timestamp = DateTime.now();

  bool get isCompleted => downloadUrl != null;
  double get progress => totalBytes > 0 ? bytesSent / totalBytes : 0;

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'FileUploadProgress(id: $messageId, progress: ${(progress * 100).toStringAsFixed(1)}%)';
}

/// Bits of Binary received (XEP-0231)
class BitsOfBinaryReceived extends IMEvent {
  final String cid; // Content-ID (hash)
  final String mimeType;
  final int maxAge; // Cache duration in seconds
  final List<int> data;
  final DateTime _timestamp;

  BitsOfBinaryReceived(this.cid, this.mimeType, this.maxAge, this.data)
      : _timestamp = DateTime.now();

  @override
  DateTime get timestamp => _timestamp;

  @override
  String toString() =>
      'BitsOfBinaryReceived(cid: $cid, type: $mimeType, size: ${data.length})';
}
