import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../共用函式/fcm_prompt_dialog.dart';
import '../共用函式/notice_detail_page.dart';
import '../資料結構/ChatListResponse.dart';
import '../資料結構/CourseResponse.dart';
import '../資料結構/Structures.dart';
import '../資料結構/StudentListResponse.dart';
import 'parent_chat_page.dart';
import 'parent_daily_page.dart';
import 'parent_go_home_page.dart';
import 'parent_notification_page.dart';
import 'parent_payment_page.dart';
import 'parent_schedule_page.dart';
import 'parent_settings_page.dart';
import '../資料結構/NoticeResponse.dart';
import '../共用函式/CurvedNavigationBar/curved_navigation_bar.dart';

class ParentHomePage extends StatefulWidget {
  final String userName;

  const ParentHomePage({super.key, required this.userName});

  @override
  State<ParentHomePage> createState() => _ParentHomePageState();
}

class _ParentHomePageState extends State<ParentHomePage> {
  late String _userName;

  int _unreadDailyTotal = 0; // 聯絡簿未讀總數

  List<CourseDetailItem> _todayCourses = [];
  bool _isLoadingCourses = false;

  final List _courseTimeColors = [
    {'bg': const Color(0xFFF0F3FA), 'text': const Color(0xFF7B8DB0)},
    {'bg': const Color(0xFFE3F7EE), 'text': const Color(0xFF00A36C)},
    {'bg': const Color(0xFFFFF4DF), 'text': const Color(0xFFF5A623)},
    {'bg': const Color(0xFFFFECEE), 'text': const Color(0xFFFF5A60)},
  ];

  int _currentIndex = 0;
  List<StudentItem> _students = [];
  int _selectedStudentIndex = 0;
  bool _isLoadingStudents = false;

  int _unreadChatTotal = 0; // 聊天室未讀總數
  int _unreadNoticeTotal = 0; // 公告未讀總數

  List<NoticeItem> _latestNotices = []; // 存放最新3筆公告

  Timer? _badgeTimer;

  // 建立 GlobalKey 以控制 CurvedNavigationBar
  final GlobalKey<CurvedNavigationBarState> _bottomNavigationKey = GlobalKey();

  final List _pillColors = [
    {'dark': const Color(0xFF7079FB), 'light': const Color(0xFFEEF0FF)}, // 紫藍
    {'dark': const Color(0xFF00875A), 'light': const Color(0xFFDDF5EB)}, // 綠
    {'dark': const Color(0xFFC78300), 'light': const Color(0xFFFEF2D6)}, // 黃橘
    {'dark': const Color(0xFFFF5A60), 'light': const Color(0xFFFFECEE)}, // 紅粉
  ];

