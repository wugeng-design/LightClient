/// JID (Jabber ID) 工具函数
///
/// 提供 XMPP JID 的解析和操作功能。
/// JID 格式: [jidLocalpart@]jidDomain[/jidResource]
///
/// ## ⚠️ 重要：使用规范
///
/// ### 1. Domain 获取规范
///
/// **业务层代码请使用 `ImSession` 获取 domain，不要直接调用 `JidHelper` 的 domain 方法！**
///
/// ```dart
/// // ✅ 正确：从 ImSession 获取
/// final session = ref.watch(imSessionProvider);
/// final xmppDomain = session?.xmppDomain;
/// final mucDomain = session?.mucDomain;
/// final httpUploadDomain = session?.httpUploadDomain;
///
/// // ❌ 错误：直接调用 JidHelper
/// final domain = JidHelper.getJidDomain(bareJid);  // 不要这样做
/// ```
///
/// `JidHelper` 的 domain 方法仅供以下场景使用：
/// - `ImSession` 内部实现
/// - XMPP 连接层（`XmppConnection`、`ConnectionRepository`）
///
/// ### 2. 用户显示名规范
///
/// **UI 显示场景不能使用 JID localpart，应匹配业务系统的用户名！**
///
/// ```dart
/// // ❌ 错误：用 JID localpart 作为显示名
/// final displayName = JidHelper.getJidLocalpart(bareJid);
///
/// // ✅ 正确：从业务系统获取用户名（通过用户缓存或 API）
/// final userCache = ref.watch(cachedUserCacheProvider(bareJid));
/// final displayName = userCache?.nickname ?? '未知用户';
/// ```
///
/// **getJidLocalpart 仅适用于：**
/// - MUC 群聊加入时的 nickname（用于身份识别，localpart 固定不变）
/// - XMPP 协议层的 JID 解析和比较
/// - 技术标识符提取（非显示用途）
///
/// **原因：** 业务系统中的用户名/群名可能会变化，但 JID 是固定标识符。
/// 显示时需要实时匹配业务系统的最新名称。
///
/// ### 3. 群名/会话名规范
///
/// **群名和会话名也遵循同样规则：JID 只作为标识，显示名称应从业务 API 获取！**
///
/// ```dart
/// // ❌ 错误：用 JID localpart 作为群名/会话名
/// final groupName = JidHelper.getJidLocalpart(roomBareJid);
///
/// // ✅ 正确：从业务 API 或数据库获取
/// final group = await groupsDao.getGroup(roomBareJid);
/// final groupName = group?.name ?? '';
/// ```
///
/// ## 命名规范（RFC 6122）
///
/// - fullJid: 完整 JID，含 resource，如 user@server/mobile
/// - bareJid: 裸 JID，不含 resource，如 user@server
/// - jidLocalpart: @ 前面的部分，如 user
/// - jidDomain: 域名部分，如 server.com
/// - jidResource: / 后面的部分，如 mobile
///
/// ## 群聊特殊命名（XEP-0045 MUC）
///
/// - roomBareJid: 群聊裸 JID，如 room@conference.server
/// - occupantFullJid: 群成员完整 JID，如 room@conference.server/nickname
/// - nickname: 群成员昵称（技术上是 jidResource）
///
/// ## 示例
///
/// - user@example.com (bareJid)
/// - user@example.com/mobile (fullJid)
/// - conference.example.com (jidDomain only)
/// - room@conference.example.com/nickname (occupantFullJid)
class JidHelper {
  // Private constructor - all methods are static
  JidHelper._();

