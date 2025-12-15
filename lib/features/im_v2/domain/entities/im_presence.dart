/// IM在线状态实体

class ImPresence {
  final String from;
  final String? show; // 'available', 'away', 'dnd', 'xa', null(offline)
  final String? status; // 自定义状态文本
  final int? priority;
  final String? type; // 'subscribe', 'subscribed', 'unsubscribe', 'unsubscribed', null(正常状态)

  const ImPresence({
    required this.from,
    this.show,
    this.status,
    this.priority,
    this.type,
  });

  /// 是否在线
  ///
  /// XMPP 规范：
  /// - type=null (或缺省) → 在线 (available)
  /// - type='unavailable' → 离线
  /// - show 字段只是详细状态（away/dnd/xa），不影响在线判断
  bool get isOnline => type == null || type != 'unavailable';

  /// 是否是好友请求（subscribe）
  bool get isSubscriptionRequest => type == 'subscribe';

  /// 是否是订阅确认（subscribed）
  bool get isSubscriptionAccepted => type == 'subscribed';

  ImPresence copyWith({
    String? from,
    String? show,
    String? status,
    int? priority,
    String? type,
  }) {
    return ImPresence(
      from: from ?? this.from,
      show: show ?? this.show,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      type: type ?? this.type,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'from': from,
      if (show != null) 'show': show,
      if (status != null) 'status': status,
      if (priority != null) 'priority': priority,
      if (type != null) 'type': type,
    };
  }

  factory ImPresence.fromJson(Map<String, dynamic> json) {
    return ImPresence(
      from: json['from'] as String,
      show: json['show'] as String?,
      status: json['status'] as String?,
      priority: json['priority'] as int?,
      type: json['type'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ImPresence && other.from == from;
  }

  @override
  int get hashCode => from.hashCode;

  @override
  String toString() {
    return 'ImPresence(from: $from, show: $show, status: $status, type: $type)';
  }
}
