int _parseTeacherDailyInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse(value.toString().trim()) ?? fallback;
}

// ==========================================
// 1. 讀取學生聯絡簿 (GET /api/tutoring/daily?csNo=...&date=...)
// ==========================================

class TeacherDailyPhoto {
  final int photoSr;
  final String photoNm;
  final String photoLink;

  const TeacherDailyPhoto({
    required this.photoSr,
    required this.photoNm,
    required this.photoLink,
  });

  factory TeacherDailyPhoto.fromJson(Map<String, dynamic> json) {
    return TeacherDailyPhoto(
      photoSr: _parseTeacherDailyInt(json['photoSr']),
      photoNm: (json['photoNm'] ?? '').toString().trim(),
      photoLink: (json['photoLink'] ?? '').toString().trim(),
    );
  }
}

class TeacherDailyUrl {
  final int urlSr;
  final String urlNm;
  final String urlLink;

  const TeacherDailyUrl({
    required this.urlSr,
    required this.urlNm,
    required this.urlLink,
  });

  factory TeacherDailyUrl.fromJson(Map<String, dynamic> json) {
    return TeacherDailyUrl(
      urlSr: _parseTeacherDailyInt(json['urlSr']),
      urlNm: (json['urlNm'] ?? '').toString().trim(),
      urlLink: (json['urlLink'] ?? '').toString().trim(),
    );
  }
}

class TeacherDailyItem {
  final int dailySr;
  final String itemNo;
  final String itemNm;
  final String dataText;
  final String itemNote;
  final String courseNo;
  final String courseNm;
  final List<TeacherDailyPhoto> photos;
  final List<TeacherDailyUrl> urls;

  const TeacherDailyItem({
    required this.dailySr,
    required this.itemNo,
    required this.itemNm,
    required this.dataText,
    this.itemNote = '',
    required this.courseNo,
    required this.courseNm,
    this.photos = const [],
    this.urls = const [],
  });

  factory TeacherDailyItem.fromJson(Map<String, dynamic> json) {
    final rawPhotos = json['photos'];
    final List<TeacherDailyPhoto> photos = rawPhotos is List
        ? rawPhotos
        .whereType()
        .map(
          (e) => TeacherDailyPhoto.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <TeacherDailyPhoto>[];

    final rawUrls = json['urls'];
    final List<TeacherDailyUrl> urls = rawUrls is List
        ? rawUrls
        .whereType()
        .map(
          (e) => TeacherDailyUrl.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <TeacherDailyUrl>[];

    return TeacherDailyItem(
      dailySr: _parseTeacherDailyInt(json['dailySr']),
      itemNo: (json['itemNo'] ?? '').toString().trim(),
      itemNm: (json['itemNm'] ?? '').toString().trim(),
      dataText: (json['dataText'] ?? '').toString().trim(),
      itemNote: (json['itemNote'] ?? '').toString().trim(),
      courseNo: (json['courseNo'] ?? '').toString().trim(),
      courseNm: (json['courseNm'] ?? '').toString().trim(),
      photos: photos,
      urls: urls,
    );
  }
}

class TeacherDailyStudentBrief {
  final String csNo;
  final String csNm;

  const TeacherDailyStudentBrief({
    required this.csNo,
    required this.csNm,
  });

  factory TeacherDailyStudentBrief.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const TeacherDailyStudentBrief(csNo: '', csNm: '');
    }
    return TeacherDailyStudentBrief(
      csNo: (json['csNo'] ?? '').toString().trim(),
      csNm: (json['csNm'] ?? '').toString().trim(),
    );
  }
}

class TeacherDailyStudentResponse {
  final bool success;
  final String message;
  final bool exists;
  final String date;
  final String? dailyNo;
  final TeacherDailyStudentBrief student;
  final List<TeacherDailyItem> items;
  final bool parentSigned;
  final String? parentSignerNm;
  final String? parentReply;
  final String? parentSignLink;

  const TeacherDailyStudentResponse({
    required this.success,
    this.message = '',
    this.exists = false,
    this.date = '',
    this.dailyNo,
    this.student = const TeacherDailyStudentBrief(csNo: '', csNm: ''),
    this.items = const [],
    this.parentSigned = false,
    this.parentSignerNm,
    this.parentReply,
    this.parentSignLink,
  });

  factory TeacherDailyStudentResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;

