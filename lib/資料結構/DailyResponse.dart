int _parseDailyInt(dynamic value, {int fallback = 0}) {
  if (value == null) return fallback;
  if (value is int) return value;
  if (value is num) return value.round();
  return int.tryParse(value.toString().trim()) ?? fallback;
}

class DailySummary {
  final int studentCount;
  final int dailyCount;
  final int unread;

  const DailySummary({
    this.studentCount = 0,
    this.dailyCount = 0,
    this.unread = 0,
  });

  factory DailySummary.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const DailySummary();
    return DailySummary(
      studentCount: _parseDailyInt(json['studentCount']),
      dailyCount: _parseDailyInt(json['dailyCount']),
      unread: _parseDailyInt(json['unread']),
    );
  }
}

class DailyCourseBrief {
  final String dailyNo;
  final String courseNo;
  final String courseNm;
  final String teacherNm;
  final int itemCount;

  const DailyCourseBrief({
    required this.dailyNo,
    required this.courseNo,
    required this.courseNm,
    required this.teacherNm,
    required this.itemCount,
  });

  factory DailyCourseBrief.fromJson(Map<String, dynamic> json) {
    return DailyCourseBrief(
      dailyNo: (json['dailyNo'] ?? '').toString().trim(),
      courseNo: (json['courseNo'] ?? '').toString().trim(),
      courseNm: (json['courseNm'] ?? '').toString().trim(),
      teacherNm: (json['teacherNm'] ?? '').toString().trim(),
      itemCount: _parseDailyInt(json['itemCount']),
    );
  }
}

class DailyStudentOverview {
  final String csNo;
  final String csNm;
  final int dailyCount;
  final String status; // U = 未讀, R = 已讀, C = 本人已回簽
  final String statusNm;
  final List<DailyCourseBrief> items;

  const DailyStudentOverview({
    required this.csNo,
    required this.csNm,
    this.dailyCount = 0,
    this.status = 'U',
    this.statusNm = '',
    this.items = const [],
  });

  /// 取得該生於當日不重複的 dailyNo 清單
  List<String> get uniqueDailyNos {
    final Set<String> set = <String>{};
    for (final item in items) {
      if (item.dailyNo.isNotEmpty) set.add(item.dailyNo);
    }
    return set.toList();
  }

  factory DailyStudentOverview.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final List<DailyCourseBrief> items = rawItems is List
        ? rawItems
        .whereType()
        .map((e) => DailyCourseBrief.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <DailyCourseBrief>[];

    return DailyStudentOverview(
      csNo: (json['csNo'] ?? '').toString().trim(),
      csNm: (json['csNm'] ?? '').toString().trim(),
      dailyCount: _parseDailyInt(json['dailyCount'], fallback: items.length),
      status: (json['status'] ?? 'U').toString().trim().toUpperCase(),
      statusNm: (json['statusNm'] ?? '').toString().trim(),
      items: items,
    );
  }
}

class DailyListResponse {
  final bool success;
  final String message;
  final String date;
  final DailySummary summary;
  final List<DailyStudentOverview> students;

  const DailyListResponse({
    required this.success,
    this.message = '',
    this.date = '',
    this.summary = const DailySummary(),
    this.students = const [],
  });

  factory DailyListResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;

    final rawSummary = payload['summary'];
    final rawStudents = payload['students'];
    final List<DailyStudentOverview> students = rawStudents is List
        ? rawStudents
        .whereType()
        .map(
          (e) =>
          DailyStudentOverview.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <DailyStudentOverview>[];

    return DailyListResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      date: (payload['date'] ?? '').toString().trim(),
      summary: DailySummary.fromJson(
        rawSummary is Map ? Map<String, dynamic>.from(rawSummary) : null,
      ),
      students: students,
    );
  }
}

// ==========================================
// 聯絡簿明細 (GET /api/tutoring/daily/{dailyNo})
// ==========================================

class DailyStudentInfo {
  final String csNo;
  final String csNm;

  const DailyStudentInfo({
    required this.csNo,
    required this.csNm,
  });

