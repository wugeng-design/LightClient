import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:logger/logger.dart';

/// 业务类型枚举
enum UploadBizType {
  /// 作业
  homework(1),

  /// 反馈
  feedback(2);

  const UploadBizType(this.value);
  final int value;
}

/// 上传结果
class UploadResult {
  const UploadResult({
    required this.success,
    required this.url,
    required this.filename,
    this.error,
    this.fileSize,
    this.md5,
  });

  final bool success;
  final String url;
  final String filename;
  final String? error;
  final int? fileSize;
  final String? md5;

  /// 从新 API 响应格式解析
  /// API 响应格式: { code: 0, data: { filename, fullpath, md5, size } }
  factory UploadResult.fromApiResponse(Map<String, dynamic> json) {
    final code = json['code'] as int?;
    final isSuccess = code == 0;
    final data = json['data'] as Map<String, dynamic>?;

    if (isSuccess && data != null) {
      return UploadResult(
        success: true,
        url: data['fullpath'] as String? ?? '',
        filename: data['filename'] as String? ?? '',
        fileSize: data['size'] as int?,
        md5: data['md5'] as String?,
      );
    } else {
      return UploadResult(
        success: false,
        url: '',
        filename: '',
        error: json['msg'] as String? ?? '上传失败',
      );
    }
  }
}

/// 文件上传服务
///
/// 功能:
/// - 图片压缩和上传
/// - 附件上传
/// - 上传进度跟踪
/// - 文件大小验证
/// - 文件类型验证
class UploadService {
  UploadService({
    required Dio dio,
    required String baseUrl,
    bool allowSelfSignedCert = false,
  })  : _dio = dio,
        _baseUrl = baseUrl,
        _logger = Logger() {
    // 在非 Web 平台且允许自签名证书时，配置 Dio 跳过 SSL 验证
    if (!kIsWeb && allowSelfSignedCert) {
      (_dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () {
        final client = HttpClient();
        client.badCertificateCallback = (cert, host, port) => true;
        return client;
      };
    }
  }

  final Dio _dio;
  final String _baseUrl;
  final Logger _logger;

  // 文件大小限制 (bytes)
  static const int maxFileSize = 20 * 1024 * 1024; // 20MB 统一限制
  static const int maxImageSize = 20 * 1024 * 1024; // 20MB
  static const int maxVideoSize = 20 * 1024 * 1024; // 20MB
  static const int maxAudioSize = 20 * 1024 * 1024; // 20MB
  static const int maxDocumentSize = 20 * 1024 * 1024; // 20MB
  static const int maxArchiveSize = 20 * 1024 * 1024; // 20MB

  // 图片压缩阈值 (bytes)
  static const int imageCompressThreshold = 1 * 1024 * 1024; // 1MB

  /// 上传图片
  ///
  /// 用于反馈图片、作业中的图片上传
  /// API: POST /api/v1/files/upload-image
  Future<UploadResult> uploadImage(
    File imageFile, {
    UploadBizType? bizType,
    void Function(double progress)? onProgress,
  }) async {
    try {
      // 1. 验证文件大小
      final fileSize = await imageFile.length();
      if (fileSize > maxImageSize) {
        return UploadResult(
          success: false,
          url: '',
          filename: path.basename(imageFile.path),
          error: '图片大小不能超过 ${maxImageSize ~/ (1024 * 1024)} MB',
        );
      }

      // 2. 验证文件类型
      final ext = path.extension(imageFile.path).toLowerCase();
      if (!['.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'].contains(ext)) {
        return UploadResult(
          success: false,
          url: '',
          filename: path.basename(imageFile.path),
          error: '不支持的图片格式',
        );
      }

      // 3. 压缩图片(如果超过阈值)
      File fileToUpload = imageFile;
      if (fileSize > imageCompressThreshold) {
        _logger.d('图片大于 ${imageCompressThreshold ~/ (1024 * 1024)} MB, 开始压缩...');
        final compressedFile = await _compressImage(imageFile);
        if (compressedFile != null) {
          fileToUpload = compressedFile;
          final compressedSize = await compressedFile.length();
          _logger.d('压缩完成: ${fileSize ~/ 1024} KB -> ${compressedSize ~/ 1024} KB');
        }
      }

      // 4. 上传到服务器
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          fileToUpload.path,
          filename: path.basename(imageFile.path),
        ),
        if (bizType != null) 'bizType': bizType.value,
      });

