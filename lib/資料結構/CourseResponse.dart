class CourseListResponse {
  final bool success;
  final String msg;
  final CourseListData? data;

  CourseListResponse({
    required this.success,
    required this.msg,
    this.data,
  });

  factory CourseListResponse.fromJson(Map<String, dynamic> json) {
    return CourseListResponse(
      success: json['success'] == true,
      msg: json['msg']?.toString() ?? '',
      data: json['data'] != null ? CourseListData.fromJson(json['data']) : null,
    );
  }
}

class CourseListData {
  final List<CourseDetailItem> courses;
  final int total;

  CourseListData({
    required this.courses,
    required this.total,
  });

  factory CourseListData.fromJson(Map<String, dynamic> json) {
    return CourseListData(
      courses: (json['courses'] as List<dynamic>?)
          ?.map((e) => CourseDetailItem.fromJson(e))
          .toList() ??
          [],
      total: json['total'] is int
          ? json['total']
          : int.tryParse('${json['total']}') ?? 0,
    );
  }
}

class CourseDetailItem {
  final String courseNo;
  final String courseNm;
  final String depmNo;
  final String depmNm;
  final String teacherNo;
  final String teacherNm;
  final String classroom;
  final List<int> weekdays;
  final String startTime;
  final double hours;
  final String status;
  final int studentCount;
  final CourseProgress? progress;
  final List<LessonItem> lessons;

  CourseDetailItem({
    required this.courseNo,
    required this.courseNm,
    required this.depmNo,
    required this.depmNm,
    required this.teacherNo,
    required this.teacherNm,
    required this.classroom,
    required this.weekdays,
    required this.startTime,
    required this.hours,
    required this.status,
    required this.studentCount,
    this.progress,
    required this.lessons,
  });

  factory CourseDetailItem.fromJson(Map<String, dynamic> json) {
    return CourseDetailItem(
      courseNo: json['courseNo']?.toString() ?? '',
      courseNm: json['courseNm']?.toString() ?? '',
      depmNo: json['depmNo']?.toString() ?? '',
      depmNm: json['depmNm']?.toString() ?? '',
      teacherNo: json['teacherNo']?.toString() ?? '',
      teacherNm: json['teacherNm']?.toString() ?? '',
      classroom: json['classroom']?.toString() ?? '',
      weekdays: (json['weekdays'] as List<dynamic>?)
          ?.map((e) => int.tryParse('$e') ?? 0)
          .toList() ??
          [],
      startTime: json['startTime']?.toString() ?? '',
      hours: (json['hours'] is num)
          ? (json['hours'] as num).toDouble()
          : double.tryParse('${json['hours']}') ?? 0.0,
      status: json['status']?.toString() ?? '',
      studentCount: json['studentCount'] is int
          ? json['studentCount']
          : int.tryParse('${json['studentCount']}') ?? 0,
      progress: json['progress'] != null
          ? CourseProgress.fromJson(json['progress'])
          : null,
      lessons: (json['lessons'] as List<dynamic>?)
          ?.map((e) => LessonItem.fromJson(e))
          .toList() ??
          [],
    );
  }
}

class CourseProgress {
  final String status; // 未開始 / 進行中 / 已完成
  final int totalLessons;
  final int completedLessons;
  final int remainingLessons;
  final String firstLessonDate;
  final String lastLessonDate;

  CourseProgress({
    required this.status,
    required this.totalLessons,
    required this.completedLessons,
    required this.remainingLessons,
    required this.firstLessonDate,
    required this.lastLessonDate,
  });

  factory CourseProgress.fromJson(Map<String, dynamic> json) {
    return CourseProgress(
      status: json['status']?.toString() ?? '',
      totalLessons: json['totalLessons'] is int
          ? json['totalLessons']
          : int.tryParse('${json['totalLessons']}') ?? 0,
      completedLessons: json['completedLessons'] is int
          ? json['completedLessons']
          : int.tryParse('${json['completedLessons']}') ?? 0,
      remainingLessons: json['remainingLessons'] is int
          ? json['remainingLessons']
          : int.tryParse('${json['remainingLessons']}') ?? 0,
      firstLessonDate: json['firstLessonDate']?.toString() ?? '',
      lastLessonDate: json['lastLessonDate']?.toString() ?? '',
    );
  }
}

class LessonItem {
  final int courseSr;
  final String courseDate;
  final String startTime;
  final double hours;
  final String status; // 待上課 / 已完成 / 已取消
  final String note;

  LessonItem({
    required this.courseSr,
    required this.courseDate,
    required this.startTime,
    required this.hours,
    required this.status,
    required this.note,
  });

  factory LessonItem.fromJson(Map<String, dynamic> json) {
    return LessonItem(
      courseSr: json['courseSr'] is int
          ? json['courseSr']
          : int.tryParse('${json['courseSr']}') ?? 0,
      courseDate: json['courseDate']?.toString() ?? '',
      startTime: json['startTime']?.toString() ?? '',
      hours: (json['hours'] is num)
          ? (json['hours'] as num).toDouble()
          : double.tryParse('${json['hours']}') ?? 0.0,
      status: json['status']?.toString() ?? '',
      note: json['note']?.toString() ?? '',
    );
  }
}
