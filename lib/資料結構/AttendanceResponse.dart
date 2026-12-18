/// 本人歷史出勤查詢回應模型 (GET /api/tutoring/attendance)
class AttendanceResponse {
  final bool success;
  final String message;
  final List<AttendanceDayItem> items;

  AttendanceResponse({
    required this.success,
    this.message = '',
    this.items = const [],
  });

  factory AttendanceResponse.fromJson(Map<String, dynamic> json) {
    final dynamic rawItems = json['items'] ??
        (json['data'] is Map ? (json['data'] as Map)['items'] : null);

    final parsedItems = rawItems is List
        ? rawItems
        .whereType()
        .map((e) => AttendanceDayItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <AttendanceDayItem>[];

    return AttendanceResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString().trim(),
      items: parsedItems,
    );
  }
}

/// 單日出勤資料
class AttendanceDayItem {
  final String depmNo;
  final String date;
  final String? status;
  final String statusNm;
  final List<AttendanceRecordItem> records;

  const AttendanceDayItem({
    required this.depmNo,
    required this.date,
    required this.status,
    required this.statusNm,
    required this.records,
  });

  factory AttendanceDayItem.fromJson(Map<String, dynamic> json) {
    final rawRecords = json['records'];
    final records = rawRecords is List
        ? rawRecords
        .whereType()
        .map(
          (e) => AttendanceRecordItem.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <AttendanceRecordItem>[];

    final rawStatus = json['status']?.toString().trim();
    return AttendanceDayItem(
      depmNo: (json['depmNo'] ?? '').toString().trim(),
      date: (json['date'] ?? '').toString().trim(),
      status: (rawStatus != null && rawStatus.isNotEmpty) ? rawStatus : null,
      statusNm: (json['statusNm'] ?? '').toString().trim(),
      records: records,
    );
  }

  /// 狀態中文名稱（若後端未填則依 status 代碼補上）
  String get displayStatusNm {
    if (statusNm.isNotEmpty) return statusNm;
    switch (status?.toUpperCase()) {
      case 'I':
        return '上班中';
      case 'W':
        return '外出中';
      case 'B':
        return '已返回';
      case 'O':
        return '已下班';
      default:
        return '尚未打卡';
    }
  }

  /// 第一筆上班 (I) 打卡時間
  String? get clockInTime {
    for (final rec in records) {
      if (rec.type.toUpperCase() == 'I' && rec.time.isNotEmpty) {
        return rec.time;
      }
    }
    return null;
  }

  /// 最後一筆下班 (O) 打卡時間
  String? get clockOutTime {
    for (int i = records.length - 1; i >= 0; i--) {
      final rec = records[i];
      if (rec.type.toUpperCase() == 'O' && rec.time.isNotEmpty) {
        return rec.time;
      }
    }
    return null;
  }

  /// 當日外出/返回摘要文字（無紀錄時回傳 null）
  String? get outingSummaryText {
    final outingRecords = records
        .where(
          (r) => r.type.toUpperCase() == 'W' || r.type.toUpperCase() == 'B',
    )
        .toList();
    if (outingRecords.isEmpty) return null;

    return outingRecords
        .map((r) => '${r.displayTypeNm} ${_shortTime(r.time)}')
        .join(' · ');
  }

  /// 當日工時（單位：小時），需同時具備上班(I)與下班(O)，並扣除成對外出(W→B)
  double? get workHours {
    final startSec = _parseSeconds(clockInTime);
    final endSec = _parseSeconds(clockOutTime);
    if (startSec == null || endSec == null || endSec <= startSec) return null;

    int totalSec = endSec - startSec;
    int? currentOutSec;
    for (final rec in records) {
      final t = rec.type.toUpperCase();
      final sec = _parseSeconds(rec.time);
      if (sec == null) continue;
      if (t == 'W') {
        currentOutSec = sec;
      } else if (t == 'B' && currentOutSec != null) {
        if (sec > currentOutSec) {
          totalSec -= (sec - currentOutSec);
        }
        currentOutSec = null;
      }
    }

    if (totalSec < 0) totalSec = 0;
    return totalSec / 3600.0;
  }

  String? get workHoursText {
    final h = workHours;
    if (h == null) return null;
    return '${h.toStringAsFixed(1)}hr';
  }

  static int? _parseSeconds(String? hhMmSs) {
    if (hhMmSs == null || hhMmSs.trim().isEmpty) return null;
    final parts = hhMmSs.trim().split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final s = parts.length >= 3 ? (int.tryParse(parts[2]) ?? 0) : 0;
    if (h == null || m == null) return null;
    return h * 3600 + m * 60 + s;
  }

  static String _shortTime(String hhMmSs) {
    final parts = hhMmSs.trim().split(':');
    if (parts.length >= 2) {
      return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
    }
    return hhMmSs.trim();
  }
}

/// 單筆打卡紀錄
class AttendanceRecordItem {
  final int? attNo;
  final String type;
  final String typeNm;
  final String time;