  @override
  void initState() {
    super.initState();
    _userName = widget.userName;
    if (AuthService.userNameNotifier.value.isEmpty) {
      AuthService.userNameNotifier.value = widget.userName;
    }
    AuthService.userNameNotifier.addListener(_onUserNameChanged);
    _syncUserNameFromPrefs();
    _fetchInitialData();

    // 每 10 秒自動在背景拉取未讀總數 (包含聊天室與公告)
    _badgeTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _fetchChatUnreadTotal();
      _fetchNoticeUnreadTotal();
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkAndPromptFcm();
    });
  }

  @override
  void dispose() {
    AuthService.userNameNotifier.removeListener(_onUserNameChanged);
    _badgeTimer?.cancel();
    super.dispose();
  }

  /// 檢查 FCM 是否為空；為空時詢問是否開啟通知，選 YES 寫入 FCM，選 NO 關閉視窗
  Future<void> _checkAndPromptFcm() async {
    await FcmPromptDialog.checkAndShow(
      context: context,
      isParent: true,
      defaultRoleCode: 'P',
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

  /// 取得今日日期字串 (yyyy-MM-dd)
  String _getTodayDateString() {
    final now = DateTime.now();
    final yyyy = now.year.toString().padLeft(4, '0');
    final mm = now.month.toString().padLeft(2, '0');
    final dd = now.day.toString().padLeft(2, '0');
    return '$yyyy-$mm-$dd';
  }

  // 處理公告圖示
  String _getNoticeIcon(String noticeType) {
    switch (noticeType) {
      case 'S':
        return '🏫';
      case 'A':
        return '🎉';
      case 'M':
        return '⚙️';
      default:
        return '📣';
    }
  }

  // 處理公告時間格式
  String _formatDateString(String dateStr) {
    try {
      final DateTime dt = DateTime.parse(dateStr);
      return '${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
    } catch (e) {
      return dateStr;
    }
  }

  /// 同時載入學生列表、聊天室未讀總數、公告未讀總數
  Future<void> _fetchInitialData() async {
    await Future.wait([
      _fetchStudents(),
      _fetchChatUnreadTotal(),
      _fetchNoticeUnreadTotal(),
    ]);
  }

  Future<void> _fetchStudents() async {
    setState(() => _isLoadingStudents = true);
    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'P';

    final res = await AuthService.getStudents(
      userNo: userNo,
      xApiKey: xApiKey,
      roleCode: roleCode,
    );

    if (mounted) {
      setState(() {
        _isLoadingStudents = false;
        if (res.success && res.data != null) {
          _students = res.data!.items;
        }
      });

      // 取得學生列表後，自動以目前選中的學生 csNo 拉取今日課程
      if (_students.isNotEmpty) {
        final selectedStudent = _students[_selectedStudentIndex];
        await _fetchTodayCourses(csNo: selectedStudent.csNo);
      }
    }
  }

  /// 呼叫日檢視課程 API 取得指定學生的今日課程
  Future<void> _fetchTodayCourses({required String csNo}) async {
    setState(() => _isLoadingCourses = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'P';
      final todayStr = _getTodayDateString();

      final res = await AuthService.getCourses(
        startDate: todayStr,
        endDate: todayStr,
        asOfDate: todayStr,
        csNo: csNo,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (mounted) {
        setState(() {
          _isLoadingCourses = false;
          if (res.success && res.data != null) {
            _todayCourses = res.data!.courses;
          } else {
            _todayCourses = [];
          }
        });
      }
    } catch (e) {
      debugPrint('[Home] 取得今日課程異常: $e');
      if (mounted) {
        setState(() {
          _isLoadingCourses = false;
          _todayCourses = [];
        });
      }
    }
  }

  /// 呼叫聊天室 API 取得 unreadTotal
  Future<void> _fetchChatUnreadTotal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'P';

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
      debugPrint('[Home] 取得聊天室未讀數量異常: $e');
    }
  }

  /// 呼叫公告 API 取得未讀/總數量 (背景靜默執行)
  Future<void> _fetchNoticeUnreadTotal() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '0900000001';
      final xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'P';

      final res = await AuthService.getActiveNotices(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (mounted && res.success && res.data != null) {
        setState(() {
          _unreadNoticeTotal = res.data!.total;
          _latestNotices = res.data!.items.take(3).toList();
        });
      }
    } catch (e) {
      debugPrint('[Home] 取得公告未讀數量異常: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    // 取得各頁籤的未讀數量
    final chatBadgeText = _unreadChatTotal > 0
        ? (_unreadChatTotal > 99 ? '99+' : _unreadChatTotal.toString())
        : null;

    final noticeBadgeText = _unreadNoticeTotal > 0
        ? (_unreadNoticeTotal > 99 ? '99+' : _unreadNoticeTotal.toString())
        : null;

    final dailyBadgeText = _unreadDailyTotal > 0
        ? (_unreadDailyTotal > 99 ? '99+' : _unreadDailyTotal.toString())
        : null;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: const Color(0xFFF9FAFC),

        // CurvedNavigationBar 底部導航列
        bottomNavigationBar: CurvedNavigationBar(
          key: _bottomNavigationKey,
          index: _currentIndex,
          height: 65.0,
          backgroundColor: const Color(0xFFF9FAFC),
          color: const Color(0xFF1B2B48),
          buttonBackgroundColor: const Color(0xFF81D4FA),
          animationCurve: Curves.fastOutSlowIn,
          animationDuration: const Duration(milliseconds: 350),
          onTap: (index) {
            FocusScope.of(context).unfocus();
            setState(() {
              _currentIndex = index; // 點選切換畫面
            });
          },
          items: [
            _buildBadgeIcon('assets/webp/8.webp', null, 0),
            _buildBadgeIcon('assets/webp/7.webp', noticeBadgeText, 1),
            _buildBadgeIcon('assets/webp/10.webp', dailyBadgeText, 2),
            _buildBadgeIcon('assets/webp/9.webp', chatBadgeText, 3),
            _buildBadgeIcon('assets/webp/11.webp', null, 4),
          ],
        ),

        body: SafeArea(
          bottom: false,
          child: IndexedStack(
            index: _currentIndex,
            children: [
              _buildHomeDashboard(), // index 0
              ParentNotificationPage(
                onNoticeCountChanged: (count) {
                  setState(() {
                    _unreadNoticeTotal = count;
                  });
                },
              ), // index 1
              ParentDailyPage(
                isActive: _currentIndex == 2,
                onUnreadChanged: (count) {
                  setState(() {
                    _unreadDailyTotal = count;
                  });
                },
              ), // index 2
              ParentChatPage(
                isActive: _currentIndex == 3,
                onUnreadChanged: (total) {
                  setState(() {
                    _unreadChatTotal = total;
                  });
                },
              ), // index 3
              Container(), // index 4
            ],
          ),
        ),
      ),
    );
  }

  /// 處理圖標與未讀紅點 (配合 CurvedNavigationBar 使用)
  /// [iconOrAsset] 可以傳入 IconData 或 String(Asset 路徑)
  Widget _buildBadgeIcon(dynamic iconOrAsset, String? badge, int itemIndex) {
    final bool isActive = _currentIndex == itemIndex;

    // 決定圖標顏色
    final Color iconColor = isActive ? Colors.white : const Color(0xFF81D4FA);

    // 建立內部的圖標 Widget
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

  Widget _buildHomeDashboard() {
    final currentStudentName =
    _students.isNotEmpty && _selectedStudentIndex < _students.length
        ? _students[_selectedStudentIndex].csNm
        : '';

    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: 16.h),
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
              SizedBox(width: 6.w),
              Text('☀️', style: TextStyle(fontSize: 20.sp)),
              Expanded(child: Container()),
              // 設定按鈕：使用 Navigator 跳轉至設定頁
              GestureDetector(
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ParentSettingsPage(),
                    ),
                  );

                  await _syncUserNameFromPrefs();
                },
                child: Icon(
                  Icons.settings,
                  size: 26.w,
                ),
              ),
            ],
          ),
          SizedBox(height: 14.h),

          // 學生切換膠囊列表
          if (_isLoadingStudents)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 8.h),
              child: const Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_students.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(_students.length, (index) {
                  final student = _students[index];
                  final isSelected = _selectedStudentIndex == index;
                  final colorTheme = _pillColors[index % _pillColors.length];

                  return Padding(
                    padding: EdgeInsets.only(right: 10.w),
                    child: GestureDetector(
                      onTap: () {
                        if (_selectedStudentIndex == index) return;
                        setState(() {
                          _selectedStudentIndex = index;
                        });
                        // 點選小孩時，以 csNo 切換並重新拉取對應的今日課程
                        _fetchTodayCourses(csNo: student.csNo);
                      },
                      child: _buildStudentPill(
                        student.csNm,
                        isSelected: isSelected,
                        bgColor: isSelected
                            ? colorTheme['dark']!
                            : colorTheme['light']!,
                        textColor:
                        isSelected ? Colors.white : colorTheme['dark']!,
                      ),
                    ),
                  );
                }),
              ),
            ),
          SizedBox(height: 22.h),

          // 最新公告
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '最新公告',
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1E1E1E),
                ),
              ),
              GestureDetector(
                onTap: () {
                  // 點擊「全部」時，觸發動畫平滑切換到通知頁 (index = 1)
                  final CurvedNavigationBarState? navBarState =
                      _bottomNavigationKey.currentState;
                  if (navBarState != null) {
                    navBarState.setPage(1);
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: Row(
                  children: [
                    Text(
                      '全部',
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: const Color(0xFF6B46C1),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Icon(
                      Icons.arrow_forward,
                      size: 14.sp,
                      color: const Color(0xFF6B46C1),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),

          // ListView.builder 動態渲染最新的 3 筆公告
          SizedBox(
            height: 140.w,
            child: _latestNotices.isEmpty
                ? Center(
              child: Text(
                '目前無最新公告',
                style: TextStyle(
                  fontSize: 14.sp,
                  color: const Color(0xFF9E9E9E),
                ),
              ),
            )
                : ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _latestNotices.length,
              itemBuilder: (context, index) {
                final notice = _latestNotices[index];
                // 將第一筆或有置頂標記(pinTop=='Y')的卡片呈現為漸層強調
                final isGradient = index == 0 || notice.pinTop == 'Y';

                return Padding(
                  padding: EdgeInsets.only(right: 12.w),
                  child: GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) =>
                              NoticeDetailPage(notice: notice),
                        ),
                      );
                    },
                    child: _buildNoticeCard(
                      isGradient: isGradient,
                      badge: notice.pinTop == 'Y' ? '重要' : null,
                      title: notice.title,
                      date: _formatDateString(notice.startDate),
                      icon: _getNoticeIcon(notice.noticeType),
                    ),
                  ),
                );
              },
            ),
          ),
          SizedBox(height: 22.h),

          // 今日課程
          Text(
            '今日課程',
            style: TextStyle(
              fontSize: 16.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1E1E1E),
            ),
          ),
          SizedBox(height: 12.h),
          _buildTodayCoursesSection(),
          SizedBox(height: 22.h),

          // 快速功能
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
              _buildQuickAction(
                'Go home',
                Icons.location_on_outlined,
                const Color(0xFFFFEFEF),
                const Color(0xFFE55353),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ParentGoHomePage(),
                    ),
                  );
                },
              ),
              SizedBox(width: 16.w),
              _buildQuickAction(
                '課表',
                Icons.assignment_outlined,
                const Color(0xFFF3EFFF),
                const Color(0xFF8C52FF),
                onTap: () {
                  final selectedStudent = _students.isNotEmpty &&
                      _selectedStudentIndex < _students.length
                      ? _students[_selectedStudentIndex]
                      : null;
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => ParentSchedulePage(
                        csNo: selectedStudent?.csNo,
                        csNm: selectedStudent?.csNm,
                      ),
                    ),
                  );
                },
              ),
              SizedBox(width: 16.w),
              _buildQuickAction(
                '繳費',
                Icons.account_balance_wallet_outlined,
                const Color(0xFFFFF7E6),
                const Color(0xFFE69A00),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const ParentPaymentPage(),
                    ),
                  );
                },
              ),
            ],
          ),
          SizedBox(height: 24.h),
        ],
      ),
    );
  }

  /// 動態渲染目前選中學生的今日課程
  Widget _buildTodayCoursesSection() {
    if (_isLoadingCourses) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 20.h),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }

    // 取得目前選中學生的 courseNos 做二次防呆過濾
    final currentStudent =
    (_students.isNotEmpty && _selectedStudentIndex < _students.length)
        ? _students[_selectedStudentIndex]
        : null;
    final allowedCourseNos = currentStudent?.courseNos ?? [];

    final filteredCourses = allowedCourseNos.isNotEmpty
        ? _todayCourses
        .where((c) => allowedCourseNos.contains(c.courseNo))
        .toList()
        : _todayCourses;

    final todayStr = _getTodayDateString();

    // 將課程與今日堂次展平並依上課時間排序
    final List displayItems = [];
    for (final course in filteredCourses) {
      final todayLessons =
      course.lessons.where((l) => l.courseDate == todayStr).toList();
      if (todayLessons.isNotEmpty) {
        for (final lesson in todayLessons) {
          displayItems.add({
            'time': lesson.startTime.isNotEmpty
                ? lesson.startTime
                : course.startTime,
            'title': course.courseNm,
            'status': lesson.status,
          });
        }
      } else {
        displayItems.add({
          'time': course.startTime,
          'title': course.courseNm,
          'status': course.progress?.status ?? '',
        });
      }
    }

    displayItems
        .sort((a, b) => (a['time'] as String).compareTo(b['time'] as String));

    if (displayItems.isEmpty) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(vertical: 24.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Center(
          child: Text(
            '今日無排定課程',
            style: TextStyle(fontSize: 14.sp, color: const Color(0xFF9E9E9E)),
          ),
        ),
      );
    }

    return Column(
      children: List.generate(displayItems.length, (index) {
        final item = displayItems[index];
        final time = item['time'] as String;
        final title = item['title'] as String;
        final status = item['status'] as String;
        final colorTheme = _courseTimeColors[index % _courseTimeColors.length];

        final bool isOngoing = status == '進行中';
        final String? badgeText = status.isNotEmpty ? status : null;

        return Padding(
          padding: EdgeInsets.only(
            bottom: index == displayItems.length - 1 ? 0 : 10.h,
          ),
          child: _buildCourseCard(
            time: time,
            title: title,
            timeBgColor:
            isOngoing ? const Color(0xFFE3F7EE) : colorTheme['bg']!,
            timeColor:
            isOngoing ? const Color(0xFF00A36C) : colorTheme['text']!,
            isHighlight: isOngoing,
            statusBadge: badgeText,
          ),
        );
      }),
    );
  }

  Widget _buildStatusBadge({
    required IconData icon,
    required String text,
    required Color bgColor,
    required Color textColor,
    required Color iconColor,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16.r),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14.sp, color: iconColor),
          SizedBox(width: 4.w),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.sp,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStudentPill(
      String name, {
        required bool isSelected,
        required Color bgColor,
        required Color textColor,
      }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 7.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20.r),
      ),
      child: Text(
        name,
        style: TextStyle(
          fontSize: 13.sp,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildNoticeCard({
    required bool isGradient,
    String? badge,
    required String title,
    required String date,
    required String icon,
  }) {
    return Container(
      width: 148.w,
      padding: EdgeInsets.all(12.w),
      decoration: BoxDecoration(
        gradient: isGradient
            ? const LinearGradient(
          colors: [Color(0xFF6B7BFD), Color(0xFF3F63F6)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        )
            : null,
        color: isGradient ? null : const Color(0xFFCCE4FF),
        borderRadius: BorderRadius.circular(16.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(icon, style: TextStyle(fontSize: 20.sp)),
              if (badge != null)
                Container(
                  padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFF5252),
                    borderRadius: BorderRadius.circular(8.r),
                  ),
                  child: Text(
                    badge,
                    style: TextStyle(
                      fontSize: 10.sp,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.bold,
                  height: 1.25,
                  color: isGradient ? Colors.white : const Color(0xFF1E1E1E),
                ),
              ),
              SizedBox(height: 4.h),
              Text(
                date,
                style: TextStyle(
                  fontSize: 11.sp,
                  color: isGradient ? Colors.white70 : const Color(0xFF757575),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCourseCard({
    required String time,
    required String title,
    required Color timeBgColor,
    required Color timeColor,
    bool isHighlight = false,
    String? statusBadge,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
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
            width: 55.w,
            height: 50.w,
            padding: EdgeInsets.symmetric(horizontal: 5.w, vertical: 5.w),
            decoration: BoxDecoration(
              color: timeBgColor,
              borderRadius: BorderRadius.circular(14.r),
            ),
            child: Center(
              child: Text(
                time,
                style: TextStyle(
                  fontSize: 12.sp,
                  fontWeight: FontWeight.bold,
                  color: timeColor,
                ),
              ),
            ),
          ),
          SizedBox(width: 14.w),
          Text(
            title,
            style: TextStyle(
              fontSize: 15.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF2C3E50),
            ),
          ),
          const Spacer(),
          if (statusBadge != null)
            Container(
              padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
              decoration: BoxDecoration(
                color: const Color(0xFF00A86B),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Row(
                children: [
                  Icon(Icons.play_arrow, size: 12.sp, color: Colors.white),
                  SizedBox(width: 2.w),
                  Text(
                    statusBadge,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildQuickAction(
      String title,
      IconData icon,
      Color bgColor,
      Color iconColor, {
        VoidCallback? onTap,
      }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        children: [
          Container(
            width: 70.w,
            height: 60.h,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(14.r),
            ),
            child: Icon(icon, color: iconColor, size: 24.sp),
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