  /// Parse a JID string into its components
  ///
  /// Returns a record with (jidLocalpart, jidDomain, jidResource)
  /// Any component may be null if not present
  static ({String? jidLocalpart, String jidDomain, String? jidResource}) parseJid(
    String fullOrBareJid,
  ) {
    if (fullOrBareJid.isEmpty) {
      throw ArgumentError.value(fullOrBareJid, 'fullOrBareJid', 'JID cannot be empty');
    }

    String? jidLocalpart;
    String jidDomain;
    String? jidResource;

    // Extract jidResource (after /)
    final resourceIndex = fullOrBareJid.indexOf('/');
    String jidWithoutResource;

    if (resourceIndex != -1) {
      jidWithoutResource = fullOrBareJid.substring(0, resourceIndex);
      jidResource = fullOrBareJid.substring(resourceIndex + 1);
      if (jidResource.isEmpty) {
        throw ArgumentError.value(
          fullOrBareJid,
          'fullOrBareJid',
          'jidResource cannot be empty if / is present',
        );
      }
    } else {
      jidWithoutResource = fullOrBareJid;
    }

    // Extract jidLocalpart and jidDomain
    final atIndex = jidWithoutResource.indexOf('@');
    if (atIndex != -1) {
      jidLocalpart = jidWithoutResource.substring(0, atIndex);
      jidDomain = jidWithoutResource.substring(atIndex + 1);

      if (jidLocalpart.isEmpty) {
        throw ArgumentError.value(
          fullOrBareJid,
          'fullOrBareJid',
          'jidLocalpart cannot be empty if @ is present',
        );
      }
      if (jidDomain.isEmpty) {
        throw ArgumentError.value(fullOrBareJid, 'fullOrBareJid', 'jidDomain cannot be empty');
      }
    } else {
      jidDomain = jidWithoutResource;
      if (jidDomain.isEmpty) {
        throw ArgumentError.value(fullOrBareJid, 'fullOrBareJid', 'jidDomain cannot be empty');
      }
    }

    return (jidLocalpart: jidLocalpart, jidDomain: jidDomain, jidResource: jidResource);
  }

  /// Extract bareJid (jidLocalpart@jidDomain) from any JID
  ///
  /// Examples:
  /// - user@example.com/mobile → user@example.com
  /// - user@example.com → user@example.com
  /// - conference.example.com → conference.example.com
  static String toBareJid(String fullOrBareJid) {
    final parsed = parseJid(fullOrBareJid);
    if (parsed.jidLocalpart != null) {
      return '${parsed.jidLocalpart}@${parsed.jidDomain}';
    }
    return parsed.jidDomain;
  }

  /// Normalize a JID to lowercase for storage
  ///
  /// XMPP JIDs are case-insensitive for localpart and domain,
  /// so we normalize to lowercase for consistent storage and lookup.
  ///
  /// Examples:
  /// - Room@Conference.Server/Nick → room@conference.server/Nick
  /// - USER@Example.COM → user@example.com
  ///
  /// Note: resource part is NOT lowercased as it's case-sensitive
  static String normalizeJid(String fullOrBareJid) {
    final parsed = parseJid(fullOrBareJid);
    final localpart = parsed.jidLocalpart?.toLowerCase();
    final domain = parsed.jidDomain.toLowerCase();
    final resource = parsed.jidResource; // Keep original case

    return buildFullJid(
      jidLocalpart: localpart,
      jidDomain: domain,
      jidResource: resource,
    );
  }

  /// Normalize a bare JID to lowercase for storage
  ///
  /// Same as normalizeJid but also strips the resource part
  static String normalizeBareJid(String fullOrBareJid) {
    final parsed = parseJid(fullOrBareJid);
    final localpart = parsed.jidLocalpart?.toLowerCase();
    final domain = parsed.jidDomain.toLowerCase();

    if (localpart != null) {
      return '$localpart@$domain';
    }
    return domain;
  }

  /// Get the jidDomain part of a JID
  static String getJidDomain(String fullOrBareJid) {
    return parseJid(fullOrBareJid).jidDomain;
  }

  /// Get the jidLocalpart of a JID (null if not present)
  static String? getJidLocalpart(String fullOrBareJid) {
    return parseJid(fullOrBareJid).jidLocalpart;
  }

  /// Get the jidResource part of a JID (null if not present)
  static String? getJidResource(String fullJid) {
    return parseJid(fullJid).jidResource;
  }

  /// Check if JID has a jidResource part (i.e., is a fullJid)
  static bool hasJidResource(String fullOrBareJid) {
    return fullOrBareJid.contains('/');
  }

  /// Check if JID is a fullJid (has jidResource)
  static bool isFullJid(String jid) {
    return hasJidResource(jid);
  }

  /// Check if JID is a bareJid (no jidResource)
  static bool isBareJid(String jid) {
    return !hasJidResource(jid);
  }

