import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/ScheduleLessonItem.dart';

class ParentSchedulePage extends StatefulWidget {
  /// 傳入目前選中學生資訊
  final String? csNo;
  final String? csNm;

  const ParentSchedulePage({
    super.key,
    this.csNo,
    this.csNm,
  });

  @override
  State<ParentSchedulePage> createState() => _ParentSchedulePageState();
}

class _ScheduleCardTheme {
  final Color bg;
  final Color? border;
  final Color text;
  final Color? shadow;

  const _ScheduleCardTheme({
    required this.bg,
    this.border,
    required this.text,
    this.shadow,
  });
}

class _ParentSchedulePageState extends State<ParentSchedulePage> {
  static const List<String> _weekdayLabels = <String>[
    '週一',
    '週二',
    '週三',
    '週四',
    '週五',
  ];

  /// 卡片配色主題（依設計圖順序：白藍框、淺橘、淺綠、淺黃）
  static const List<_ScheduleCardTheme> _cardThemes = <_ScheduleCardTheme>[
    _ScheduleCardTheme(
      bg: Color(0xFFFFFFFF),
      border: Color(0xFFE3ECFA),
      text: Color(0xFF194373),
      shadow: Color(0x144E73F8),
    ),
    _ScheduleCardTheme(
      bg: Color(0xFFFFF0E5),
      text: Color(0xFF8A4513),
    ),
    _ScheduleCardTheme(
      bg: Color(0xFFEEFBF0),
      text: Color(0xFF1A7F44),
    ),
    _ScheduleCardTheme(
      bg: Color(0xFFFFF7E2),
      text: Color(0xFF8A4513),
    ),
  ];

  late int _selectedDayIndex; // 0 = 週一 ~ 4 = 週五
  late DateTime _weekMonday;
  bool _isLoadingChildren = false;
  bool _isLoading = false;
  String? _errorMsg;

  /// 家長名下小朋友清單與目前選中小朋友編號
  List<ScheduleChildOption> _children = <ScheduleChildOption>[];
  String? _selectedCsNo;

  /// key: 0~4 對應 週一~週五
  Map<int, List<ScheduleLessonItem>> _weeklySchedule =
  <int, List<ScheduleLessonItem>>{
    0: <ScheduleLessonItem>[],
    1: <ScheduleLessonItem>[],
    2: <ScheduleLessonItem>[],
    3: <ScheduleLessonItem>[],
    4: <ScheduleLessonItem>[],
  };

  @override
  void initState() {
    super.initState();
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    _weekMonday = today.subtract(Duration(days: today.weekday - 1));
    _selectedDayIndex =
    (now.weekday >= 1 && now.weekday <= 5) ? now.weekday - 1 : 0;

    final String initialCsNo = (widget.csNo ?? '').trim();
    if (initialCsNo.isNotEmpty) {
      _selectedCsNo = initialCsNo;
    }

    _initLoad();
  }

  @override
  void didUpdateWidget(covariant ParentSchedulePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final String nextCsNo = (widget.csNo ?? '').trim();
    if (oldWidget.csNo != widget.csNo && nextCsNo.isNotEmpty) {
      _selectedCsNo = nextCsNo;
      _fetchScheduleData();
    }
  }

  ScheduleChildOption? get _selectedChild {
    final String target = (_selectedCsNo ?? '').trim();
    if (target.isEmpty) return null;
    for (final ScheduleChildOption child in _children) {
      if (child.csNo == target) return child;
    }
    return null;
  }

  String get _currentDisplayChildName {
    final ScheduleChildOption? selected = _selectedChild;
    if (selected != null && selected.csNm.isNotEmpty) {
      return selected.csNm;
    }
    return (widget.csNm ?? '').trim();
  }

  /// 初始化：先取得小朋友清單，再載入對應課表
  Future<void> _initLoad() async {
    await _fetchChildren();
    await _fetchScheduleData();
  }

