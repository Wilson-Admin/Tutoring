import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/ChatListResponse.dart';
import 'TeacherChatRoomPage.dart';

class TeacherContactInteractionPage extends StatefulWidget {
  final ValueChanged<int>? onUnreadChanged;

  const TeacherContactInteractionPage({super.key, this.onUnreadChanged});

  @override
  State<TeacherContactInteractionPage> createState() =>
      _TeacherContactInteractionPageState();
}

class _FilterTabItem {
  final String? key; // null 代表「全部」
  final String label;

  const _FilterTabItem({
    required this.key,
    required this.label,
  });
}

class _TeacherContactInteractionPageState
    extends State<TeacherContactInteractionPage> {
  String _roleCode = 'T';
  String? _selectedCampusDepmNo; // 跑校老師使用：null 代表「全部」
  String? _selectedClassKey; // 主管/行政/不跑校使用：null 代表「全部」
  bool _isLoading = false;

  List<SchoolInfo> _schools = [];
  List<ClassInfo> _classes = [];
  List<ChatItem> _allChats = [];

  Timer? _refreshTimer;

  final List<Color> _campusColors = [
    const Color(0xFF5E60CE),
    const Color(0xFF00B074),
    const Color(0xFFF59E0B),
    const Color(0xFF3B82F6),
  ];

  bool get _isManagerOrStaff {
    final code = _roleCode.trim().toUpperCase();
    return code == 'A' || code == 'M' || code == 'S';
  }

  /// 主管(M) / 行政(S) / 管理者(A) 或 不跑校老師(僅單一分校) 顯示班級分頁標籤
  bool get _useClassTabs => _isManagerOrStaff || _schools.length <= 1;

  @override
  void initState() {
    super.initState();
    _fetchChatList();

    AuthService.userNameNotifier.addListener(_onUserNameChanged);

    // 背景定時輪詢：每 10 秒自動在背景刷新一次聊天列表，確保收到新訊息
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _fetchChatList(isAutoRefresh: true);
    });
  }

  void _onUserNameChanged() {
    if (mounted) {
      _fetchChatList(isAutoRefresh: true);
    }
  }

  @override
  void dispose() {
    AuthService.userNameNotifier.removeListener(_onUserNameChanged);
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchChatList({bool isAutoRefresh = false}) async {
    // 若是背景自動刷新則不顯示畫面中央的 loading
    if (_allChats.isEmpty && !isAutoRefresh) {
      setState(() => _isLoading = true);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = (prefs.getString('role_code') ?? 'T').trim().toUpperCase();

      final res = await AuthService.getChats(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      if (res.success && res.data != null) {
        setState(() {
          _roleCode = roleCode;
          _schools = res.data!.schools;
          _classes = res.data!.classes;
          _allChats = res.data!.chats;

          // 刷新後檢查原本選中的標籤是否仍存在，不存在則回到「全部」
          if (_selectedCampusDepmNo != null &&
              !_schools.any((s) => s.depmNo == _selectedCampusDepmNo)) {
            _selectedCampusDepmNo = null;
          }
          final validClassKeys = _buildClassFilterTabs()
              .map((t) => t.key)
              .whereType<String>()
              .toSet();
          if (_selectedClassKey != null &&
              !validClassKeys.contains(_selectedClassKey)) {
            _selectedClassKey = null;
          }
        });
        widget.onUnreadChanged?.call(res.data!.unreadTotal);
      }
    } catch (e) {
      debugPrint('[Chat] 讀取聊天室清單失敗: $e');
    } finally {
      if (mounted && !isAutoRefresh) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// 組合班級分頁標籤（單一分校以 classNo 為鍵；若多校則以班級名稱去重）
  List<_FilterTabItem> _buildClassFilterTabs() {
    final List<_FilterTabItem> tabs = [
      const _FilterTabItem(key: null, label: '全部'),
    ];
    final Set<String> seenKeys = {};
    final bool groupByClassName = _schools.length > 1;

    final List<ClassInfo> sourceClasses = _classes.isNotEmpty
        ? _classes
        : _allChats
        .where((c) => c.classNm.trim().isNotEmpty)
        .map(
          (c) => ClassInfo(
        classNo: c.classNo,
        classNm: c.classNm.trim(),
        depmNo: c.depmNo,
      ),
    )
        .toList();

    for (final cls in sourceClasses) {
      final name = cls.classNm.trim();
      if (name.isEmpty) continue;

      final key = (groupByClassName || cls.classNo == 0)
          ? 'name:$name'
          : 'no:${cls.classNo}';
      if (seenKeys.add(key)) {
        tabs.add(_FilterTabItem(key: key, label: name));
      }
    }

    return tabs;
  }

  /// 組合分校分頁標籤（跑校老師使用）
  List<_FilterTabItem> _buildCampusFilterTabs() {
    return [
      const _FilterTabItem(key: null, label: '全部'),
      ..._schools.map(
            (s) => _FilterTabItem(key: s.depmNo, label: s.depmNm),
      ),
    ];
  }

  bool _matchesSelectedClass(ChatItem chat) {
    final selected = _selectedClassKey;
    if (selected == null) return true;
    if (selected.startsWith('no:')) {
      return 'no:${chat.classNo}' == selected;
    }
    if (selected.startsWith('name:')) {
      return 'name:${chat.classNm.trim()}' == selected;
    }
    return true;
  }

  /// 將後端相對路徑（例如 ~/School/Images/Student/xxx.jpg）轉為完整圖片網址
  String? _resolveImageUrl(String? rawLink) {
    if (rawLink == null) return null;
    final trimmed = rawLink.trim().replaceAll('\\', '/');
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed.contains('%') ? trimmed : Uri.encodeFull(trimmed);
    }
    final normalized =
    trimmed.startsWith('~') ? trimmed.substring(1) : trimmed;
    final path = normalized.startsWith('/') ? normalized : '/$normalized';
    final fullUrl = '${AuthService.baseUrl}$path';
    return fullUrl.contains('%') ? fullUrl : Uri.encodeFull(fullUrl);
  }

  String _formatTime(String rawTime) {
    if (rawTime.isEmpty) return '';
    try {
      final dt = DateTime.parse(rawTime);
      final now = DateTime.now();
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        final hh = dt.hour.toString().padLeft(2, '0');
        final mm = dt.minute.toString().padLeft(2, '0');
        return '$hh:$mm';
      }
      return '${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      if (rawTime.length >= 16) {
        return rawTime.substring(11, 16);
      }
      return rawTime;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool useClassTabs = _useClassTabs;
    final List<_FilterTabItem> tabs =
    useClassTabs ? _buildClassFilterTabs() : _buildCampusFilterTabs();
    final String? activeTabKey =
    useClassTabs ? _selectedClassKey : _selectedCampusDepmNo;

    final List<Widget> sections = _buildChatSections();

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return RefreshIndicator(
            onRefresh: () => _fetchChatList(isAutoRefresh: false),
            color: const Color(0xFF5E60CE),
            backgroundColor: Colors.white,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                  minWidth: constraints.maxWidth,
                ),
                child: Padding(
                  padding:
                  EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '聯絡互動',
                        style: TextStyle(
                          fontSize: 22.sp,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF1E1E1E),
                        ),
                      ),
                      SizedBox(height: 16.h),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: tabs.map((tab) {
                            final isSelected = activeTabKey == tab.key;
                            return GestureDetector(
                              onTap: () {
                                setState(() {
                                  if (useClassTabs) {
                                    _selectedClassKey = tab.key;
                                  } else {
                                    _selectedCampusDepmNo = tab.key;
                                  }
                                });
                              },
                              child: Container(
                                margin: EdgeInsets.only(right: 10.w),
                                padding: EdgeInsets.symmetric(
                                  horizontal: 18.w,
                                  vertical: 8.h,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF1E272E)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(20.r),
                                  boxShadow: isSelected
                                      ? null
                                      : [
                                    BoxShadow(
                                      color:
                                      Colors.black.withOpacity(0.02),
                                      blurRadius: 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  tab.label,
                                  style: TextStyle(
                                    fontSize: 13.sp,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    color: isSelected
                                        ? Colors.white
                                        : const Color(0xFF8B95A5),
                                  ),
                                ),
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      SizedBox(height: 20.h),
                      if (_isLoading && _allChats.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 40.h),
                          child: const Center(
                            child: CircularProgressIndicator(
                              color: Color(0xFF5E60CE),
                            ),
                          ),
                        )
                      else if (_allChats.isEmpty || sections.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 40.h),
                          child: Center(
                            child: Text(
                              '目前無任何對話訊息',
                              style: TextStyle(
                                fontSize: 14.sp,
                                color: const Color(0xFF9E9E9E),
                              ),
                            ),
                          ),
                        )
                      else
                        ...sections,
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<Widget> _buildChatSections() {
    final List<Widget> sections = [];
    final bool useClassTabs = _useClassTabs;

    // 依目前模式過濾聊天室
    final List<ChatItem> filteredChats = _allChats.where((chat) {
      if (useClassTabs) {
        return _matchesSelectedClass(chat);
      }
      if (_selectedCampusDepmNo != null &&
          chat.depmNo != _selectedCampusDepmNo) {
        return false;
      }
      return true;
    }).toList();

    if (filteredChats.isEmpty) return sections;

    final Set<String> handledChatIds = {};

    for (int i = 0; i < _schools.length; i++) {
      final school = _schools[i];

      if (!useClassTabs &&
          _selectedCampusDepmNo != null &&
          school.depmNo != _selectedCampusDepmNo) {
        continue;
      }

      final chatsInSchool =
      filteredChats.where((c) => c.depmNo == school.depmNo).toList();
      if (chatsInSchool.isEmpty) continue;

      final themeColor = _campusColors[i % _campusColors.length];

      sections.add(_buildCampusHeader(school.depmNm, themeColor));
      sections.add(SizedBox(height: 10.h));

      for (final chat in chatsInSchool) {
        handledChatIds.add(chat.chatId);
        sections.add(
          _buildChatItemRow(
            chat: chat,
            themeColor: themeColor,
            schoolName: school.depmNm,
          ),
        );
      }

      sections.add(SizedBox(height: 16.h));
    }

    // 備援：若後端 schools 缺漏導致部分聊天室未被分組，仍補上顯示
    final remainingChats =
    filteredChats.where((c) => !handledChatIds.contains(c.chatId)).toList();
    if (remainingChats.isNotEmpty) {
      final fallbackColor = _campusColors[0];
      for (final chat in remainingChats) {
        sections.add(
          _buildChatItemRow(
            chat: chat,
            themeColor: fallbackColor,
            schoolName: null,
          ),
        );
      }
      sections.add(SizedBox(height: 16.h));
    }

    return sections;
  }

  Widget _buildChatItemRow({
    required ChatItem chat,
    required Color themeColor,
    String? schoolName,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10.h),
      child: GestureDetector(
        onTap: () async {
          // 1. 跳轉至內部聊天室
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => TeacherChatRoomPage(
                chatId: chat.chatId,
                chatName: chat.studentNm,
                subTitle: chat.classNm,
                themeColor: themeColor,
                studentPicLink: chat.studentPicLink,
                schoolName: schoolName,
              ),
            ),
          );

          if (!mounted) return;

          // 2. 退出聊天室後，樂觀更新：立刻將未讀紅點歸零
          if (chat.unreadCount > 0) {
            setState(() {
              chat.unreadCount = 0;
            });
            final int newTotalUnread = _allChats.fold(
              0,
                  (sum, item) => sum + item.unreadCount,
            );
            widget.onUnreadChanged?.call(newTotalUnread);
          }

          // 3. 立刻觸發一次背景 API 刷新
          _fetchChatList(isAutoRefresh: true);
        },
        child: _buildChatCard(
          avatarColor: themeColor,
          studentPicLink: chat.studentPicLink,
          name: chat.studentNm,
          members: chat.classNm,
          message: chat.lastMessage,
          time: _formatTime(chat.lastMessageAt),
          badgeCount: chat.unreadCount,
          isHighlightBorder: chat.unreadCount > 0,
          borderColor: themeColor.withOpacity(0.3),
          isMutedText: chat.unreadCount == 0,
        ),
      ),
    );
  }

  Widget _buildCampusHeader(String title, Color color) {
    return Row(
      children: [
        Container(
          width: 5.w,
          height: 16.h,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3.r),
          ),
        ),
        SizedBox(width: 8.w),
        Text(
          title,
          style: TextStyle(
            fontSize: 16.sp,
            fontWeight: FontWeight.w900,
            color: color,
          ),
        ),
      ],
    );
  }

  /// 學生頭像：有圖顯示圓框大頭照；無圖、載入中或失敗皆顯示圓框預設群組圖示
  Widget _buildAvatar({
    required Color avatarColor,
    String? studentPicLink,
  }) {
    Widget buildDefaultAvatar() {
      return Container(
        width: 44.w,
        height: 44.w,
        decoration: BoxDecoration(
          color: avatarColor,
          shape: BoxShape.circle,
          border: Border.all(
            color: const Color(0xFFE5E7EB),
            width: 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: Icon(Icons.people_alt, color: Colors.white, size: 22.sp),
      );
    }

    final imageUrl = _resolveImageUrl(studentPicLink);
    if (imageUrl == null) {
      return buildDefaultAvatar();
    }

    return SizedBox(
      width: 44.w,
      height: 44.w,
      child: Image.network(
        imageUrl,
        width: 44.w,
        height: 44.w,
        fit: BoxFit.cover,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) {
            return Container(
              width: 44.w,
              height: 44.w,
              foregroundDecoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFE5E7EB),
                  width: 1.5,
                ),
              ),
              child: ClipOval(child: child),
            );
          }
          return buildDefaultAvatar();
        },
        errorBuilder: (context, error, stackTrace) {
          return buildDefaultAvatar();
        },
      ),
    );
  }

  Widget _buildChatCard({
    required Color avatarColor,
    String? studentPicLink,
    required String name,
    required String members,
    required String message,
    required String time,
    int badgeCount = 0,
    bool isHighlightBorder = false,
    Color borderColor = Colors.transparent,
    bool isMutedText = false,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: isHighlightBorder
            ? Border.all(color: borderColor, width: 1.2)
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
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              _buildAvatar(
                avatarColor: avatarColor,
                studentPicLink: studentPicLink,
              ),
              if (badgeCount > 0)
                Positioned(
                  top: -3,
                  right: -3,
                  child: Container(
                    padding: EdgeInsets.all(3.r),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF4D4F),
                      shape: BoxShape.circle,
                    ),
                    constraints: BoxConstraints(
                      minWidth: 16.w,
                      minHeight: 16.w,
                    ),
                    child: Text(
                      badgeCount.toString(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.sp,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(width: 12.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1E1E1E),
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  members,
                  style: TextStyle(
                    fontSize: 10.sp,
                    color: const Color(0xFF9E9E9E),
                  ),
                ),
                SizedBox(height: 4.h),
                Text(
                  message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight:
                    isMutedText ? FontWeight.normal : FontWeight.bold,
                    color: isMutedText
                        ? const Color(0xFF9E9E9E)
                        : const Color(0xFF2C3E50),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 8.w),
          Text(
            time,
            style: TextStyle(fontSize: 10.sp, color: const Color(0xFFBDBDBD)),
          ),
        ],
      ),
    );
  }
}
