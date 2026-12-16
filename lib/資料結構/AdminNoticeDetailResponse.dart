class AdminNoticeDetailResponse {
  final bool success;
  final String msg;
  final AdminNoticeDetailData? data;

  AdminNoticeDetailResponse({
    required this.success,
    required this.msg,
    this.data,
  });

  factory AdminNoticeDetailResponse.fromJson(Map<String, dynamic> json) {
    return AdminNoticeDetailResponse(
      success: json['success'] == true,
      msg: json['msg']?.toString() ?? '',
      data: json['data'] is Map<String, dynamic>
          ? AdminNoticeDetailData.fromJson(json['data'] as Map<String, dynamic>)
          : null,
    );
  }
}

class AdminNoticeDetailData {
  final String noticeNo;
  final String noticeType;
  final String title;
  final String detail;
  final String depmNo;
  final String targetType;
  final String startDate;
  final String endDate;
  final String status;
  final String pinTop;
  final String popup;
  final AdminNoticeTargets targets;
  final List<AdminNoticeFile> files;
  final String addUser;
  final String addDate;
  final String? editUser;
  final String? editDate;

  AdminNoticeDetailData({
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
    required this.targets,
    required this.files,
    required this.addUser,
    required this.addDate,
    this.editUser,
    this.editDate,
  });

  factory AdminNoticeDetailData.fromJson(Map<String, dynamic> json) {
    return AdminNoticeDetailData(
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
      targets: json['targets'] is Map<String, dynamic>
          ? AdminNoticeTargets.fromJson(json['targets'] as Map<String, dynamic>)
          : AdminNoticeTargets.empty(),
      files: (json['files'] as List<dynamic>?)
          ?.whereType()
          .map((e) => AdminNoticeFile.fromJson(e))
          .toList() ??
          [],
      addUser: json['addUser']?.toString() ?? '',
      addDate: json['addDate']?.toString() ?? '',
      editUser: json['editUser']?.toString(),
      editDate: json['editDate']?.toString(),
    );
  }
}

class AdminNoticeTargets {
  final List<NoticeTargetClass> classes;
  final List<NoticeTargetCourse> courses;
  final List<NoticeTargetStudent> students;

  AdminNoticeTargets({
    required this.classes,
    required this.courses,
    required this.students,
  });

  factory AdminNoticeTargets.empty() =>
      AdminNoticeTargets(classes: const [], courses: const [], students: const []);

  factory AdminNoticeTargets.fromJson(Map<String, dynamic> json) {
    return AdminNoticeTargets(
      classes: (json['classes'] as List<dynamic>?)
          ?.whereType()
          .map((e) => NoticeTargetClass.fromJson(e))
          .toList() ??
          [],
      courses: (json['courses'] as List<dynamic>?)
          ?.whereType()
          .map((e) => NoticeTargetCourse.fromJson(e))
          .toList() ??
          [],
      students: (json['students'] as List<dynamic>?)
          ?.whereType()
          .map((e) => NoticeTargetStudent.fromJson(e))
          .toList() ??
          [],
    );
  }
}

class NoticeTargetClass {
  final int classNo;
  final String classNm;

  NoticeTargetClass({required this.classNo, required this.classNm});

  factory NoticeTargetClass.fromJson(Map<String, dynamic> json) {
    return NoticeTargetClass(
      classNo: json['classNo'] is int
          ? json['classNo'] as int
          : int.tryParse(json['classNo']?.toString() ?? '') ?? 0,
      classNm: json['classNm']?.toString() ?? '',
    );
  }
}

class NoticeTargetCourse {
  final String courseNo;
  final String courseNm;

  NoticeTargetCourse({required this.courseNo, required this.courseNm});

  factory NoticeTargetCourse.fromJson(Map<String, dynamic> json) {
    return NoticeTargetCourse(
      courseNo: json['courseNo']?.toString() ?? '',
      courseNm: json['courseNm']?.toString() ?? '',
    );
  }
}

class NoticeTargetStudent {
  final String csNo;
  final String csNm;
  final int classNo;

  NoticeTargetStudent({
    required this.csNo,
    required this.csNm,
    required this.classNo,
  });

  factory NoticeTargetStudent.fromJson(Map<String, dynamic> json) {
    return NoticeTargetStudent(
      csNo: json['csNo']?.toString() ?? '',
      csNm: json['csNm']?.toString() ?? '',
      classNo: json['classNo'] is int
          ? json['classNo'] as int
          : int.tryParse(json['classNo']?.toString() ?? '') ?? 0,
    );
  }
}

class AdminNoticeFile {
  final int fileSr;
  final String fileType; // P: 圖片, D: PDF/文件, L: 外部連結
  final String fileName;
  final String fileLink;

  AdminNoticeFile({
    required this.fileSr,
    required this.fileType,
    required this.fileName,
    required this.fileLink,
  });

  factory AdminNoticeFile.fromJson(Map<String, dynamic> json) {
    return AdminNoticeFile(
      fileSr: json['fileSr'] is int
          ? json['fileSr'] as int
          : int.tryParse(json['fileSr']?.toString() ?? '') ?? 0,
      fileType: json['fileType']?.toString() ?? '',
      fileName: json['fileName']?.toString() ?? '',
      fileLink: (json['fileLink']?.toString() ?? '').trim(),
    );
  }
}