  /// 下拉重新整理：若尚未載入小朋友清單則一併重試
  Future<void> _onRefresh() async {
    if (_children.isEmpty) {
      await _fetchChildren();
    }
    await _fetchScheduleData();
  }

  /// 呼叫 2-II 取得家長名下小朋友列表 (GET /api/tutoring/students)
  Future<void> _fetchChildren() async {
    if (mounted) {
      setState(() {
        _isLoadingChildren = true;
      });
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String userNo = prefs.getString('user_no') ?? '';
      final String xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final String roleCode = prefs.getString('role_code') ?? 'P';

      final res = await AuthService.getStudents(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      final List<ScheduleChildOption> parsed = <ScheduleChildOption>[];
      final Set<String> seenCsNos = <String>{};

      if (res.success && res.data != null) {
        for (final item in res.data!.items) {
          final String csNo = item.csNo.trim();
          if (csNo.isEmpty || seenCsNos.contains(csNo)) continue;
          seenCsNos.add(csNo);
          parsed.add(
            ScheduleChildOption(
              csNo: csNo,
              csNm: item.csNm.trim(),
              classNm: item.classNm.trim(),
              courseNos: List<String>.from(item.courseNos),
            ),
          );
        }
      }

      // 若 API 尚未回傳名單但外部有傳入指定小朋友，作為備援選項
      if (parsed.isEmpty && (widget.csNo ?? '').trim().isNotEmpty) {
        parsed.add(
          ScheduleChildOption(
            csNo: widget.csNo!.trim(),
            csNm: (widget.csNm ?? '').trim().isNotEmpty
                ? widget.csNm!.trim()
                : widget.csNo!.trim(),
          ),
        );
      }

      String? nextSelected = _selectedCsNo;
      if (parsed.isNotEmpty) {
        final bool exists = nextSelected != null &&
            parsed.any((ScheduleChildOption c) => c.csNo == nextSelected);
        if (!exists) {
          nextSelected = parsed.first.csNo;
        }
      } else {
        nextSelected = null;
      }

      setState(() {
        _children = parsed;
        _selectedCsNo = nextSelected;
        _isLoadingChildren = false;
      });
    } catch (e) {
      debugPrint('[ParentSchedule] 取得小朋友清單異常: $e');
      if (!mounted) return;
      setState(() {
        _isLoadingChildren = false;
      });
    }
  }

  /// 格式化日期 yyyy-MM-dd
  String _formatYmd(DateTime dt) {
    final String y = dt.year.toString().padLeft(4, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// 依課程名稱對應預設 Emoji 圖示
  String _resolveCourseEmoji(String courseNm) {
    final String name = courseNm.toLowerCase();
    if (name.contains('英') ||
        name.contains('美語') ||
        name.contains('english') ||
        name.contains('lm')) {
      return '🔤';
    }
    if (name.contains('數') || name.contains('math')) {
      return '🔢';
    }
    if (name.contains('國') || name.contains('閱讀')) {
      return '📖';
    }
    if (name.contains('作文') || name.contains('寫作')) {
      return '✍️';
    }
    if (name.contains('自然') ||
        name.contains('科學') ||
        name.contains('理化') ||
        name.contains('生物')) {
      return '🔬';
    }
    if (name.contains('課輔') || name.contains('安親') || name.contains('自習')) {
      return '📝';
    }
    if (name.contains('美勞') ||
        name.contains('美術') ||
        name.contains('繪畫') ||
        name.contains('創作') ||
        name.contains('暑期')) {
      return '🎨';
    }
    if (name.contains('桌遊') || name.contains('益智') || name.contains('邏輯')) {
      return '🧩';
    }
    if (name.contains('音樂') || name.contains('鋼琴')) {
      return '🎵';
    }
    if (name.contains('程式') || name.contains('電腦')) {
      return '💻';
    }
    if (name.contains('社會') || name.contains('歷史') || name.contains('地理')) {
      return '🌍';
    }
    return '📘';
  }

  /// 呼叫 3-I 讀取本週（週一～週五）課表 (GET /api/tutoring/courses)
  Future<void> _fetchScheduleData() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMsg = null;
      });
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String userNo = prefs.getString('user_no') ?? '';
      final String xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final String roleCode = prefs.getString('role_code') ?? 'P';

      final DateTime now = DateTime.now();
      final DateTime today = DateTime(now.year, now.month, now.day);
      final DateTime monday = today.subtract(Duration(days: today.weekday - 1));
      final DateTime friday = monday.add(const Duration(days: 4));

      final String todayStr = _formatYmd(today);
      final String startDateStr = _formatYmd(monday);
      final String endDateStr = _formatYmd(friday);

      final String? requestCsNo =
      (_selectedCsNo != null && _selectedCsNo!.isNotEmpty)
          ? _selectedCsNo
          : widget.csNo;

      final res = await AuthService.getCourses(
        startDate: startDateStr,
        endDate: endDateStr,
        asOfDate: todayStr,
        csNo: requestCsNo,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      if (res.success && res.data != null) {
        final Map<int, List<ScheduleLessonItem>> rawGrouped =
        <int, List<ScheduleLessonItem>>{
          0: <ScheduleLessonItem>[],
          1: <ScheduleLessonItem>[],
          2: <ScheduleLessonItem>[],
          3: <ScheduleLessonItem>[],
          4: <ScheduleLessonItem>[],
        };

        // 若選中學生有回傳 courseNos，同步於前端過濾，避免多子女混顯課程
        final ScheduleChildOption? selectedChild = _selectedChild;
        final Set<String> allowedCourseNos =
        (selectedChild != null && selectedChild.courseNos.isNotEmpty)
            ? selectedChild.courseNos.map((String e) => e.trim()).toSet()
            : <String>{};

        for (final course in res.data!.courses) {
          final String courseNo = course.courseNo.trim();
          if (allowedCourseNos.isNotEmpty &&
              !allowedCourseNos.contains(courseNo)) {
            continue;
          }

          final String courseNm = course.courseNm.trim();
          final String depmNm = course.depmNm.trim();
          final String classroom = course.classroom.trim();
          final String fallbackTime = course.startTime.trim();
          final double fallbackHours = course.hours.toDouble();
          final int totalLessons = course.progress?.totalLessons ?? 0;

          for (final lesson in course.lessons) {
            final String dateStr = lesson.courseDate.trim();
            final DateTime? parsedDate = DateTime.tryParse(dateStr);
            if (parsedDate == null) continue;

            final int weekday = parsedDate.weekday; // 1=週一 ... 5=週五
            if (weekday < 1 || weekday > 5) continue;

            final String rawStartTime = lesson.startTime.trim().isNotEmpty
                ? lesson.startTime.trim()
                : fallbackTime;
            final double lessonHours =
            lesson.hours > 0 ? lesson.hours.toDouble() : fallbackHours;

            rawGrouped[weekday - 1]!.add(
              ScheduleLessonItem(
                periodLabel: '',
                courseNo: courseNo,
                courseName: courseNm,
                startTime: rawStartTime,
                hours: lessonHours,
                depmNm: depmNm,
                classroom: classroom,
                lessonStatus: lesson.status.trim(),
                note: lesson.note.trim(),
                courseSr: lesson.courseSr,
                totalLessons: totalLessons,
                iconEmoji: _resolveCourseEmoji(courseNm),
              ),
            );
          }
        }

        // 每日課表依上課時間由早到晚排序，並編號第1節、第2節...與套用卡片色系
        final Map<int, List<ScheduleLessonItem>> finalized =
        <int, List<ScheduleLessonItem>>{};
        for (int dayIdx = 0; dayIdx < 5; dayIdx++) {
          final List<ScheduleLessonItem> list = rawGrouped[dayIdx]!;
          list.sort((ScheduleLessonItem a, ScheduleLessonItem b) {
            final int timeCmp = a.displayTime.compareTo(b.displayTime);
            if (timeCmp != 0) return timeCmp;
            return a.courseNo.compareTo(b.courseNo);
          });

          final List<ScheduleLessonItem> numbered = <ScheduleLessonItem>[];
          for (int i = 0; i < list.length; i++) {
            numbered.add(
              list[i].copyWith(
                periodLabel: '第${i + 1}節',
                colorThemeIndex: i % _cardThemes.length,
              ),
            );
          }
          finalized[dayIdx] = numbered;
        }

        setState(() {
          _weekMonday = monday;
          _weeklySchedule = finalized;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMsg = res.msg.isNotEmpty ? res.msg : '課表載入失敗，請稍後再試';
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('[ParentSchedule] 取得本週課表異常: $e');
      if (!mounted) return;
      setState(() {
        _errorMsg = '課表載入失敗，請檢查網路連線';
        _isLoading = false;
      });
    }
  }

  /// 取得選定星期的日期字串（MM/dd）
  String _selectedDayDateText() {
    final DateTime targetDate =
    _weekMonday.add(Duration(days: _selectedDayIndex));
    final String m = targetDate.month.toString().padLeft(2, '0');
    final String d = targetDate.day.toString().padLeft(2, '0');
    return '$m/$d';
  }

  @override
  Widget build(BuildContext context) {
    final String currentDayLabel = _weekdayLabels[_selectedDayIndex];
    final List<ScheduleLessonItem> currentLessons =
        _weeklySchedule[_selectedDayIndex] ?? const <ScheduleLessonItem>[];

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: const TextScaler.linear(1.0),
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFFFBFBFD),
        body: SafeArea(
          child: Column(
            children: <Widget>[
              _buildTopBar(),
              _buildChildDropdownSection(),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                  onRefresh: _onRefresh,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.symmetric(horizontal: 16.w),
                    child: Column(
                      children: <Widget>[
                        SizedBox(height: 14.h),
                        _buildWeekdayTabs(),
                        SizedBox(height: 22.h),
                        _buildSelectedDayHeader(currentDayLabel),
                        SizedBox(height: 18.h),
                        if (_errorMsg != null)
                          _buildErrorCard()
                        else if (currentLessons.isEmpty)
                          _buildEmptyCard()
                        else
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: currentLessons.length,
                            separatorBuilder: (_, __) =>
                                SizedBox(height: 12.h),
                            itemBuilder:
                                (BuildContext context, int index) {
                              return _buildLessonCard(
                                currentLessons[index],
                                index,
                              );
                            },
                          ),
                        SizedBox(height: 28.h),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 頂部淺棕灰標題列（📅 本週課程表）
  Widget _buildTopBar() {
    final String displayChildNm = _currentDisplayChildName;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 12.h),
      decoration: const BoxDecoration(
        color: Color(0xFFEAE2DD),
        border: Border(
          bottom: BorderSide(color: Color(0xFFD6CBC4), width: 1),
        ),
      ),
      child: Row(
        children: <Widget>[
          GestureDetector(
            onTap: () => Navigator.pop(context),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
              child: Icon(
                Icons.chevron_left,
                size: 24.sp,
                color: const Color(0xFF834513),
              ),
            ),
          ),
          SizedBox(width: 2.w),
          Text('📅', style: TextStyle(fontSize: 18.sp)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              displayChildNm.isNotEmpty
                  ? '本週課程表 · $displayChildNm'
                  : '本週課程表',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF834513),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 上方小朋友下拉選單區塊
  Widget _buildChildDropdownSection() {
    final String? validSelectedValue = (_selectedCsNo != null &&
        _children.any((ScheduleChildOption c) => c.csNo == _selectedCsNo))
        ? _selectedCsNo
        : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 2.h),
      child: Container(
        height: 46.h,
        padding: EdgeInsets.symmetric(horizontal: 14.w),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: const Color(0xFFE3DDD5), width: 1.2),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: const Color(0xFF834513).withOpacity(0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: _isLoadingChildren && _children.isEmpty
            ? Row(
          children: <Widget>[
            SizedBox(
              width: 16.w,
              height: 16.w,
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFF834513),
              ),
            ),
            SizedBox(width: 10.w),
            Text(
              '載入小朋友名單中…',
              style: TextStyle(
                fontSize: 13.sp,
                color: const Color(0xFFA09A91),
              ),
            ),
          ],
        )
            : _children.isEmpty
            ? Row(
          children: <Widget>[
            Icon(
              Icons.child_care_rounded,
              size: 20.sp,
              color: const Color(0xFFA09A91),
            ),
            SizedBox(width: 8.w),
            Text(
              '尚無小朋友資料',
              style: TextStyle(
                fontSize: 14.sp,
                color: const Color(0xFFA09A91),
              ),
            ),
          ],
        )
            : DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: validSelectedValue,
            isExpanded: true,
            dropdownColor: Colors.white,
            borderRadius: BorderRadius.circular(14.r),
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 22.sp,
              color: const Color(0xFF834513),
            ),
            hint: Text(
              '請選擇小朋友',
              style: TextStyle(
                fontSize: 14.sp,
                color: const Color(0xFFA09A91),
              ),
            ),
            items: _children.map((ScheduleChildOption child) {
              return DropdownMenuItem<String>(
                value: child.csNo,
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 26.w,
                      height: 26.w,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF3EFE8),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        child.avatarText,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF834513),
                        ),
                      ),
                    ),
                    SizedBox(width: 10.w),
                    Expanded(
                      child: Text(
                        child.csNm,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF3E2723),
                        ),
                      ),
                    ),
                    if (child.classNm.isNotEmpty) ...[
                      SizedBox(width: 6.w),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 8.w,
                          vertical: 2.h,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F3EE),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        child: Text(
                          child.classNm,
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF834513),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
            onChanged: (String? newCsNo) {
              if (newCsNo == null || newCsNo == _selectedCsNo) return;
              setState(() {
                _selectedCsNo = newCsNo;
              });
              _fetchScheduleData();
            },
          ),
        ),
      ),
    );
  }

  /// 週一～週五切換膠囊列
  Widget _buildWeekdayTabs() {
    return Row(
      children: List<Widget>.generate(_weekdayLabels.length, (int index) {
        final bool isSelected = _selectedDayIndex == index;

        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: index == _weekdayLabels.length - 1 ? 0 : 8.w,
            ),
            child: GestureDetector(
              onTap: () {
                if (_selectedDayIndex == index) return;
                setState(() => _selectedDayIndex = index);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 36.h,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF834513)
                      : const Color(0xFFF3EFE8),
                  borderRadius: BorderRadius.circular(18.r),
                  boxShadow: isSelected
                      ? <BoxShadow>[
                    BoxShadow(
                      color: const Color(0xFF834513).withOpacity(0.24),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                      : null,
                ),
                child: Text(
                  _weekdayLabels[index],
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color:
                    isSelected ? Colors.white : const Color(0xFFA09A91),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  /// 置中當日標題（例如：週二 課程表 · 12/22）
  Widget _buildSelectedDayHeader(String dayLabel) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        Text(
          dayLabel,
          style: TextStyle(
            fontSize: 22.sp,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF834513),
          ),
        ),
        SizedBox(width: 8.w),
        Text(
          '課程表 · ${_selectedDayDateText()}',
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w500,
            color: const Color(0xFFA5A5A5),
          ),
        ),
      ],
    );
  }

  /// 單節課程卡片
  Widget _buildLessonCard(ScheduleLessonItem item, int index) {
    final bool isCancelled = item.lessonStatus == '已取消';
    final _ScheduleCardTheme theme =
    _cardThemes[item.colorThemeIndex % _cardThemes.length];
    final Color bgColor = isCancelled ? const Color(0xFFF4F5F7) : theme.bg;
    final Color? borderColor =
    isCancelled ? const Color(0xFFE2E4E9) : theme.border;
    final Color titleColor =
    isCancelled ? const Color(0xFF9E9E9E) : theme.text;
    final Color? shadowColor = isCancelled ? null : theme.shadow;

    final List<String> subParts = <String>[
      if (item.depmNm.isNotEmpty) item.depmNm,
      if (item.classroom.isNotEmpty) item.classroom,
      if (item.displayHours.isNotEmpty) item.displayHours,
    ];
    final String subtitle = subParts.join(' · ');

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18.r),
        border: borderColor != null
            ? Border.all(color: borderColor, width: 1.2)
            : null,
        boxShadow: shadowColor != null
            ? <BoxShadow>[
          BoxShadow(
            color: shadowColor,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ]
            : null,
      ),
      child: Row(
        children: <Widget>[
          SizedBox(
            width: 58.w,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (item.displayTime.isNotEmpty)
                  Text(
                    item.displayTime,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w800,
                      color: isCancelled
                          ? const Color(0xFF9E9E9E)
                          : const Color(0xFF834513),
                    ),
                  ),
                SizedBox(height: 2.h),
                Text(
                  item.periodLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w600,
                    color: isCancelled
                        ? const Color(0xFFB0B3BC)
                        : const Color(0xFFA0856E),
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 1,
            height: 32.h,
            margin: EdgeInsets.symmetric(horizontal: 12.w),
            color: const Color(0xFFE3DDD5),
          ),
          Text(
            item.iconEmoji,
            style: TextStyle(fontSize: 22.sp),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  item.courseName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                    decoration: isCancelled
                        ? TextDecoration.lineThrough
                        : TextDecoration.none,
                  ),
                ),
                if (subtitle.isNotEmpty) ...[
                  SizedBox(height: 3.h),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: const Color(0xFF8C8C8C),
                    ),
                  ),
                ],
                if (item.note.isNotEmpty) ...[
                  SizedBox(height: 2.h),
                  Text(
                    '備註：${item.note}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: const Color(0xFFD48806),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (item.lessonStatus.isNotEmpty) ...[
            SizedBox(width: 8.w),
            _buildStatusBadge(item.lessonStatus),
          ],
        ],
      ),
    );
  }

  /// 單堂課狀態標籤（待上課 / 已完成 / 已取消）
  Widget _buildStatusBadge(String status) {
    Color bgColor;
    Color textColor;
    switch (status) {
      case '已完成':
        bgColor = const Color(0xFFE6F7EE);
        textColor = const Color(0xFF0A8F55);
        break;
      case '已取消':
        bgColor = const Color(0xFFECEEF2);
        textColor = const Color(0xFF8C92A4);
        break;
      case '待上課':
      default:
        bgColor = const Color(0xFFFFF4DF);
        textColor = const Color(0xFFD48806);
        break;
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Text(
        status,
        style: TextStyle(
          fontSize: 11.sp,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildErrorCard() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 32.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: const Color(0xFFEDEAE5)),
      ),
      child: Column(
        children: <Widget>[
          Text(
            _errorMsg ?? '課表載入失敗',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.sp,
              color: const Color(0xFF8C8C8C),
            ),
          ),
          SizedBox(height: 12.h),
          TextButton(
            onPressed: _fetchScheduleData,
            child: Text(
              '重新載入',
              style: TextStyle(
                fontSize: 14.sp,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF834513),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 40.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: const Color(0xFFEDEAE5)),
      ),
      child: Center(
        child: Text(
          '本日無排定課程',
          style: TextStyle(
            fontSize: 14.sp,
            color: const Color(0xFF9E9E9E),
          ),
        ),
      ),
    );
  }
}
