class AdminNoticeListResponse {
  final bool success;
  final String msg;
  final AdminNoticeListData? data;

  AdminNoticeListResponse({
    required this.success,
    required this.msg,
    this.data,
  });

  factory AdminNoticeListResponse.fromJson(Map<String, dynamic> json) {
    return AdminNoticeListResponse(
      success: json['success'] == true,
      msg: json['msg']?.toString() ?? '',
      data: json['data'] is Map<String, dynamic>
          ? AdminNoticeListData.fromJson(json['data'] as Map<String, dynamic>)
          : null,
    );
  }
}

class AdminNoticeListData {
  final List<AdminNoticeItem> items;
  final AdminNoticeGroups? groups;
  final int total;

  AdminNoticeListData({
    required this.items,
    this.groups,
    required this.total,
  });

  factory AdminNoticeListData.fromJson(Map<String, dynamic> json) {
    return AdminNoticeListData(
      items: (json['items'] as List<dynamic>?)
          ?.whereType()
          .map((e) => AdminNoticeItem.fromJson(e))
          .toList() ??
          [],
      groups: json['groups'] is Map<String, dynamic>
          ? AdminNoticeGroups.fromJson(json['groups'] as Map<String, dynamic>)
          : null,
      total: _parseInt(json['total']),
    );
  }
}

class AdminNoticeItem {
  final String noticeNo;
  final String noticeType; // S: 校園公告, A: 活動公告, M: 系統維護
  final String title;
  final String detail;
  final String depmNo;
  final String targetType; // A: 全校家長, C: 特定班級, I: 指定課程, S: 指定學生
  final String startDate;
  final String endDate;
  final String status; // Y: 啟用, N: 停用, S: 草稿
  final String pinTop; // Y / N
  final String popup; // Y / N
  final int fileCount;
  final int sendCount;
  final int successCount;
  final int failCount;
  final String addUser;
  final String addUserNm;
  final String addDate;

  AdminNoticeItem({
    required this.noticeNo,
    required this.noticeType,
    required this.title,
    required this.detail,
    required this.depmNo,
    required this.targetType,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.pinTop,
    required this.popup,
    required this.fileCount,
    required this.sendCount,
    required this.successCount,
    required this.failCount,
    required this.addUser,
    required this.addUserNm,
    required this.addDate,
  });

  factory AdminNoticeItem.fromJson(Map<String, dynamic> json) {
    return AdminNoticeItem(
      noticeNo: json['noticeNo']?.toString() ?? '',
      noticeType: json['noticeType']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      detail: json['detail']?.toString() ?? '',
      depmNo: json['depmNo']?.toString() ?? '',
      targetType: json['targetType']?.toString() ?? '',
      startDate: json['startDate']?.toString() ?? '',
      endDate: json['endDate']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      pinTop: json['pinTop']?.toString() ?? 'N',
      popup: json['popup']?.toString() ?? 'N',
      fileCount: _parseInt(json['fileCount']),
      sendCount: _parseInt(json['sendCount']),
      successCount: _parseInt(json['successCount']),
      failCount: _parseInt(json['failCount']),
      addUser: json['addUser']?.toString() ?? '',
      addUserNm: json['addUserNm']?.toString() ?? '',
      addDate: json['addDate']?.toString() ?? '',
    );
  }
}

class AdminNoticeGroups {
  final List<NoticeGroupCount> noticeTypes;
  final List<NoticeGroupCount> statuses;
  final List<NoticeGroupCount> targetTypes;

  AdminNoticeGroups({
    required this.noticeTypes,
    required this.statuses,
    required this.targetTypes,
  });

  factory AdminNoticeGroups.fromJson(Map<String, dynamic> json) {
    List<NoticeGroupCount> parseList(dynamic raw) {
      return (raw as List<dynamic>?)
          ?.whereType()
          .map((e) => NoticeGroupCount.fromJson(e))
          .toList() ??
          [];
    }

    return AdminNoticeGroups(
      noticeTypes: parseList(json['noticeTypes']),
      statuses: parseList(json['statuses']),
      targetTypes: parseList(json['targetTypes']),
    );
  }
}

class NoticeGroupCount {
  final String code;
  final String name;
  final int count;

  NoticeGroupCount({
    required this.code,
    required this.name,
    required this.count,
  });

  factory NoticeGroupCount.fromJson(Map<String, dynamic> json) {
    return NoticeGroupCount(
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      count: _parseInt(json['count']),
    );
  }
}

int _parseInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? 0;
}