  factory DailyStudentInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const DailyStudentInfo(csNo: '', csNm: '');
    return DailyStudentInfo(
      csNo: (json['csNo'] ?? '').toString().trim(),
      csNm: (json['csNm'] ?? '').toString().trim(),
    );
  }
}

class DailyPhotoItem {
  final int photoSr;
  final String photoNm;
  final String photoLink;

  const DailyPhotoItem({
    required this.photoSr,
    required this.photoNm,
    required this.photoLink,
  });

  factory DailyPhotoItem.fromJson(Map<String, dynamic> json) {
    return DailyPhotoItem(
      photoSr: _parseDailyInt(json['photoSr']),
      photoNm: (json['photoNm'] ?? '').toString().trim(),
      photoLink: (json['photoLink'] ?? '').toString().trim(),
    );
  }
}

class DailyUrlItem {
  final int urlSr;
  final String urlNm;
  final String urlLink;

  const DailyUrlItem({
    required this.urlSr,
    required this.urlNm,
    required this.urlLink,
  });

  factory DailyUrlItem.fromJson(Map<String, dynamic> json) {
    return DailyUrlItem(
      urlSr: _parseDailyInt(json['urlSr']),
      urlNm: (json['urlNm'] ?? '').toString().trim(),
      urlLink: (json['urlLink'] ?? '').toString().trim(),
    );
  }
}

class DailyCourseItem {
  final String itemNo;
  final String itemNm;
  final String dataText;
  final List<DailyPhotoItem> photos;
  final List<DailyUrlItem> urls;

  const DailyCourseItem({
    required this.itemNo,
    required this.itemNm,
    required this.dataText,
    this.photos = const [],
    this.urls = const [],
  });

  factory DailyCourseItem.fromJson(Map<String, dynamic> json) {
    final rawPhotos = json['photos'];
    final List<DailyPhotoItem> photos = rawPhotos is List
        ? rawPhotos
        .whereType()
        .map((e) => DailyPhotoItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <DailyPhotoItem>[];

    final rawUrls = json['urls'];
    final List<DailyUrlItem> urls = rawUrls is List
        ? rawUrls
        .whereType()
        .map((e) => DailyUrlItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <DailyUrlItem>[];

    return DailyCourseItem(
      itemNo: (json['itemNo'] ?? '').toString().trim(),
      itemNm: (json['itemNm'] ?? '').toString().trim(),
      dataText: (json['dataText'] ?? '').toString().trim(),
      photos: photos,
      urls: urls,
    );
  }
}

class DailyCourseDetail {
  final String courseNo;
  final String courseNm;
  final String teacherNm;
  final List<DailyCourseItem> items;

  const DailyCourseDetail({
    required this.courseNo,
    required this.courseNm,
    required this.teacherNm,
    this.items = const [],
  });

  factory DailyCourseDetail.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final List<DailyCourseItem> items = rawItems is List
        ? rawItems
        .whereType()
        .map((e) => DailyCourseItem.fromJson(Map<String, dynamic>.from(e)))
        .toList()
        : <DailyCourseItem>[];

    return DailyCourseDetail(
      courseNo: (json['courseNo'] ?? '').toString().trim(),
      courseNm: (json['courseNm'] ?? '').toString().trim(),
      teacherNm: (json['teacherNm'] ?? '').toString().trim(),
      items: items,
    );
  }
}

class DailyReplyInfo {
  final bool replied;
  final String? userNo;
  final String? userNm;
  final String? signLink;
  final String? reply;
  final String? replyAt;
  final String? updateAt;
  final bool isMine;
  final bool editable;
  final String? editableUntil;

  const DailyReplyInfo({
    this.replied = false,
    this.userNo,
    this.userNm,
    this.signLink,
    this.reply,
    this.replyAt,
    this.updateAt,
    this.isMine = false,
    this.editable = false,
    this.editableUntil,
  });

  factory DailyReplyInfo.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const DailyReplyInfo();