  /// Check if two JIDs are equal (case-insensitive for jidLocalpart and jidDomain)
  ///
  /// Note: jidResource comparison is case-sensitive
  static bool equalsFullJid(String fullJid1, String fullJid2) {
    final p1 = parseJid(fullJid1);
    final p2 = parseJid(fullJid2);

    final localEqual = p1.jidLocalpart?.toLowerCase() == p2.jidLocalpart?.toLowerCase();
    final domainEqual = p1.jidDomain.toLowerCase() == p2.jidDomain.toLowerCase();
    final resourceEqual = p1.jidResource == p2.jidResource;

    return localEqual && domainEqual && resourceEqual;
  }

  /// Check if two JIDs have the same bareJid
  static bool equalsBareJid(String jid1, String jid2) {
    return toBareJid(jid1).toLowerCase() == toBareJid(jid2).toLowerCase();
  }

  /// Check if JID is likely a group/MUC JID (roomBareJid or occupantFullJid)
  ///
  /// Heuristic: jidDomain contains 'conference', 'muc', or 'room'
  static bool isGroupJid(String fullOrBareJid) {
    final jidDomain = getJidDomain(fullOrBareJid).toLowerCase();
    return jidDomain.contains('conference') ||
        jidDomain.contains('muc') ||
        jidDomain.contains('room');
  }

  /// Validate JID format
  ///
  /// Basic validation, not RFC 6122 compliant
  static bool isValidJid(String fullOrBareJid) {
    if (fullOrBareJid.isEmpty) return false;

    // Check for multiple @ or / in wrong places
    final atCount = '@'.allMatches(fullOrBareJid).length;
    final slashCount = '/'.allMatches(fullOrBareJid).length;

    if (atCount > 1 || slashCount > 1) return false;

    // / should come after @
    if (atCount == 1 && slashCount == 1) {
      final atIndex = fullOrBareJid.indexOf('@');
      final slashIndex = fullOrBareJid.indexOf('/');
      if (slashIndex < atIndex) return false;
    }

    try {
      parseJid(fullOrBareJid);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Create a fullJid from components
  static String buildFullJid({
    String? jidLocalpart,
    required String jidDomain,
    String? jidResource,
  }) {
    if (jidDomain.isEmpty) {
      throw ArgumentError.value(jidDomain, 'jidDomain', 'jidDomain cannot be empty');
    }

    final buffer = StringBuffer();

    if (jidLocalpart != null && jidLocalpart.isNotEmpty) {
      buffer.write(jidLocalpart);
      buffer.write('@');
    }

    buffer.write(jidDomain);

    if (jidResource != null && jidResource.isNotEmpty) {
      buffer.write('/');
      buffer.write(jidResource);
    }

    return buffer.toString();
  }

  /// Add or replace jidResource in a JID, returning a fullJid
  static String withJidResource(String bareJid, String jidResource) {
    final parsed = parseJid(bareJid);
    return buildFullJid(
      jidLocalpart: parsed.jidLocalpart,
      jidDomain: parsed.jidDomain,
      jidResource: jidResource,
    );
  }

  /// Remove jidResource from a JID (equivalent to toBareJid)
  static String withoutJidResource(String fullJid) => toBareJid(fullJid);

  /// Extract nickname from MUC occupantFullJid
  ///
  /// Example: room@conference.example.com/nickname → nickname
  static String? getNickname(String occupantFullJid) {
    return getJidResource(occupantFullJid);
  }

  /// Check if JID is an occupantFullJid (group JID with jidResource)
  static bool isOccupantFullJid(String jid) {
    return isGroupJid(jid) && hasJidResource(jid);
  }

  // ===========================================================================
  // Debug 校验方法（仅在 debug 模式下生效）
  // ===========================================================================

  /// 校验参数确实是 bareJid（不含 resource）
  ///
  /// 在 debug 模式下，如果传入 fullJid 会抛出 AssertionError。
  /// 在 release 模式下不执行任何操作。
  ///
  /// 用法：
  /// ```dart
  /// void doSomething(String userBareJid) {
  ///   JidHelper.assertBareJid(userBareJid, 'userBareJid');
  ///   // ...
  /// }
  /// ```
  static void assertBareJid(String jid, [String? paramName]) {
    assert(() {
      if (hasJidResource(jid)) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 格式错误: 参数 "$name" 应该是 bareJid（不含 resource），'
          '但收到了 fullJid: "$jid"。'
          '\n期望格式: user@domain'
          '\n实际格式: user@domain/resource',
        );
      }
      return true;
    }());
  }

