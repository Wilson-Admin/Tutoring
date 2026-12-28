import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../共用函式/CurvedNavigationBar/curved_navigation_bar.dart';
import '../共用函式/fcm_prompt_dialog.dart';
import 'teacher_attendance_page.dart';
import 'teacher_contact_interaction_page.dart';
import 'teacher_daily_page.dart';
import 'teacher_notification_page.dart';
import 'teacher_pickup_page.dart';
import 'teacher_settings_page.dart';

class TeacherHomePage extends StatefulWidget {
  final String userName;

  const TeacherHomePage({super.key, required this.userName});

  @override
  State<TeacherHomePage> createState() => _TeacherHomePageState();
}

class _TeacherHomePageState extends State<TeacherHomePage> {
  int _currentIndex = 0; // 預設選中 0: 首頁
  int _unreadChatTotal = 0; // 儲存聯絡互動未讀總數
  String _roleCode = ''; // 儲存使用者角色代碼 (T: 老師)

  late String _userName;

  // ── 週一～週五課表狀態 ──
  late int _selectedWeekday; // 1=週一 ... 5=週五
  late DateTime _weekMonday;
  bool _isLoadingCourses = false;
  String? _courseErrorMsg;
  int _todayLessonCount = 0;
  Map<int, List<_ScheduleLessonItem>> _weeklyLessons = {
    1: [],
    2: [],
    3: [],
    4: [],
    5: [],
  };