    String? parseOpt(dynamic v) {
      if (v == null) return null;
      final s = v.toString().trim();
      return s.isEmpty ? null : s;
    }

    final userNo = parseOpt(json['userNo']);
    final signLink = parseOpt(json['signLink']);
    final replyAt = parseOpt(json['replyAt']);
    final bool repliedFlag = json['replied'] == true ||
        (json['replied'] == null &&
            (signLink != null || replyAt != null || userNo != null));

    return DailyReplyInfo(
      replied: repliedFlag,
      userNo: userNo,
      userNm: parseOpt(json['userNm']),
      signLink: signLink,
      reply: parseOpt(json['reply']),
      replyAt: replyAt,
      updateAt: parseOpt(json['updateAt']),
      isMine: json['isMine'] == true,
      editable: json['editable'] == true,
      editableUntil: parseOpt(json['editableUntil']),
    );
  }
}

class DailyDetailResponse {
  final bool success;
  final String message;
  final String dailyNo;
  final String date;
  final String status; // U / R / C
  final String statusNm;
  final DailyStudentInfo student;
  final List<DailyCourseDetail> courses;
  final DailyReplyInfo replyInfo;

  const DailyDetailResponse({
    required this.success,
    this.message = '',
    this.dailyNo = '',
    this.date = '',
    this.status = 'R',
    this.statusNm = '',
    this.student = const DailyStudentInfo(csNo: '', csNm: ''),
    this.courses = const [],
    this.replyInfo = const DailyReplyInfo(),
  });

  factory DailyDetailResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;

    final rawStudent = payload['student'];
    final rawCourses = payload['courses'];
    final rawReplyInfo = payload['replyInfo'];

    final List<DailyCourseDetail> courses = rawCourses is List
        ? rawCourses
        .whereType()
        .map(
          (e) => DailyCourseDetail.fromJson(Map<String, dynamic>.from(e)),
    )
        .toList()
        : <DailyCourseDetail>[];

    return DailyDetailResponse(
      success: json['success'] == true,
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      dailyNo: (payload['dailyNo'] ?? '').toString().trim(),
      date: (payload['date'] ?? '').toString().trim(),
      status: (payload['status'] ?? 'R').toString().trim().toUpperCase(),
      statusNm: (payload['statusNm'] ?? '').toString().trim(),
      student: DailyStudentInfo.fromJson(
        rawStudent is Map ? Map<String, dynamic>.from(rawStudent) : null,
      ),
      courses: courses,
      replyInfo: DailyReplyInfo.fromJson(
        rawReplyInfo is Map ? Map<String, dynamic>.from(rawReplyInfo) : null,
      ),
    );
  }
}

// ==========================================
// 聯絡簿回簽 / 修改回簽 Response
// ==========================================

class DailyReplyResponse {
  final bool success;
  final String code;
  final String message;
  final String dailyNo;
  final String csNo;
  final String status;
  final String statusNm;
  final DailyReplyInfo? replyInfo;

  const DailyReplyResponse({
    required this.success,
    this.code = '',
    this.message = '',
    this.dailyNo = '',
    this.csNo = '',
    this.status = '',
    this.statusNm = '',
    this.replyInfo,
  });

  factory DailyReplyResponse.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> payload =
    rawData is Map ? Map<String, dynamic>.from(rawData) : json;
    final rawReplyInfo = payload['replyInfo'];

    return DailyReplyResponse(
      success: json['success'] == true,
      code: (json['code'] ?? payload['code'] ?? '').toString().trim(),
      message: (json['message'] ?? json['msg'] ?? '').toString(),
      dailyNo: (payload['dailyNo'] ?? '').toString().trim(),
      csNo: (payload['csNo'] ?? '').toString().trim(),
      status: (payload['status'] ?? '').toString().trim().toUpperCase(),
      statusNm: (payload['statusNm'] ?? '').toString().trim(),
      replyInfo: rawReplyInfo is Map
          ? DailyReplyInfo.fromJson(Map<String, dynamic>.from(rawReplyInfo))
          : null,
    );
  }
}