  /// 校验参数确实是 fullJid（含 resource）
  ///
  /// 在 debug 模式下，如果传入 bareJid 会抛出 AssertionError。
  /// 在 release 模式下不执行任何操作。
  static void assertFullJid(String jid, [String? paramName]) {
    assert(() {
      if (!hasJidResource(jid)) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 格式错误: 参数 "$name" 应该是 fullJid（含 resource），'
          '但收到了 bareJid: "$jid"。'
          '\n期望格式: user@domain/resource'
          '\n实际格式: user@domain',
        );
      }
      return true;
    }());
  }

  /// 校验参数是有效的 JID 格式
  ///
  /// 在 debug 模式下，如果格式无效会抛出 AssertionError。
  static void assertValidJid(String jid, [String? paramName]) {
    assert(() {
      if (!isValidJid(jid)) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 格式错误: 参数 "$name" 不是有效的 JID: "$jid"',
        );
      }
      return true;
    }());
  }

  /// 校验参数是群聊 JID（roomBareJid 或 occupantFullJid）
  static void assertGroupJid(String jid, [String? paramName]) {
    assert(() {
      if (!isGroupJid(jid)) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 格式错误: 参数 "$name" 应该是群聊 JID（domain 含 conference/muc/room），'
          '但收到: "$jid"',
        );
      }
      return true;
    }());
  }

  /// 校验参数已规范化（小写）
  ///
  /// 在 debug 模式下，如果 localpart 或 domain 含大写字母会抛出 AssertionError。
  static void assertNormalized(String jid, [String? paramName]) {
    assert(() {
      final normalized = normalizeBareJid(jid);
      final bare = toBareJid(jid);
      if (bare != normalized) {
        final name = paramName ?? 'jid';
        throw AssertionError(
          'JID 未规范化: 参数 "$name" 应该已小写化，'
          '\n收到: "$jid"'
          '\n期望: "$normalized"',
        );
      }
      return true;
    }());
  }

  // ===========================================================================
  // XMPP 服务域名动态构建（从用户 JID domain 派生）
  // ===========================================================================
  //
  // 设计决策：
  // 这些域名不再写死在配置中，而是从用户登录后的 JID domain 动态构建。
  // 这样可以正确处理：
  // 1. 不同环境使用不同 XMPP 域名
  // 2. 服务器返回的 JID 可能与配置的域名不同（如负载均衡场景）
  // ===========================================================================

  /// 从用户 JID 获取 MUC (群聊) 服务域名
  ///
  /// 格式: conference.{jidDomain}
  ///
  /// 用途: 构建群聊房间 JID: {roomId}@{mucDomain}
  ///
  /// [userBareJid] 用户的 bareJid，如 user@example.com
  /// 返回: conference.example.com
  static String getMucDomain(String userBareJid) {
    final jidDomain = getJidDomain(userBareJid);
    return 'conference.$jidDomain';
  }

  /// 从用户 JID 获取 HTTP 上传服务域名 (XEP-0363)
  ///
  /// 格式: upload.{jidDomain}
  ///
  /// 用途: HTTP 上传服务的 JID: upload.example.com
  ///
  /// [userBareJid] 用户的 bareJid，如 user@example.com
  /// 返回: upload.example.com
  static String getHttpUploadDomain(String userBareJid) {
    final jidDomain = getJidDomain(userBareJid);
    return 'upload.$jidDomain';
  }

  /// 从用户 JID 构建群聊房间 JID
  ///
  /// [roomId] 房间 ID（localpart）
  /// [userBareJid] 用户的 bareJid，用于获取 MUC 域名
  ///
  /// 返回: {roomId}@conference.{jidDomain}
  static String buildRoomJid(String roomId, String userBareJid) {
    final mucDomain = getMucDomain(userBareJid);
    return '$roomId@$mucDomain';
  }

  /// 从用户 JID 获取推送服务 JID (XEP-0357 Push)
  ///
  /// 格式: push.{jidDomain}
  ///
  /// 用途: XMPP 推送注册时的服务 JID
  /// ejabberd 的 mod_push 模块会监听发送到此 JID 的 enable/disable 请求
  ///
  /// 各环境示例:
  /// - dev/staging: push.114.55.60.47
  /// - prod: push.lightim.walkinlight.ai
  ///
  /// [userBareJid] 用户的 bareJid，如 user@example.com
  /// 返回: push.example.com
  static String getPushServiceJid(String userBareJid) {
    final jidDomain = getJidDomain(userBareJid);
    return 'push.$jidDomain';
  }

}