  const AttendanceRecordItem({
    required this.attNo,
    required this.type,
    required this.typeNm,
    required this.time,
  });

  factory AttendanceRecordItem.fromJson(Map<String, dynamic> json) {
    final rawAttNo = json['attNo'];
    return AttendanceRecordItem(
      attNo: rawAttNo is int ? rawAttNo : int.tryParse('${rawAttNo ?? ''}'),
      type: (json['type'] ?? '').toString().trim(),
      typeNm: (json['typeNm'] ?? '').toString().trim(),
      time: (json['time'] ?? '').toString().trim(),
    );
  }

  String get displayTypeNm {
    if (typeNm.isNotEmpty) return typeNm;
    switch (type.toUpperCase()) {
      case 'I':
        return '上班';
      case 'O':
        return '下班';
      case 'W':
        return '外出';
      case 'B':
        return '返回';
      default:
        return type;
    }
  }
}


/// 本人 GPS 打卡回傳（POST /api/tutoring/attendance）
class AttendancePunchResponse {
  final bool success;
  final String message;
  final AttendancePunchData? attendance;
  final num? distance;
  final num? allowedRange;

  const AttendancePunchResponse({
    required this.success,
    required this.message,
    this.attendance,
    this.distance,
    this.allowedRange,
  });

  factory AttendancePunchResponse.fromJson(Map<String, dynamic> json) {
    final rawAttendance = json['attendance'];
    final attendance = rawAttendance is Map<String, dynamic>
        ? AttendancePunchData.fromJson(rawAttendance)
        : (rawAttendance is Map
        ? AttendancePunchData.fromJson(
      Map<String, dynamic>.from(rawAttendance),
    )
        : null);

    return AttendancePunchResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      attendance: attendance,
      distance: _parseNum(json['distance']) ?? attendance?.distance,
      allowedRange: _parseNum(json['allowedRange']) ?? attendance?.allowedRange,
    );
  }

  static num? _parseNum(dynamic value) {
    if (value == null) return null;
    if (value is num) return value;
    return num.tryParse(value.toString());
  }
}

class AttendancePunchData {
  final int? attNo;
  final String depmNo;
  final String type;
  final String typeNm;
  final String date;
  final String time;
  final num? distance;
  final num? allowedRange;

  const AttendancePunchData({
    this.attNo,
    required this.depmNo,
    required this.type,
    required this.typeNm,
    required this.date,
    required this.time,
    this.distance,
    this.allowedRange,
  });

  factory AttendancePunchData.fromJson(Map<String, dynamic> json) {
    final rawAttNo = json['attNo'];
    return AttendancePunchData(
      attNo: rawAttNo is int
          ? rawAttNo
          : int.tryParse(rawAttNo?.toString() ?? ''),
      depmNo: (json['depmNo'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      typeNm: (json['typeNm'] ?? '').toString(),
      date: (json['date'] ?? '').toString(),
      time: (json['time'] ?? '').toString(),
      distance: AttendancePunchResponse._parseNum(json['distance']),
      allowedRange: AttendancePunchResponse._parseNum(json['allowedRange']),
    );
  }
}
