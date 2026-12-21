class GoHomePickupSetting {
  final String used; // 'Y' = 開放, 'N' = 不開放
  final String startTime; // 例: '16:00'
  final String endTime; // 例: '20:00'

  const GoHomePickupSetting({
    required this.used,
    required this.startTime,
    required this.endTime,
  });

  bool get isUsed => used.toUpperCase() == 'Y';

  String get statusText =>
      isUsed ? '接送通知開放時間為 $startTime～$endTime' : '本校目前未開放 GoHome 接送通知';

  factory GoHomePickupSetting.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const GoHomePickupSetting(
        used: 'N',
        startTime: '',
        endTime: '',
      );
    }
    return GoHomePickupSetting(
      used: (json['used'] ?? 'N').toString().trim().toUpperCase(),
      startTime: (json['startTime'] ?? '').toString().trim(),
      endTime: (json['endTime'] ?? '').toString().trim(),
    );
  }
}

class GoHomeStudentItem {
  final String csNo;
  final String csNm;
  final GoHomePickupSetting pickupSetting;

  const GoHomeStudentItem({
    required this.csNo,
    required this.csNm,
    required this.pickupSetting,
  });

  factory GoHomeStudentItem.fromJson(Map<String, dynamic> json) {
    final rawSetting = json['pickupSetting'];
    return GoHomeStudentItem(
      csNo: (json['csNo'] ?? '').toString().trim(),
      csNm: (json['csNm'] ?? '').toString().trim(),
      pickupSetting: GoHomePickupSetting.fromJson(
        rawSetting is Map ? Map<String, dynamic>.from(rawSetting) : null,
      ),
    );
  }
}

class GoHomeInitResponse {
  final bool success;
  final String message;
  final List<GoHomeStudentItem> students;
  final List<int> pickupMin;

  const GoHomeInitResponse({
    required this.success,
    this.message = '',
    this.students = const [],
    this.pickupMin = const [0, 5],
  });

  factory GoHomeInitResponse.fromJson(Map<String, dynamic> json) {
    // 兼容資料直接放在根層或包在 data 內
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;

    final rawStudents = payload['students'];
    final List<GoHomeStudentItem> students = rawStudents is List
        ? rawStudents
        .whereType()
        .map((e) => GoHomeStudentItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <GoHomeStudentItem>[];

    final rawPickupMin = payload['pickupMin'];
    final List<int> pickupMin = rawPickupMin is List
        ? rawPickupMin
        .map((e) => int.tryParse(e.toString()))
        .whereType<int>()
        .toList()
        : <int>[0, 5];

    return GoHomeInitResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      students: students,
      pickupMin: pickupMin.isNotEmpty ? pickupMin : const [0, 5],
    );
  }
}

class GoHomeSendResponse {
  final bool success;
  final String message;
  final String? callNo;
  final String? sentDt;
  final int? pickupMin;

  const GoHomeSendResponse({
    required this.success,
    this.message = '',
    this.callNo,
    this.sentDt,
    this.pickupMin,
  });

  factory GoHomeSendResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;

    return GoHomeSendResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      callNo: payload['callNo']?.toString(),
      sentDt: payload['sentDt']?.toString(),
      pickupMin: payload['pickupMin'] != null
          ? int.tryParse(payload['pickupMin'].toString())
          : null,
    );
  }
}