  @override
  void initState() {
    super.initState();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _weekMonday = today.subtract(Duration(days: today.weekday - 1));
    // 若為週六、週日預設停在週一，週一～週五預設選中今天
    _selectedWeekday = (now.weekday >= 1 && now.weekday <= 5) ? now.weekday : 1;

    _userName = widget.userName;
    if (AuthService.userNameNotifier.value.isEmpty) {
      AuthService.userNameNotifier.value = widget.userName;
    }
    AuthService.userNameNotifier.addListener(_onUserNameChanged);
    _syncUserNameFromPrefs();

    _fetchChatUnreadTotal();
    _fetchWeeklyCourses();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndPromptFcm();
    });
  }

  @override
  void dispose() {
    AuthService.userNameNotifier.removeListener(_onUserNameChanged);
    super.dispose();
  }

  /// 檢查 FCM 是否為空；為空時顯示老師端通知設定視窗
  Future<void> _checkAndPromptFcm() async {
    await FcmPromptDialog.checkAndShow(
      context: context,
      isParent: false,
      defaultRoleCode: 'T',
    );
  }

  void _onUserNameChanged() {
    final latestName = AuthService.userNameNotifier.value.trim();
    if (mounted && latestName.isNotEmpty && latestName != _userName) {
      setState(() {
        _userName = latestName;
      });
    }
  }

  Future<void> _syncUserNameFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final savedName =
    (prefs.getString('user_nm') ?? prefs.getString('userNm') ?? '').trim();
    if (mounted && savedName.isNotEmpty && savedName != _userName) {
      setState(() {
        _userName = savedName;
      });
      if (AuthService.userNameNotifier.value != savedName) {
        AuthService.userNameNotifier.value = savedName;
      }
    }
  }

  /// 格式化日期 yyyy-MM-dd
  String _formatYmd(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  /// 依點選的星期組合標題文字（例如：今日課表 · 12/21、週三課表 · 12/23）
  String _buildScheduleTitle() {
    const weekdayLabels = {
      1: '週一',
      2: '週二',
      3: '週三',
      4: '週四',
      5: '週五',
    };
    final targetDate = _weekMonday.add(Duration(days: _selectedWeekday - 1));
    final now = DateTime.now();
    final isToday = targetDate.year == now.year &&
        targetDate.month == now.month &&
        targetDate.day == now.day;
    final md =
        '${targetDate.month.toString().padLeft(2, '0')}/${targetDate.day.toString().padLeft(2, '0')}';
    final prefix = isToday ? '今日課表' : '${weekdayLabels[_selectedWeekday]}課表';
    return '$prefix · $md';
  }

  /// 呼叫聊天室 API 取得未讀訊息總數
  Future<void> _fetchChatUnreadTotal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'T';

      if (mounted && _roleCode != roleCode) {
        setState(() {
          _roleCode = roleCode;
        });
      }

      final res = await AuthService.getChats(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (mounted && res.success && res.data != null) {
        setState(() {
          _unreadChatTotal = res.data!.unreadTotal;
        });
      }
    } catch (e) {
      debugPrint('[TeacherHome] 取得聯絡互動未讀數量異常: $e');
    }
  }

  /// 呼叫 3-I 讀取本週（週一～週五）老師課表 (GET /api/tutoring/courses)
  Future<void> _fetchWeeklyCourses() async {
    if (mounted) {
      setState(() {
        _isLoadingCourses = true;
        _courseErrorMsg = null;
      });
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'T';

      if (mounted && _roleCode != roleCode) {
        setState(() {
          _roleCode = roleCode;
        });
      }

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final monday = today.subtract(Duration(days: today.weekday - 1));
      final friday = monday.add(const Duration(days: 4));

      final todayStr = _formatYmd(today);
      final startDateStr = _formatYmd(monday);
      final endDateStr = _formatYmd(friday);

      final res = await AuthService.getCourses(
        startDate: startDateStr,
        endDate: endDateStr,
        asOfDate: todayStr,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      if (res.success && res.data != null) {
        final Map<int, List<_ScheduleLessonItem>> grouped = {
          1: [],
          2: [],
          3: [],
          4: [],
          5: [],
        };
        int todayCount = 0;

        for (final course in res.data!.courses) {
          final courseNo = course.courseNo;
          final courseNm = course.courseNm;
          final depmNo = course.depmNo;
          final depmNm = course.depmNm;
          final classroom = course.classroom;
          final studentCount = course.studentCount;
          final fallbackTime = course.startTime;
          final fallbackHours = course.hours.toDouble();

          // 課程進度欄位 (progress.status: 未開始 / 進行中 / 已完成)
          final progress = course.progress;
          final progressStatus = (progress?.status ?? '').trim();
          final totalLessons = progress?.totalLessons ?? 0;
          final completedLessons = progress?.completedLessons ?? 0;
          final remainingLessons = progress?.remainingLessons ?? 0;

          for (final lesson in course.lessons) {
            final dateStr = lesson.courseDate.trim();
            final parsedDate = DateTime.tryParse(dateStr);
            if (parsedDate == null) continue;

            final weekday = parsedDate.weekday;
            if (weekday < 1 || weekday > 5) continue;

            final rawStartTime = lesson.startTime.trim().isNotEmpty
                ? lesson.startTime.trim()
                : fallbackTime.trim();
            final lessonHours =
            lesson.hours > 0 ? lesson.hours.toDouble() : fallbackHours;
            // 單堂課狀態 (lessons.status: 待上課 / 已完成 / 已取消)
            final lessonStatus = lesson.status.trim();

            grouped[weekday]!.add(
              _ScheduleLessonItem(
                courseNo: courseNo,
                courseNm: courseNm,
                depmNo: depmNo,
                depmNm: depmNm,
                classroom: classroom,
                studentCount: studentCount,
                progressStatus: progressStatus,
                totalLessons: totalLessons,
                completedLessons: completedLessons,
                remainingLessons: remainingLessons,
                courseSr: lesson.courseSr,
                courseDate: dateStr,
                startTime: rawStartTime,
                hours: lessonHours,
                lessonStatus: lessonStatus,
                note: lesson.note.trim(),
              ),
            );

            if (dateStr == todayStr && lessonStatus != '已取消') {
              todayCount++;
            }
          }
        }

        // 每日課表依上課時間由早到晚排序
        for (final list in grouped.values) {
          list.sort((a, b) => a.displayTime.compareTo(b.displayTime));
        }

        setState(() {
          _weekMonday = monday;
          _weeklyLessons = grouped;
          _todayLessonCount = todayCount;
          _isLoadingCourses = false;
        });
      } else {
        setState(() {
          _courseErrorMsg =
          res.msg.isNotEmpty ? res.msg : '課表載入失敗，請稍後再試';
          _isLoadingCourses = false;
        });
      }
    } catch (e) {
      debugPrint('[TeacherHome] 取得本週課表異常: $e');
      if (!mounted) return;
      setState(() {
        _courseErrorMsg = '課表載入失敗，請檢查網路連線';
        _isLoadingCourses = false;
      });
    }
  }

  /// 下拉重新整理首頁資料
  Future<void> _onRefreshHome() async {
    await Future.wait([
      _fetchWeeklyCourses(),
      _fetchChatUnreadTotal(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    // 將未讀總數轉為文字
    final chatBadgeText = _unreadChatTotal > 0
        ? (_unreadChatTotal > 99 ? '99+' : _unreadChatTotal.toString())
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: const Color(0xFFF9FAFC),
        resizeToAvoidBottomInset: false, // 鍵盤彈出時不改變 Scaffold 尺寸

        // 使用 CurvedNavigationBar 作為底部導航列
        bottomNavigationBar: CurvedNavigationBar(
          index: _currentIndex,
          height: 65.0,
          backgroundColor: const Color(0xFFF9FAFC),
          color: const Color(0xFF1B2B48),
          buttonBackgroundColor: const Color(0xFF81D4FA),
          animationCurve: Curves.fastOutSlowIn,
          animationDuration: const Duration(milliseconds: 350),
          onTap: (index) {
            setState(() {
              _currentIndex = index; // 點選切換畫面
            });
          },
          items: [
            _buildBadgeIcon('assets/webp/8.webp', null, 0),
            _buildBadgeIcon('assets/webp/7.webp', '3', 1),
            _buildBadgeIcon('assets/webp/6.webp', null, 2),
            _buildBadgeIcon('assets/webp/5.webp', chatBadgeText, 3),
            _buildBadgeIcon('assets/webp/4.webp', null, 4),
          ],
        ),

        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _currentIndex,
            children: [
              _buildHomeDashboard(),
              const TeacherNotificationPage(),
              TeacherDailyPage(
                isActive: _currentIndex == 2,
              ),
              TeacherContactInteractionPage(
                onUnreadChanged: (total) {
                  setState(() {
                    _unreadChatTotal = total;
                  });
                },
              ),
              Container(),
            ],
          ),
        ),
      ),
    );
  }

  /// 處理圖標與未讀紅點 (配合 CurvedNavigationBar 使用)
  Widget _buildBadgeIcon(dynamic iconOrAsset, String? badge, int itemIndex) {
    final bool isActive = _currentIndex == itemIndex;
    final Color iconColor = isActive ? Colors.white : const Color(0xFF81D4FA);

    Widget iconWidget;
    if (iconOrAsset is IconData) {
      iconWidget = Icon(
        iconOrAsset,
        size: 22.sp,
        color: iconColor,
      );
    } else if (iconOrAsset is String) {
      iconWidget = Image.asset(
        iconOrAsset,
        width: 22.sp,
        height: 22.sp,
        color: iconColor,
        fit: BoxFit.contain,
      );
    } else {
      iconWidget = Icon(Icons.error, size: 22.sp, color: iconColor);
    }

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        iconWidget,
        if (badge != null)
          Positioned(
            right: -6.w,
            top: -6.h,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 2.h),
              decoration: BoxDecoration(
                color: const Color(0xFFFF4D4F),
                borderRadius: BorderRadius.circular(10.r),
              ),
              constraints: BoxConstraints(minWidth: 16.w, minHeight: 16.w),
              child: Text(
                badge,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 10.sp,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
      ],
    );
  }

  // ==========================================
  // Dashboard 內部 UI（固定上下版面，中間課表獨立捲動）
  // ==========================================

  Widget _buildHomeDashboard() {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: 16.h),
          // ── 頂部固定：問候與設定 ──
          Row(
            children: [
              Text(
                '$_userName，早安',
                style: TextStyle(
                  fontSize: 22.sp,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFF1E1E1E),
                ),
              ),
              Expanded(child: Container()),
              GestureDetector(
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const TeacherSettingsPage(),
                    ),
                  );
                  await _syncUserNameFromPrefs();
                },
                child: Icon(Icons.settings, size: 26.w),
              ),
            ],
          ),
          //SizedBox(height: 14.h),
          // ── 頂部固定：統計指標（今日到校、未讀通知暫缺對應 API，先維持原顯示）──
          /*
          Row(
            children: [
              _buildStatBox(
                count: '$_todayLessonCount',
                label: '今日課堂',
                bgColor: const Color(0xFFEBEBFF),
                accentColor: const Color(0xFF5352ED),
              ),
              SizedBox(width: 8.w),
              _buildStatBox(
                count: '28',
                label: '今日到校',
                bgColor: const Color(0xFFD8F6E8),
                accentColor: const Color(0xFF00BA88),
              ),
              SizedBox(width: 8.w),
              _buildStatBox(
                count: '5',
                label: '未讀通知',
                bgColor: const Color(0xFFFFE6E7),
                accentColor: const Color(0xFFFF4D4F),
              ),
            ],
          ),

           */
          SizedBox(height: 20.h),
          // ── 頂部固定：課表標題與星期切換 ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  _buildScheduleTitle(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1E1E1E),
                  ),
                ),
              ),
              Row(
                children: [
                  _buildDayCircle('一', 1),
                  _buildDayCircle('二', 2),
                  _buildDayCircle('三', 3),
                  _buildDayCircle('四', 4),
                  _buildDayCircle('五', 5),
                ],
              ),
            ],
          ),
          SizedBox(height: 12.h),

          // ── 中間區域：Expanded + ListView 獨立捲動 ──
          Expanded(
            child: RefreshIndicator(
              onRefresh: _onRefreshHome,
              child: _buildCourseScheduleListView(),
            ),
          ),

          SizedBox(height: 16.h),
          // ── 底部固定：快速功能 ──
          Text(
            '快速功能',
            style: TextStyle(
              fontSize: 16.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1E1E1E),
            ),
          ),
          SizedBox(height: 12.h),
          Row(
            mainAxisAlignment: MainAxisAlignment.start,
            children: [
              if (_roleCode == 'T') ...[
                _buildQuickAction(
                  '課程點名',
                  'assets/webp/12.webp',
                  const Color(0xFFE8F6FF),
                  const Color(0xFF1890FF),
                  onTap: () {
                    setState(() {
                      _currentIndex = 2;
                    });
                  },
                ),
                SizedBox(width: 10.w),
              ],
              _buildQuickAction(
                '接送通知',
                'assets/webp/13.webp',
                const Color(0xFFFFEEEE),
                const Color(0xFFFF4D4F),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const TeacherPickupPage(),
                    ),
                  );
                },
              ),
              SizedBox(width: 10.w),
              _buildQuickAction(
                '上下班打卡',
                'assets/webp/14.webp',
                const Color(0xFFFFF7E6),
                const Color(0xFFFA8C16),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) =>
                          TeacherAttendancePage(userName: _userName),
                    ),
                  );
                },
              ),
            ],
          ),
          SizedBox(height: 30.h),
        ],
      ),
    );
  }

  /// 中間獨立捲動的課表 ListView
  Widget _buildCourseScheduleListView() {
    const scrollPhysics = AlwaysScrollableScrollPhysics(
      parent: ClampingScrollPhysics(),
    );

    if (_isLoadingCourses) {
      return ListView(
        physics: scrollPhysics,
        padding: EdgeInsets.only(top: 2.h, bottom: 8.h),
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(vertical: 32.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16.r),
            ),
            child: const Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
          ),
        ],
      );
    }

    if (_courseErrorMsg != null) {
      return ListView(
        physics: scrollPhysics,
        padding: EdgeInsets.only(top: 2.h, bottom: 8.h),
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 20.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16.r),
            ),
            child: Column(
              children: [
                Text(
                  _courseErrorMsg!,
                  style: TextStyle(
                    fontSize: 13.sp,
                    color: const Color(0xFF7B8DB0),
                  ),
                ),
                SizedBox(height: 8.h),
                TextButton(
                  onPressed: _fetchWeeklyCourses,
                  child: Text(
                    '重新載入',
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF6C63FF),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final dayLessons = _weeklyLessons[_selectedWeekday] ?? const [];
    if (dayLessons.isEmpty) {
      return ListView(
        physics: scrollPhysics,
        padding: EdgeInsets.only(top: 2.h, bottom: 8.h),
        children: [
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(vertical: 28.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16.r),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.02),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: Text(
                '當日尚無排定課程',
                style: TextStyle(
                  fontSize: 13.sp,
                  color: const Color(0xFF9E9E9E),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: scrollPhysics,
      padding: EdgeInsets.only(top: 2.h, bottom: 8.h),
      itemCount: dayLessons.length,
      separatorBuilder: (_, __) => SizedBox(height: 10.h),
      itemBuilder: (context, index) {
        return _buildCourseCardFromLesson(dayLessons[index]);
      },
    );
  }

  /// 依單堂 lessons.status 與課程 progress.status 建立卡片
  Widget _buildCourseCardFromLesson(_ScheduleLessonItem item) {
    final subtitleParts = <String>[
      if (item.depmNm.trim().isNotEmpty) item.depmNm.trim(),
      if (item.classroom.trim().isNotEmpty) item.classroom.trim(),
      '${item.studentCount} 人',
      if (item.totalLessons > 0) '第 ${item.courseSr}/${item.totalLessons} 堂',
    ];
    final subtitle = subtitleParts.join(' · ');

    // 1. 若為今日且目前時間落在該堂課區間內，且單堂狀態為「待上課」→ 上課中（綠框強調）
    if (item.isInProgress) {
      return _buildTeacherCourseCard(
        time: item.displayTime,
        title: item.courseNm,
        subtitle: subtitle,
        note: item.note,
        progressStatus: item.progressStatus,
        timeBgColor: const Color(0xFFE3F7EE),
        timeColor: const Color(0xFF00A36C),
        isHighlight: true,
        trailingWidget: Container(
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
          decoration: BoxDecoration(
            color: const Color(0xFF00A86B),
            borderRadius: BorderRadius.circular(12.r),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.play_arrow, size: 12.sp, color: Colors.white),
              SizedBox(width: 2.w),
              Text(
                '上課中',
                style: TextStyle(
                  fontSize: 11.sp,
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // 2. 依 API lessons[].status（待上課 / 已完成 / 已取消）決定對應樣式與狀態標籤
    switch (item.lessonStatus) {
      case '已取消':
        return _buildTeacherCourseCard(
          time: item.displayTime,
          title: item.courseNm,
          subtitle: subtitle,
          note: item.note,
          progressStatus: item.progressStatus,
          timeBgColor: const Color(0xFFF2F3F5),
          timeColor: const Color(0xFF9E9E9E),
          isCancelled: true,
          trailingWidget: _buildLessonStatusTag(
            label: '已取消',
            bgColor: const Color(0xFFF2F3F5),
            textColor: const Color(0xFF9E9E9E),
            icon: Icons.cancel_outlined,
          ),
        );

      case '已完成':
        return _buildTeacherCourseCard(
          time: item.displayTime,
          title: item.courseNm,
          subtitle: subtitle,
          note: item.note,
          progressStatus: item.progressStatus,
          timeBgColor: const Color(0xFFF0F3FA),
          timeColor: const Color(0xFF7B8DB0),
          trailingWidget: _buildLessonStatusTag(
            label: '已完成',
            bgColor: const Color(0xFFE8F8F1),
            textColor: const Color(0xFF00BA88),
            icon: Icons.check_circle_outline,
          ),
        );

      case '待上課':
      default:
        final label =
        item.lessonStatus.isNotEmpty ? item.lessonStatus : '待上課';
        return _buildTeacherCourseCard(
          time: item.displayTime,
          title: item.courseNm,
          subtitle: subtitle,
          note: item.note,
          progressStatus: item.progressStatus,
          timeBgColor: const Color(0xFFFFF4DF),
          timeColor: const Color(0xFFF5A623),
          trailingWidget: _buildLessonStatusTag(
            label: label,
            bgColor: const Color(0xFFFFF4DF),
            textColor: const Color(0xFFF5A623),
            icon: Icons.schedule,
          ),
        );
    }
  }

  /// 課程進度狀態標籤 (progress.status：未開始 / 進行中 / 已完成)
  Widget _buildProgressStatusChip(String progressStatus) {
    if (progressStatus.isEmpty) return const SizedBox.shrink();

    Color bgColor;
    Color textColor;
    switch (progressStatus) {
      case '未開始':
        bgColor = const Color(0xFFF0EEFF);
        textColor = const Color(0xFF6C63FF);
        break;
      case '進行中':
        bgColor = const Color(0xFFE8F4FF);
        textColor = const Color(0xFF1890FF);
        break;
      case '已完成':
        bgColor = const Color(0xFFE8F8F1);
        textColor = const Color(0xFF00BA88);
        break;
      default:
        bgColor = const Color(0xFFF2F3F5);
        textColor = const Color(0xFF757575);
        break;
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6.r),
      ),
      child: Text(
        progressStatus,
        style: TextStyle(
          fontSize: 10.sp,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }

  /// 單堂課狀態標籤 (lessons.status：待上課 / 已完成 / 已取消)
  Widget _buildLessonStatusTag({
    required String label,
    required Color bgColor,
    required Color textColor,
    required IconData icon,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 9.w, vertical: 5.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.sp, color: textColor),
          SizedBox(width: 3.w),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.sp,
              color: textColor,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatBox({
    required String count,
    required String label,
    required Color bgColor,
    required Color accentColor,
  }) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 10.h),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(14.r),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.w900,
                color: accentColor,
              ),
            ),
            SizedBox(width: 4.w),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.sp,
                fontWeight: FontWeight.bold,
                color: accentColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDayCircle(String day, int weekday) {
    final bool isSelected = _selectedWeekday == weekday;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        if (_selectedWeekday != weekday) {
          setState(() {
            _selectedWeekday = weekday;
          });
        }
      },
      child: Container(
        margin: EdgeInsets.only(left: 4.w),
        width: 26.w,
        height: 26.w,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF6C63FF) : Colors.white,
          shape: BoxShape.circle,
          border:
          isSelected ? null : Border.all(color: const Color(0xFFE0E0E0)),
        ),
        child: Text(
          day,
          style: TextStyle(
            fontSize: 11.sp,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : const Color(0xFF9E9E9E),
          ),
        ),
      ),
    );
  }

  Widget _buildTeacherCourseCard({
    required String time,
    required String title,
    required String subtitle,
    required Color timeBgColor,
    required Color timeColor,
    required Widget trailingWidget,
    String progressStatus = '',
    String note = '',
    bool isHighlight = false,
    bool isCancelled = false,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: isHighlight
              ? Border.all(color: const Color(0xFF00B074), width: 1.5)
              : null,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
              decoration: BoxDecoration(
                color: timeBgColor,
                borderRadius: BorderRadius.circular(14.r),
              ),
              child: Text(
                time,
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                  color: timeColor,
                ),
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.bold,
                            color: isCancelled
                                ? const Color(0xFF9E9E9E)
                                : const Color(0xFF2C3E50),
                            decoration: isCancelled
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                          ),
                        ),
                      ),
                      if (progressStatus.isNotEmpty) ...[
                        SizedBox(width: 6.w),
                        _buildProgressStatusChip(progressStatus),
                      ],
                    ],
                  ),
                  SizedBox(height: 3.h),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: const Color(0xFF9E9E9E),
                    ),
                  ),
                  if (note.isNotEmpty) ...[
                    SizedBox(height: 2.h),
                    Text(
                      '備註：$note',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.sp,
                        color: const Color(0xFFF5A623),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: 8.w),
            trailingWidget,
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAction(
      String title,
      dynamic iconOrAsset,
      Color bgColor,
      Color? iconColor, {
        VoidCallback? onTap,
      }) {
    Widget iconWidget;
    if (iconOrAsset is IconData) {
      iconWidget = Icon(iconOrAsset, color: iconColor, size: 24.sp);
    } else if (iconOrAsset is String) {
      iconWidget = Image.asset(
        iconOrAsset,
        width: 24.sp,
        height: 24.sp,
        color: iconColor,
        fit: BoxFit.contain,
      );
    } else {
      iconWidget = Icon(Icons.error, color: iconColor, size: 24.sp);
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 70.w,
            height: 60.h,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(14.r),
            ),
            child: iconWidget,
          ),
          SizedBox(height: 6.h),
          Text(
            title,
            style: TextStyle(
              fontSize: 11.sp,
              color: const Color(0xFF424242),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// 單堂課表顯示用資料模型（對應 GET /api/tutoring/courses 回傳欄位）
class _ScheduleLessonItem {
  final String courseNo;
  final String courseNm;
  final String depmNo;
  final String depmNm;
  final String classroom;
  final int studentCount;
  final String progressStatus; // 未開始 / 進行中 / 已完成
  final int totalLessons;
  final int completedLessons;
  final int remainingLessons;
  final int courseSr;
  final String courseDate;
  final String startTime;
  final double hours;
  final String lessonStatus; // 待上課 / 已完成 / 已取消
  final String note;

  const _ScheduleLessonItem({
    required this.courseNo,
    required this.courseNm,
    required this.depmNo,
    required this.depmNm,
    required this.classroom,
    required this.studentCount,
    required this.progressStatus,
    required this.totalLessons,
    required this.completedLessons,
    required this.remainingLessons,
    required this.courseSr,
    required this.courseDate,
    required this.startTime,
    required this.hours,
    required this.lessonStatus,
    required this.note,
  });

  /// 統一顯示為 HH:mm
  String get displayTime {
    final parts = startTime.split(':');
    if (parts.length >= 2) {
      return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
    }
    return startTime;
  }

  /// 依 courseDate + startTime + hours 判斷目前是否上課中
  bool get isInProgress {
    if (lessonStatus != '待上課') return false;
    final date = DateTime.tryParse(courseDate);
    if (date == null) return false;

    final parts = startTime.split(':');
    if (parts.length < 2) return false;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return false;

    final durationMinutes = (hours * 60).round();
    if (durationMinutes <= 0) return false;

    final start = DateTime(date.year, date.month, date.day, h, m);
    final end = start.add(Duration(minutes: durationMinutes));
    final now = DateTime.now();
    return !now.isBefore(start) && now.isBefore(end);
  }
}
