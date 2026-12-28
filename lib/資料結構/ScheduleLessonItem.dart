/// 家長端本週課程表－小朋友下拉選項資料結構（對應 GET /api/tutoring/students 回傳欄位）
class ScheduleChildOption {
  final String csNo;
  final String csNm;
  final String classNm;
  final List<String> courseNos;

  const ScheduleChildOption({
    required this.csNo,
    required this.csNm,
    this.classNm = '',
    this.courseNos = const <String>[],
  });

  /// 取得頭像顯示用姓氏（第一個字）
  String get avatarText {
    final String trimmed = csNm.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed.substring(0, 1);
  }
}

/// 家長端本週課程表－單節課表項目資料結構（對應 GET /api/tutoring/courses 回傳欄位）
class ScheduleLessonItem {
  final String periodLabel; // 例：第1節
  final String courseNo;
  final String courseName; // 例：英語
  final String startTime; // 例：16:30
  final double hours; // 例：1.5
  final String depmNm; // 分校名稱
  final String classroom; // 教室名稱
  final String lessonStatus; // 待上課 / 已完成 / 已取消
  final String note; // 單堂備註（如：調課）
  final int courseSr;
  final int totalLessons;
  final String iconEmoji; // 例：🔤
  final int colorThemeIndex; // 對應卡片色系（0:白藍、1:淺橘、2:淺綠、3:淺黃）

  const ScheduleLessonItem({
    required this.periodLabel,
    required this.courseNo,
    required this.courseName,
    required this.startTime,
    required this.hours,
    required this.depmNm,
    required this.classroom,
    required this.lessonStatus,
    required this.note,
    required this.courseSr,
    required this.totalLessons,
    required this.iconEmoji,
    this.colorThemeIndex = 0,
  });

  ScheduleLessonItem copyWith({
    String? periodLabel,
    String? courseNo,
    String? courseName,
    String? startTime,
    double? hours,
    String? depmNm,
    String? classroom,
    String? lessonStatus,
    String? note,
    int? courseSr,
    int? totalLessons,
    String? iconEmoji,
    int? colorThemeIndex,
  }) {
    return ScheduleLessonItem(
      periodLabel: periodLabel ?? this.periodLabel,
      courseNo: courseNo ?? this.courseNo,
      courseName: courseName ?? this.courseName,
      startTime: startTime ?? this.startTime,
      hours: hours ?? this.hours,
      depmNm: depmNm ?? this.depmNm,
      classroom: classroom ?? this.classroom,
      lessonStatus: lessonStatus ?? this.lessonStatus,
      note: note ?? this.note,
      courseSr: courseSr ?? this.courseSr,
      totalLessons: totalLessons ?? this.totalLessons,
      iconEmoji: iconEmoji ?? this.iconEmoji,
      colorThemeIndex: colorThemeIndex ?? this.colorThemeIndex,
    );
  }

  /// 統一顯示為 HH:mm
  String get displayTime {
    final List<String> parts = startTime.split(':');
    if (parts.length >= 2) {
      return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
    }
    return startTime;
  }

  /// 格式化時數（1.5 -> 1.5小時、2.0 -> 2小時）
  String get displayHours {
    if (hours <= 0) return '';
    if (hours == hours.roundToDouble()) {
      return '${hours.toInt()}小時';
    }
    return '${hours.toStringAsFixed(1)}小時';
  }
}
