import '../entities/document.dart';

/// 资料中心仓库接口
abstract class DocumentRepository {
  /// 获取文档列表
  ///
  /// [parentId] 父文件夹ID，不传则获取根目录
  /// [page] 页码，默认1
  /// [pageSize] 每页数量，默认20
  Future<DocumentListResponse> getDocuments({
    int? parentId,
    int page = 1,
    int pageSize = 20,
  });

  /// 获取文档详情
  Future<Document> getDocumentDetail(int id);

  /// 获取文档下载链接
  Future<String> getDownloadUrl(int id);

  /// 搜索文档
  ///
  /// [keyword] 搜索关键词
  /// [page] 页码，默认1
  /// [pageSize] 每页数量，默认20
  Future<DocumentListResponse> searchDocuments({
    required String keyword,
    int page = 1,
    int pageSize = 20,
  });
}