    final rawStudent = payload['student'];
    final rawItems = payload['items'];
    final List<TeacherDailyItem> items = rawItems is List
        ? rawItems
        .whereType()
        .map(
          (e) => TeacherDailyItem.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <TeacherDailyItem>[];

    // 兼容若後端一併帶回 replyInfo / status 判斷家長是否已簽名
    final rawReplyInfo = payload['replyInfo'];
    final Map<String, dynamic>? replyMap =
    rawReplyInfo is Map ? Map<String, dynamic>.from(rawReplyInfo) : null;
    final statusStr = (payload['status'] ?? '').toString().trim().toUpperCase();
    final bool signed = replyMap?['replied'] == true ||
        payload['signed'] == true ||
        statusStr == 'C';

    String? optStr(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    return TeacherDailyStudentResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      exists: payload['exists'] == true || items.isNotEmpty,
      date: (payload['date'] ?? '').toString().trim(),
      dailyNo: optStr(payload['dailyNo']),
      student: TeacherDailyStudentBrief.fromJson(
        rawStudent is Map ? Map<String, dynamic>.from(rawStudent) : null,
      ),
      items: items,
      parentSigned: signed,
      parentSignerNm: optStr(replyMap?['userNm']),
      parentReply: optStr(replyMap?['reply']),
      parentSignLink: optStr(replyMap?['signLink']),
    );
  }
}

// ==========================================
// 2. 讀取九宮格設定 (GET /api/tutoring/daily/config)
// ==========================================

class DailyConfigOption {
  final int listSr;
  final String listNm;

  const DailyConfigOption({
    required this.listSr,
    required this.listNm,
  });

  factory DailyConfigOption.fromJson(Map<String, dynamic> json) {
    return DailyConfigOption(
      listSr: _parseTeacherDailyInt(json['listSr']),
      listNm: (json['listNm'] ?? '').toString().trim(),
    );
  }
}

class DailyConfigItem {
  final String itemNo;
  final String itemNm;
  final String style; // T / R / L / N / M / C / S
  final String? unit;
  final bool showNote;
  final bool showPhoto;
  final bool showUrl;
  final List<DailyConfigOption> options;

  const DailyConfigItem({
    required this.itemNo,
    required this.itemNm,
    required this.style,
    this.unit,
    this.showNote = false,
    this.showPhoto = false,
    this.showUrl = false,
    this.options = const [],
  });

  factory DailyConfigItem.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final List<DailyConfigOption> options = rawOptions is List
        ? rawOptions
        .whereType()
        .map(
          (e) => DailyConfigOption.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <DailyConfigOption>[];

    final rawUnit = json['unit']?.toString().trim();

    return DailyConfigItem(
      itemNo: (json['itemNo'] ?? '').toString().trim(),
      itemNm: (json['itemNm'] ?? '').toString().trim(),
      style: (json['style'] ?? 'T').toString().trim().toUpperCase(),
      unit: (rawUnit != null && rawUnit.isNotEmpty) ? rawUnit : null,
      showNote: (json['showNote'] ?? 'N').toString().trim().toUpperCase() == 'Y',
      showPhoto:
      (json['showPhoto'] ?? 'N').toString().trim().toUpperCase() == 'Y',
      showUrl: (json['showUrl'] ?? 'N').toString().trim().toUpperCase() == 'Y',
      options: options,
    );
  }
}

class DailyConfigGroup {
  final int gridSr;
  final List<DailyConfigItem> items;

  const DailyConfigGroup({
    required this.gridSr,
    this.items = const [],
  });

  factory DailyConfigGroup.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final List<DailyConfigItem> items = rawItems is List
        ? rawItems
        .whereType()
        .map((e) => DailyConfigItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <DailyConfigItem>[];

    return DailyConfigGroup(
      gridSr: _parseTeacherDailyInt(json['gridSr']),
      items: items,
    );
  }
}

class DailyConfigResponse {
  final bool success;
  final String message;
  final String source;
  final List<DailyConfigGroup> groups;

  const DailyConfigResponse({
    required this.success,
    this.message = '',
    this.source = '',
    this.groups = const [],
  });

  /// 展平所有可用九宮格項目
  List<DailyConfigItem> get allItems =>
      groups.expand((g) => g.items).toList();

  factory DailyConfigResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;

    final rawGroups = payload['groups'];
    final List<DailyConfigGroup> groups = rawGroups is List
        ? rawGroups
        .whereType()
        .map(
          (e) => DailyConfigGroup.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <DailyConfigGroup>[];
    groups.sort((a, b) => a.gridSr.compareTo(b.gridSr));

    return DailyConfigResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      source: (payload['source'] ?? '').toString().trim(),
      groups: groups,
    );
  }
}

// ==========================================
// 3. 新增 / 編輯 / 刪除聯絡簿共用回應
// ==========================================

class DailyActionResponse {
  final bool success;
  final String message;
  final Map<String, dynamic>? raw;

  const DailyActionResponse({
    required this.success,
    this.message = '',
    this.raw,
  });

  factory DailyActionResponse.fromJson(Map<String, dynamic> json) {
    return DailyActionResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      raw: json,
    );
  }
}