      final uploadUrl = '$_baseUrl/api/v1/files/upload-image';
      _logger.i('🔗 上传地址: $uploadUrl');

      final response = await _dio.post(
        uploadUrl,
        data: formData,
        onSendProgress: (sent, total) {
          final progress = sent / total;
          _logger.d('上传进度: ${(progress * 100).toStringAsFixed(0)}%');
          onProgress?.call(progress);
        },
      );

      return UploadResult.fromApiResponse(response.data);
    } on DioException catch (e) {
      _logger.e('上传失败: ${e.message}');
      return UploadResult(
        success: false,
        url: '',
        filename: path.basename(imageFile.path),
        error: '上传失败: ${e.message}',
      );
    } catch (e) {
      _logger.e('上传异常: $e');
      return UploadResult(
        success: false,
        url: '',
        filename: path.basename(imageFile.path),
        error: '上传异常: ${e.toString()}',
      );
    }
  }

  /// 上传临时图片（兼容旧代码）
  @Deprecated('使用 uploadImage 代替')
  Future<UploadResult> uploadImageTemp(
    File imageFile, {
    void Function(double progress)? onProgress,
  }) async {
    return uploadImage(imageFile, onProgress: onProgress);
  }

  /// 上传日志文件
  ///
  /// 用于问题反馈场景的日志上传
  /// 通常是压缩包格式
  /// API: POST /api/v1/files/upload
  Future<UploadResult> uploadLog(
    File file, {
    void Function(double progress)? onProgress,
  }) async {
    return _uploadFile(
      file: file,
      endpoint: '/api/v1/files/upload',
      bizType: UploadBizType.feedback,
      onProgress: onProgress,
    );
  }

  /// 上传附件（通用）
  ///
  /// 用于作业、讨论等场景的文件上传
  /// 支持各种文件类型(文档、视频、音频、压缩包等)
  /// API: POST /api/v1/files/upload
  Future<UploadResult> uploadAttachment(
    File file, {
    UploadBizType? bizType,
    void Function(double progress)? onProgress,
  }) async {
    return _uploadFile(
      file: file,
      endpoint: '/api/v1/files/upload',
      bizType: bizType,
      onProgress: onProgress,
    );
  }

  /// 内部文件上传方法
  Future<UploadResult> _uploadFile({
    required File file,
    required String endpoint,
    UploadBizType? bizType,
    void Function(double progress)? onProgress,
  }) async {
    try {
      // 1. 验证文件大小
      final fileSize = await file.length();
      final ext = path.extension(file.path).toLowerCase();
      final maxSize = _getMaxSizeForFileType(ext);

      if (fileSize > maxSize) {
        return UploadResult(
          success: false,
          url: '',
          filename: path.basename(file.path),
          error: '文件大小不能超过 ${maxSize ~/ (1024 * 1024)} MB',
        );
      }

      // 2. 验证文件类型
      if (!_isValidFileType(ext)) {
        return UploadResult(
          success: false,
          url: '',
          filename: path.basename(file.path),
          error: '不支持的文件格式',
        );
      }

      // 3. 上传到服务器
      final formData = FormData.fromMap({
        'file': await MultipartFile.fromFile(
          file.path,
          filename: path.basename(file.path),
        ),
        if (bizType != null) 'bizType': bizType.value,
      });

      final response = await _dio.post(
        '$_baseUrl$endpoint',
        data: formData,
        onSendProgress: (sent, total) {
          final progress = sent / total;
          _logger.d('上传进度: ${(progress * 100).toStringAsFixed(0)}%');
          onProgress?.call(progress);
        },
      );

      _logger.i('📤 上传附件响应: ${response.data}');
      return UploadResult.fromApiResponse(response.data);
    } on DioException catch (e) {
      _logger.e('上传失败: ${e.message}');
      return UploadResult(
        success: false,
        url: '',
        filename: path.basename(file.path),
        error: '上传失败: ${e.message}',
      );
    } catch (e) {
      _logger.e('上传异常: $e');
      return UploadResult(
        success: false,
        url: '',
        filename: path.basename(file.path),
        error: '上传异常: ${e.toString()}',
      );
    }
  }

  /// 批量上传附件
  Future<List<UploadResult>> uploadAttachmentBatch(
    List<File> files, {
    void Function(int index, double progress)? onProgress,
  }) async {
    final results = <UploadResult>[];

    for (var i = 0; i < files.length; i++) {
      final result = await uploadAttachment(
        files[i],
        onProgress: (progress) {
          onProgress?.call(i, progress);
        },
      );
      results.add(result);
    }

    return results;
  }

  /// 压缩图片
  Future<File?> _compressImage(File imageFile) async {
    try {
      final dir = await getTemporaryDirectory();
      final targetPath = path.join(
        dir.path,
        '${DateTime.now().millisecondsSinceEpoch}_compressed${path.extension(imageFile.path)}',
      );

      final result = await FlutterImageCompress.compressAndGetFile(
        imageFile.path,
        targetPath,
        quality: 85,
        minWidth: 1920,
        minHeight: 1920,
      );

      return result != null ? File(result.path) : null;
    } catch (e) {
      _logger.e('图片压缩失败: $e');
      return null;
    }
  }

  /// 获取文件类型对应的最大大小限制
  int _getMaxSizeForFileType(String ext) {
    if (['.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'].contains(ext)) {
      return maxImageSize;
    }
    if (['.mp4', '.avi', '.mov', '.mkv', '.webm'].contains(ext)) {
      return maxVideoSize;
    }
    if (['.mp3', '.m4a', '.wav', '.aac', '.ogg'].contains(ext)) {
      return maxAudioSize;
    }
    if (['.zip', '.rar', '.7z'].contains(ext)) {
      return maxArchiveSize;
    }
    return maxDocumentSize; // 默认文档大小
  }

  /// 验证文件类型是否支持
  bool _isValidFileType(String ext) {
    const validExtensions = [
      // 图片
      '.jpg',
      '.jpeg',
      '.png',
      '.gif',
      '.webp',
      '.bmp',
      // 文档
      '.pdf',
      '.doc',
      '.docx',
      '.xls',
      '.xlsx',
      '.ppt',
      '.pptx',
      '.txt',
      // 视频
      '.mp4',
      '.avi',
      '.mov',
      '.mkv',
      '.webm',
      // 音频
      '.mp3',
      '.m4a',
      '.wav',
      '.aac',
      '.ogg',
      // 压缩包
      '.zip',
      '.rar',
      '.7z',
    ];

    return validExtensions.contains(ext);
  }

  /// 获取文件访问 URL
  ///
  /// 上传文件后，需要通过此接口获取可访问的 URL
  /// API: POST /api/v1/files/access-url
  ///
  /// [md5] 文件的 MD5 值（上传时返回）
  /// 返回可访问的 HTTP URL
  Future<String?> getAccessUrl(String md5) async {
    try {
      _logger.i('🔗 请求 access-url: md5=$md5');
      final response = await _dio.post<Map<String, dynamic>>(
        '$_baseUrl/api/v1/files/access-url',
        data: {'md5': md5},
      );

      _logger.i('🔗 access-url 响应: ${response.data}');

      if (response.data == null) {
        _logger.e('获取文件访问URL失败：服务器无响应');
        return null;
      }

      final code = response.data!['code'] as int?;
      if (code != 0) {
        final msg = response.data!['msg'] as String? ?? '获取失败';
        _logger.e('获取文件访问URL失败: $msg');
        return null;
      }

      final data = response.data!['data'] as Map<String, dynamic>?;
      final url = data?['url'] as String?;

      if (url == null || url.isEmpty) {
        _logger.e('获取文件访问URL失败：URL为空');
        return null;
      }

      _logger.i('🔗 获取到 accessUrl: ${url.substring(0, url.length > 80 ? 80 : url.length)}...');
      return url;
    } on DioException catch (e) {
      _logger.e('获取文件访问URL失败: ${e.message}');
      return null;
    } catch (e) {
      _logger.e('获取文件访问URL异常: $e');
      return null;
    }
  }

}
