class NoticeFormOptionsResponse {
  final bool success;
  final String msg;
  final NoticeFormOptionsData? data;

  NoticeFormOptionsResponse({
    required this.success,
    required this.msg,
    this.data,
  });

  factory NoticeFormOptionsResponse.fromJson(Map<String, dynamic> json) {
    return NoticeFormOptionsResponse(
      success: json['success'] == true,
      msg: json['msg']?.toString() ?? '',
      data: json['data'] is Map<String, dynamic>
          ? NoticeFormOptionsData.fromJson(json['data'] as Map<String, dynamic>)
          : null,
    );
  }
}

class NoticeFormOptionsData {
  final List<NoticeFormClassOption> classes;
  final List<NoticeFormCourseOption> courses;

  NoticeFormOptionsData({
    required this.classes,
    required this.courses,
  });

  factory NoticeFormOptionsData.fromJson(Map<String, dynamic> json) {
    return NoticeFormOptionsData(
      classes: (json['classes'] as List<dynamic>?)
          ?.whereType()
          .map((e) => NoticeFormClassOption.fromJson(e))
          .toList() ??
          [],
      courses: (json['courses'] as List<dynamic>?)
          ?.whereType()
          .map((e) => NoticeFormCourseOption.fromJson(e))
          .toList() ??
          [],
    );
  }
}

class NoticeFormClassOption {
  final int classNo;
  final String classNm;

  NoticeFormClassOption({
    required this.classNo,
    required this.classNm,
  });

  factory NoticeFormClassOption.fromJson(Map<String, dynamic> json) {
    return NoticeFormClassOption(
      classNo: json['classNo'] is int
          ? json['classNo'] as int
          : int.tryParse(json['classNo']?.toString() ?? '') ?? 0,
      classNm: json['classNm']?.toString() ?? '',
    );
  }
}

class NoticeFormCourseOption {
  final String courseNo;
  final String courseNm;

  NoticeFormCourseOption({
    required this.courseNo,
    required this.courseNm,
  });

  factory NoticeFormCourseOption.fromJson(Map<String, dynamic> json) {
    return NoticeFormCourseOption(
      courseNo: json['courseNo']?.toString() ?? '',
      courseNm: json['courseNm']?.toString() ?? '',
    );
  }
}
