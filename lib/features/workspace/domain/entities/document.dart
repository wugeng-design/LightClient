/// 资料文档实体
///
/// 对应 API: GET /api/v1/documents
class Document {
  const Document({
    required this.id,
    required this.name,
    required this.type,
    this.typeName,
    this.parentId,
    this.categoryId,
    this.category,
    this.description,
    this.sort,
    this.file,
    this.createdBy,
    this.createdAt,
    this.updatedAt,
  });

  final int id;
  final String name;

  /// 类型: 1=文件夹, 2=文件
  final int type;
  final String? typeName;
  final int? parentId;
  final int? categoryId;
  final DocumentCategory? category;
  final String? description;
  final int? sort;
  final FileInfo? file;
  final String? createdBy;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// 是否为文件夹
  bool get isFolder => type == 1;

  /// 是否为文件
  bool get isFile => type == 2;

  factory Document.fromJson(Map<String, dynamic> json) {
    return Document(
      id: json['id'] as int,
      name: json['name'] as String,
      type: json['type'] as int,
      typeName: json['typeName'] as String?,
      parentId: json['parentId'] as int?,
      categoryId: json['categoryId'] as int?,
      category: json['category'] != null
          ? DocumentCategory.fromJson(json['category'] as Map<String, dynamic>)
          : null,
      description: json['description'] as String?,
      sort: json['sort'] as int?,
      file: json['file'] != null
          ? FileInfo.fromJson(json['file'] as Map<String, dynamic>)
          : null,
      createdBy: json['createdBy']?.toString(),
      createdAt: _parseDateTime(json['createdAt']),
      updatedAt: _parseDateTime(json['updatedAt']),
    );
  }

  /// 解析日期时间，支持时间戳（秒/毫秒）和字符串格式
  static DateTime? _parseDateTime(dynamic value) {
    if (value == null) return null;
    if (value is int) {
      // 判断是秒还是毫秒时间戳
      if (value > 9999999999) {
        return DateTime.fromMillisecondsSinceEpoch(value);
      } else {
        return DateTime.fromMillisecondsSinceEpoch(value * 1000);
      }
    }
    if (value is String) {
      return DateTime.tryParse(value);
    }
    return null;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'type': type,
      'typeName': typeName,
      'parentId': parentId,
      'categoryId': categoryId,
      'category': category?.toJson(),
      'description': description,
      'sort': sort,
      'file': file?.toJson(),
      'createdBy': createdBy,
      'createdAt': createdAt?.toIso8601String(),
      'updatedAt': updatedAt?.toIso8601String(),
    };
  }
}

/// 文档分类实体
class DocumentCategory {
  const DocumentCategory({
    required this.id,
    required this.name,
  });

  final int id;
  final String name;

  factory DocumentCategory.fromJson(Map<String, dynamic> json) {
    return DocumentCategory(
      id: json['id'] as int,
      name: json['name'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
    };
  }
}

/// 文件信息实体
class FileInfo {
  const FileInfo({
    required this.id,
    required this.filename,
    required this.fullpath,
    this.size,
    this.md5,
  });

  final int id;
  final String filename;
  final String fullpath;
  final int? size;
  final String? md5;

  /// 获取格式化的文件大小
  String get formattedSize {
    if (size == null) return '';
    if (size! < 1024) return '$size B';
    if (size! < 1024 * 1024) return '${(size! / 1024).toStringAsFixed(1)} KB';
    if (size! < 1024 * 1024 * 1024) {
      return '${(size! / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(size! / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  factory FileInfo.fromJson(Map<String, dynamic> json) {
    return FileInfo(
      id: json['id'] as int,
      filename: json['filename'] as String,
      fullpath: json['fullpath'] as String,
      size: json['size'] as int?,
      md5: json['md5'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'filename': filename,
      'fullpath': fullpath,
      'size': size,
      'md5': md5,
    };
  }
}

/// 文档列表响应（带分页）
class DocumentListResponse {
  const DocumentListResponse({
    required this.items,
    required this.total,
    required this.page,
    required this.pageSize,
  });

  final List<Document> items;
  final int total;
  final int page;
  final int pageSize;

  /// 总页数
  int get totalPages => (total / pageSize).ceil();

  /// 是否有下一页
  bool get hasNextPage => page < totalPages;

  factory DocumentListResponse.fromJson(Map<String, dynamic> json) {
    return DocumentListResponse(
      items: (json['items'] as List<dynamic>)
          .map((e) => Document.fromJson(e as Map<String, dynamic>))
          .toList(),
      total: json['total'] as int,
      page: json['page'] as int,
      pageSize: json['pageSize'] as int,
    );
  }
}
