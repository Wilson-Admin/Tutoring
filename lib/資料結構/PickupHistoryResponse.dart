class PickupHistoryItem {
  final String pickupNo;
  final String csNo;
  final String csNm;
  final String message;
  final String status; // 'S' = 已通知(未讀), 'R' = 已讀
  final String sentDt;
  final String? readAt;

  const PickupHistoryItem({
    required this.pickupNo,
    required this.csNo,
    required this.csNm,
    required this.message,
    required this.status,
    required this.sentDt,
    this.readAt,
  });

  bool get isRead => status.toUpperCase() == 'R';

  factory PickupHistoryItem.fromJson(Map<String, dynamic> json) {
    final rawReadAt = json['readAt']?.toString().trim();
    return PickupHistoryItem(
      pickupNo: (json['pickupNo'] ?? '').toString().trim(),
      csNo: (json['csNo'] ?? '').toString().trim(),
      csNm: (json['csNm'] ?? '').toString().trim(),
      message: (json['message'] ?? '').toString().trim(),
      status: (json['status'] ?? '').toString().trim().toUpperCase(),
      sentDt: (json['sentDt'] ?? '').toString().trim(),
      readAt: (rawReadAt != null && rawReadAt.isNotEmpty) ? rawReadAt : null,
    );
  }
}

class PickupHistoryData {
  final List<PickupHistoryItem> items;
  final int total;

  const PickupHistoryData({
    this.items = const [],
    this.total = 0,
  });

  factory PickupHistoryData.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final List<PickupHistoryItem> items = rawItems is List
        ? rawItems
        .whereType()
        .map(
          (e) => PickupHistoryItem.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <PickupHistoryItem>[];

    final rawTotal = json['total'];
    final int total = rawTotal is int
        ? rawTotal
        : (int.tryParse(rawTotal?.toString() ?? '') ?? items.length);

    return PickupHistoryData(
      items: items,
      total: total,
    );
  }
}

class PickupHistoryResponse {
  final bool success;
  final String msg;
  final PickupHistoryData? data;

  const PickupHistoryResponse({
    required this.success,
    this.msg = '',
    this.data,
  });

  factory PickupHistoryResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    PickupHistoryData? parsedData;
    if (rawData is Map) {
      parsedData = PickupHistoryData.fromJson(Map<String, dynamic>.from(rawData));
    } else if (json['items'] is List) {
      parsedData = PickupHistoryData.fromJson(json);
    }

    return PickupHistoryResponse(
      success: json['success'] == true,
      msg: (json['msg'] ?? json['message'] ?? '').toString(),
      data: parsedData,
    );
  }
}
