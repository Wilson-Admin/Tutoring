class PickupStudentListResponse {
  final bool success;
  final String msg;
  final List<PickupStudentItem> items;

  const PickupStudentListResponse({
    required this.success,
    required this.msg,
    required this.items,
  });

  factory PickupStudentListResponse.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> data = (json['data'] is Map)
        ? Map<String, dynamic>.from(json['data'] as Map)
        : <String, dynamic>{};
    final List<dynamic> rawItems = (data['items'] is List)
        ? data['items'] as List<dynamic>
        : <dynamic>[];

    final List<PickupStudentItem> parsedItems = <PickupStudentItem>[];
    for (final dynamic item in rawItems) {
      if (item is Map<String, dynamic>) {
        parsedItems.add(PickupStudentItem.fromJson(item));
      } else if (item is Map) {
        parsedItems.add(
          PickupStudentItem.fromJson(Map<String, dynamic>.from(item)),
        );
      }
    }

    return PickupStudentListResponse(
      success: json['success'] == true,
      msg: (json['msg'] ?? json['message'] ?? '').toString(),
      items: parsedItems,
    );
  }
}

class PickupStudentItem {
  final String csNo;
  final String csNm;
  final String studentPicLink;
  final String classNo;
  final String classNm;
  final String depmNo;
  final String mainUserNo;
  final String mainUserNm;
  final bool isActivated;
  final int parentsCount;
  final List<String> courseNos;

  const PickupStudentItem({
    required this.csNo,
    required this.csNm,
    required this.studentPicLink,
    required this.classNo,
    required this.classNm,
    required this.depmNo,
    required this.mainUserNo,
    required this.mainUserNm,
    required this.isActivated,
    required this.parentsCount,
    required this.courseNos,
  });

  factory PickupStudentItem.fromJson(Map<String, dynamic> json) {
    final List<dynamic> rawCourses = (json['courseNos'] is List)
        ? json['courseNos'] as List<dynamic>
        : <dynamic>[];
    final List<String> parsedCourses = <String>[];
    for (final dynamic e in rawCourses) {
      if (e != null) {
        parsedCourses.add(e.toString());
      }
    }

    return PickupStudentItem(
      csNo: (json['csNo'] ?? '').toString(),
      csNm: (json['csNm'] ?? '').toString(),
      studentPicLink: (json['studentPicLink'] ?? '').toString(),
      classNo: (json['classNo'] ?? '').toString(),
      classNm: (json['classNm'] ?? '').toString(),
      depmNo: (json['depmNo'] ?? '').toString(),
      mainUserNo: (json['mainUserNo'] ?? '').toString(),
      mainUserNm: (json['mainUserNm'] ?? '').toString(),
      isActivated: json['isActivated'] == true,
      parentsCount: (json['parentsCount'] is int)
          ? json['parentsCount'] as int
          : int.tryParse((json['parentsCount'] ?? '0').toString()) ?? 0,
      courseNos: parsedCourses,
    );
  }

  /// 取得頭像顯示用姓氏（第一個字）
  String get avatarText {
    final String trimmed = csNm.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1);
  }
}

class ClassFilterOption {
  final String classNo; // '' 代表全部班級
  final String classNm;

  const ClassFilterOption({
    required this.classNo,
    required this.classNm,
  });
}

class PickupSendItemResult {
  final String? pickupNo;
  final String csNo;
  final String csNm;
  final String? parentNo;
  final String? message;
  final String status; // 'S' 成功, 'N' 失敗
  final String? fcmMessage;
  final String? sentDt;

  const PickupSendItemResult({
    required this.pickupNo,
    required this.csNo,
    required this.csNm,
    required this.parentNo,
    required this.message,
    required this.status,
    required this.fcmMessage,
    required this.sentDt,
  });

  bool get isSuccess => status.trim().toUpperCase() == 'S';

  factory PickupSendItemResult.fromJson(Map<String, dynamic> json) {
    final dynamic rawPickupNo = json['PickupNo'] ?? json['pickupNo'];
    final dynamic rawCsNo = json['CsNo'] ?? json['csNo'];
    final dynamic rawCsNm = json['CsNm'] ?? json['csNm'];
    final dynamic rawParentNo = json['ParentNo'] ?? json['parentNo'];
    final dynamic rawMessage = json['Message'] ?? json['message'];
    final dynamic rawStatus = json['Status'] ?? json['status'];
    final dynamic rawFcmMessage = json['FcmMessage'] ?? json['fcmMessage'];
    final dynamic rawSentDt = json['SentDt'] ?? json['sentDt'];

    return PickupSendItemResult(
      pickupNo: rawPickupNo?.toString(),
      csNo: (rawCsNo ?? '').toString().trim(),
      csNm: (rawCsNm ?? '').toString().trim(),
      parentNo: rawParentNo?.toString().trim(),
      message: rawMessage?.toString().trim(),
      status: (rawStatus ?? 'N').toString().trim(),
      fcmMessage: rawFcmMessage?.toString().trim(),
      sentDt: rawSentDt?.toString().trim(),
    );
  }
}

class PickupSendResult {
  final bool success;
  final String msg;
  final int total;
  final int successCount;
  final int failCount;
  final List<PickupSendItemResult> items;

  const PickupSendResult({
    required this.success,
    required this.msg,
    required this.total,
    required this.successCount,
    required this.failCount,
    required this.items,
  });

  static int _parseInt(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse((value ?? '').toString()) ?? fallback;
  }

  factory PickupSendResult.fromJson(Map<String, dynamic> json) {
    final dynamic rawData = json['data'] ?? json['Data'];
    final Map<String, dynamic> data = (rawData is Map)
        ? Map<String, dynamic>.from(rawData)
        : <String, dynamic>{};

    final dynamic rawItemsVal = data['items'] ?? data['Items'];
    final List<dynamic> rawItems =
    (rawItemsVal is List) ? rawItemsVal : <dynamic>[];

    final List<PickupSendItemResult> parsedItems = <PickupSendItemResult>[];
    for (final dynamic item in rawItems) {
      if (item is Map<String, dynamic>) {
        parsedItems.add(PickupSendItemResult.fromJson(item));
      } else if (item is Map) {
        parsedItems.add(
          PickupSendItemResult.fromJson(Map<String, dynamic>.from(item)),
        );
      }
    }

    final int calcSuccess = parsedItems
        .where((PickupSendItemResult e) => e.isSuccess)
        .length;
    final int calcFail = parsedItems.length - calcSuccess;

    return PickupSendResult(
      success: (json['success'] ?? json['Success']) == true,
      msg: (json['msg'] ?? json['message'] ?? json['Msg'] ?? '').toString(),
      total: _parseInt(data['total'] ?? data['Total'], parsedItems.length),
      successCount: _parseInt(
        data['successCount'] ?? data['SuccessCount'],
        calcSuccess,
      ),
      failCount: _parseInt(
        data['failCount'] ?? data['FailCount'],
        calcFail,
      ),
      items: parsedItems,
    );
  }
}
