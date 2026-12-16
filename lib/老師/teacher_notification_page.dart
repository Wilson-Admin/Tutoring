import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tutoring/API/auth_service.dart';

import '../共用函式/notice_detail_page.dart';
import '../資料結構/AdminNoticeListResponse.dart';
import '../資料結構/AdminSurveyListResponse.dart';
import '../資料結構/AdminSurveyStatisticsResponse.dart';
import '../資料結構/NoticeResponse.dart';
import 'publish_notice_page.dart';

class TeacherNotificationPage extends StatefulWidget {
  /// 若外部有指定單一問卷編號，則直接呼叫該筆問卷統計 API
  final String? surveyNo;

  const TeacherNotificationPage({super.key, this.surveyNo});

  @override
  State<TeacherNotificationPage> createState() => _TeacherNotificationPageState();
}

class _TeacherNotificationPageState extends State<TeacherNotificationPage> {
  String _roleCode = '';

  /// 僅主管 (M) 或櫃台 (S) 或管理者 (A) 顯示「+ 發佈」按鈕
  bool get _canPublishNotice => _roleCode == 'M' || _roleCode == 'S' || _roleCode == 'A';

  int _tabIndex = 0; // 0: 公告, 1: 問卷
  String _selectedNoticeType = 'ALL'; // ALL: 全部, S: 校園公告, A: 活動公告, M: 系統維護

  // 取得 API Base URL
  final String baseUrl = AuthService.baseUrl;

  // 公告列表狀態（比照家長頁面）
  bool _isLoadingNotices = true;
  List<NoticeItem> _notices = [];

  /// 是否為管理端角色 (A / M / S)
  bool _isAdminNoticeRole(String role) => role == 'A' || role == 'M' || role == 'S';
  // 管理端公告列表狀態 (GET /api/tutoring/notices)
  List<AdminNoticeItem> _adminNotices = [];


  // 問卷列表與統計狀態
  bool _isLoadingSurveys = false;
  String? _surveyError;
  List<AdminSurveyItem> _surveys = [];
  bool _hasLoadedSurveys = false;

  // 各問卷的「每題答覆狀況」展開狀態與統計資料
  final Set<String> _expandedSurveys = {};
  final Set<String> _loadingStats = {};
  final Map<String, AdminSurveyStatisticsData> _statisticsMap = {};
  final Map<String, String> _statsErrorMap = {};

  @override
  void initState() {
    super.initState();
    _loadRoleCode();
    _fetchNotices();
  }


  /// 跳轉至新增/編輯同頁面（編輯模式），成功後刷新列表
  Future<void> _onEditAdminNotice(AdminNoticeItem notice) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => PublishNoticePage(editNotice: notice),
      ),
    );
    if (result == true) {
      await _fetchNotices();
    }
  }

  /// 彈出刪除確認對話框，按下「刪除」才呼叫刪除 API
  Future<void> _confirmDeleteNotice(AdminNoticeItem notice) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
          title: const Text('確認刪除公告', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Text(
            notice.status == 'S'
                ? '確定要刪除「${notice.title}」嗎？刪除後將無法復原。'
                : '確定要刪除「${notice.title}」嗎？\n（提醒：已發布公告原則上建議使用編輯改為停用，僅草稿可實體刪除）',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('取消', style: TextStyle(color: Color(0xFF64748B))),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(
                '刪除',
                style: TextStyle(color: Color(0xFFFF4D4F), fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;
    await _deleteAdminNotice(notice.noticeNo);
  }

  /// 呼叫刪除公告 API，成功後刷新列表
  Future<void> _deleteAdminNotice(String noticeNo) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = (prefs.getString('role_code') ?? '').toUpperCase();

      final res = await AuthService.deleteNotice(
        noticeNo: noticeNo,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      final bool isSuccess = res.success;
      final String msg = res.msg;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            msg.isNotEmpty ? msg : (isSuccess ? '公告刪除成功' : '公告刪除失敗'),
          ),
        ),
      );

      if (isSuccess) {
        await _fetchNotices();
      }
    } catch (e) {
      debugPrint('[Notice] 刪除公告失敗: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('刪除公告發生異常，請稍後再試')),
        );
      }
    }
  }



  Future<void> _loadRoleCode() async {
    final prefs = await SharedPreferences.getInstance();
    final role = (prefs.getString('role_code') ?? '').toUpperCase();
    if (mounted) {
      setState(() => _roleCode = role);
    }
  }

  /// 載入公告列表（比照家長頁面）
  /// 載入公告列表（A/M/S 呼叫管理端公告列表，其餘呼叫有效公告列表）
  Future<void> _fetchNotices() async {
    if (_notices.isEmpty && _adminNotices.isEmpty) {
      setState(() => _isLoadingNotices = true);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = (prefs.getString('role_code') ?? '').toUpperCase();

      if (_isAdminNoticeRole(roleCode)) {
        final res = await AuthService.getNotices(
          userNo: userNo,
          xApiKey: xApiKey,
          roleCode: roleCode,
        );

        if (mounted) {
          setState(() {
            _roleCode = roleCode;
            _isLoadingNotices = false;
            if (res.success && res.data != null) {
              _adminNotices = res.data!.items;
            }
          });
        }
      } else {
        final noticeRes = await AuthService.getActiveNotices(
          userNo: userNo,
          xApiKey: xApiKey,
          roleCode: roleCode,
        );

        if (mounted) {
          setState(() {
            _roleCode = roleCode;
            _isLoadingNotices = false;
            if (noticeRes.success && noticeRes.data != null) {
              _notices = noticeRes.data!.items;
            }
          });
        }
      }
    } catch (e) {
      debugPrint('[Notice] 讀取公告資料失敗: $e');
      if (mounted) {
        setState(() => _isLoadingNotices = false);
      }
    }
  }


  /// 處理圖片的完整網址轉換邏輯
  String _getFullUrl(String path) {
    if (path.isEmpty) return '';
    if (path.startsWith('http://') || path.startsWith('https://')) return path;
    if (path.startsWith('~/')) return '$baseUrl/${path.substring(2)}';
    if (path.startsWith('/')) return '$baseUrl$path';
    return '$baseUrl/$path';
  }

  /// 根據 NoticeType 取得標籤文字
  String _getNoticeTagText(NoticeItem notice) {
    switch (notice.noticeType) {
      case 'S':
        return '校園公告';
      case 'A':
        return '活動公告';
      case 'M':
        return '系統維護';
      default:
        return '公告';
    }
  }

  /// 根據 NoticeType 取得標籤背景色與文字色
  (Color bgColor, Color textColor) _getNoticeTagColors(String noticeType) {
    switch (noticeType) {
      case 'S':
        return (const Color(0xFFD6EFFF), const Color(0xFF2B82D9));
      case 'A':
        return (const Color(0xFFFCECD5), const Color(0xFFD9822B));
      case 'M':
        return (const Color(0xFFEAE6FF), const Color(0xFF6C5CE7));
      default:
        return (const Color(0xFFEEF2F6), const Color(0xFF64748B));
    }
  }

  /// 處理公告時間格式為 YYYY.MM.DD
  String _formatDateString(String dateStr) {
    try {
      final DateTime dt = DateTime.parse(dateStr);
      return '${dt.year}.${dt.month.toString().padLeft(2, '0')}.${dt.day.toString().padLeft(2, '0')}';
    } catch (e) {
      return dateStr.split(' ').first.replaceAll('-', '.');
    }
  }

  /// 取得公告圖片網址（僅取 fileType == 'P'，最多 2 張）
  List<String> _getNoticeImageUrls(NoticeItem notice) {
    return notice.files
        .where((f) => f.fileType == 'P' && f.fileLink.isNotEmpty)
        .take(2)
        .map((f) => _getFullUrl(f.fileLink))
        .toList();
  }

  /// 查看詳情按鈕文字
  Widget _buildDetailLink() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '查看詳情',
          style: TextStyle(
            fontSize: 13.sp,
            color: const Color(0xFF6C63FF),
            fontWeight: FontWeight.bold,
          ),
        ),
        SizedBox(width: 2.w),
        Icon(
          Icons.chevron_right,
          size: 16.sp,
          color: const Color(0xFF6C63FF),
        ),
      ],
    );
  }

  /// 載入問卷列表並取得各筆問卷統計
  Future<void> _fetchSurveys() async {
    setState(() {
      _isLoadingSurveys = true;
      _surveyError = null;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'M';

      // 取得所有問卷列表後，並行載入每筆問卷統計 API
      final res = await AuthService.getSurveys(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      if (res.success && res.data != null) {
        final items = res.data!.items;
        setState(() {
          _hasLoadedSurveys = true;
          _surveys = items;
          _statisticsMap.clear();
          _statsErrorMap.clear();
        });

        await Future.wait(
          items.map((item) => _fetchSurveyStatistics(item.surveyNo)),
        );
      } else {
        setState(() {
          _hasLoadedSurveys = true;
          _surveyError = res.msg.isNotEmpty ? res.msg : '取得問卷列表失敗';
        });
      }
    } catch (e) {
      debugPrint('[Survey] 讀取問卷資料失敗: $e');
      if (!mounted) return;
      setState(() {
        _surveyError = '讀取問卷資料發生異常，請稍後再試';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoadingSurveys = false);
      }
    }
  }

  /// 呼叫單筆問卷統計 API (GET /api/tutoring/surveys/{surveyNo}/statistics)
  Future<void> _fetchSurveyStatistics(String surveyNo) async {
    if (_loadingStats.contains(surveyNo)) return;

    setState(() {
      _loadingStats.add(surveyNo);
      _statsErrorMap.remove(surveyNo);
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'M';

      final res = await AuthService.getSurveyStatistics(
        surveyNo: surveyNo,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      setState(() {
        if (res.success && res.data != null) {
          _statisticsMap[surveyNo] = res.data!;
        } else {
          _statsErrorMap[surveyNo] = res.msg.isNotEmpty ? res.msg : '取得問卷統計失敗';
        }
      });
    } catch (e) {
      debugPrint('[SurveyStats] 讀取問卷統計失敗 ($surveyNo): $e');
      if (!mounted) return;
      setState(() {
        _statsErrorMap[surveyNo] = '讀取問卷統計發生異常';
      });
    } finally {
      if (mounted) {
        setState(() => _loadingStats.remove(surveyNo));
      }
    }
  }

  /// 切換展開 / 收納「每題答覆狀況」
  void _toggleSurveyExpand(String surveyNo) {
    setState(() {
      if (_expandedSurveys.contains(surveyNo)) {
        _expandedSurveys.remove(surveyNo);
      } else {
        _expandedSurveys.add(surveyNo);
      }
    });

    if (!_statisticsMap.containsKey(surveyNo) && !_loadingStats.contains(surveyNo)) {
      _fetchSurveyStatistics(surveyNo);
    }
  }

  Future<void> _onRefresh() async {
    if (_tabIndex == 0) {
      await _fetchNotices();
    } else {
      await _fetchSurveys();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => FocusScope.of(context).unfocus(),
          child: RefreshIndicator(
            onRefresh: _onRefresh,
            color: const Color(0xFF6366F1),
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                      minWidth: constraints.maxWidth,
                    ),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: 20.w,
                        right: 20.w,
                        top: 12.h,
                        bottom: (_canPublishNotice && _tabIndex == 0) ? 80.h : 12.h,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '通知中心',
                            style: TextStyle(
                              fontSize: 22.sp,
                              fontWeight: FontWeight.w900,
                              color: const Color(0xFF1E1E1E),
                            ),
                          ),
                          SizedBox(height: 14.h),

                          // 頂部 Tabs
                          Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => setState(() => _tabIndex = 0),
                                  child: Container(
                                    height: 44.h,
                                    decoration: BoxDecoration(
                                      color: _tabIndex == 0
                                          ? const Color(0xFF6366F1)
                                          : const Color(0xFFDCDAFE),
                                      borderRadius: BorderRadius.circular(16.r),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '公告',
                                      style: TextStyle(
                                        color: _tabIndex == 0
                                            ? Colors.white
                                            : const Color(0xFF6366F1),
                                        fontSize: 15.sp,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              SizedBox(width: 12.w),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() => _tabIndex = 1);
                                    if (!_hasLoadedSurveys) {
                                      _fetchSurveys();
                                    }
                                  },
                                  child: Container(
                                    height: 44.h,
                                    decoration: BoxDecoration(
                                      color: _tabIndex == 1
                                          ? const Color(0xFF00B074)
                                          : const Color(0xFFD6F5E8),
                                      borderRadius: BorderRadius.circular(16.r),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '問卷',
                                      style: TextStyle(
                                        color: _tabIndex == 1
                                            ? Colors.white
                                            : const Color(0xFF00B074),
                                        fontSize: 15.sp,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          SizedBox(height: 18.h),

                          // 依分頁切換內容
                          _tabIndex == 0 ? _buildNoticeTab() : _buildSurveyView(),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),

        // 主管 (M) / 櫃台 (S) 專屬：右下方「+ 發佈」懸浮按鈕
        if (_canPublishNotice && _tabIndex == 0)
          Positioned(
            right: 20.w,
            bottom: 20.h,
            child: GestureDetector(
              onTap: () async {
                final result = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(
                    builder: (context) => const PublishNoticePage(),
                  ),
                );
                if (result == true) {
                  _fetchNotices();
                }
              },
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 12.h),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1),
                  borderRadius: BorderRadius.circular(18.r),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6366F1).withValues(alpha: 0.35),
                      blurRadius: 12,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add, color: Colors.white, size: 20.sp),
                    SizedBox(width: 4.w),
                    Text(
                      '發佈',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15.sp,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// 最新公告 + 分類頁籤列
  Widget _buildNoticeFilterBar() {
    const List filters = [
    {'code': 'ALL', 'label': '全部'},
    {'code': 'S', 'label': '校園公告'},
    {'code': 'A', 'label': '活動公告'},
    {'code': 'M', 'label': '系統維護'},
    ];

    return Row(
    children: [
    Text(
    '最新公告',
    style: TextStyle(
    fontSize: 16.sp,
    fontWeight: FontWeight.w900,
    color: const Color(0xFF1E1E1E),
    ),
    ),
    SizedBox(width: 10.w),
    Expanded(
    child: SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    physics: const BouncingScrollPhysics(),
    child: Row(
    children: filters.map((item) {
    final String code = item['code']!;
    final String label = item['label']!;
    final bool isSelected = _selectedNoticeType == code;

    return Padding(
    padding: EdgeInsets.only(right: 8.w),
    child: GestureDetector(
    onTap: () {
    setState(() => _selectedNoticeType = code);
    },
    child: Container(
    padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 7.h),
    decoration: BoxDecoration(
    color: isSelected ? const Color(0xFF6C63FF) : Colors.white,
    borderRadius: BorderRadius.circular(20.r),
    border: Border.all(
    color: isSelected
    ? const Color(0xFF6C63FF)
        : const Color(0xFFE2E8F0),
    width: 1,
    ),
    boxShadow: isSelected
    ? [
    BoxShadow(
    color: const Color(0xFF6C63FF).withValues(alpha: 0.25),
    blurRadius: 6,
    offset: const Offset(0, 2),
    ),
    ]
        : null,
    ),
    child: Text(
    label,
    style: TextStyle(
    fontSize: 13.sp,
    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
    color: isSelected ? Colors.white : const Color(0xFF64748B),
    ),
    ),
    ),
    ),
    );
    }).toList(),
    ),
    ),
    ),
    ],
    );
  }

  /// 公告分頁
  /// 公告分頁
  Widget _buildNoticeTab() {
    if (_isLoadingNotices) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 50.h),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    // 管理端角色 (A / M / S) 顯示 GET /api/tutoring/notices 列表
    if (_isAdminNoticeRole(_roleCode)) {
      final List<AdminNoticeItem> filteredAdminNotices = _selectedNoticeType == 'ALL'
          ? List<AdminNoticeItem>.from(_adminNotices)
          : _adminNotices.where((e) => e.noticeType == _selectedNoticeType).toList();

      filteredAdminNotices.sort((a, b) {
        final aPin = a.pinTop == 'Y' ? 0 : 1;
        final bPin = b.pinTop == 'Y' ? 0 : 1;
        return aPin.compareTo(bPin);
      });

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildNoticeFilterBar(),
          SizedBox(height: 16.h),
          if (filteredAdminNotices.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 50.h),
              child: Center(
                child: Text(
                  '目前沒有相關公告',
                  style: TextStyle(fontSize: 14.sp, color: const Color(0xFF9E9E9E)),
                ),
              ),
            )
          else
            ...filteredAdminNotices.map((notice) {
              return Padding(
                padding: EdgeInsets.only(bottom: 14.h),
                child: _buildAdminNoticeItemCard(notice),
              );
            }),
          SizedBox(height: 20.h),
        ],
      );
    }

    // 非管理端角色維持原本有效公告列表
    final List<NoticeItem> filteredNotices = _selectedNoticeType == 'ALL'
        ? List<NoticeItem>.from(_notices)
        : _notices.where((e) => e.noticeType == _selectedNoticeType).toList();

    filteredNotices.sort((a, b) {
      final aPin = a.pinTop == 'Y' ? 0 : 1;
      final bPin = b.pinTop == 'Y' ? 0 : 1;
      return aPin.compareTo(bPin);
    });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildNoticeFilterBar(),
        SizedBox(height: 16.h),
        if (filteredNotices.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 50.h),
            child: Center(
              child: Text(
                '目前沒有相關公告',
                style: TextStyle(fontSize: 14.sp, color: const Color(0xFF9E9E9E)),
              ),
            ),
          )
        else
          ...filteredNotices.map((notice) {
            return Padding(
              padding: EdgeInsets.only(bottom: 14.h),
              child: _buildNoticeItemCard(notice),
            );
          }),
        SizedBox(height: 20.h),
      ],
    );
  }

  /// 根據 noticeType 取得標籤文字（供管理端公告使用）
  String _getNoticeTypeTextByCode(String noticeType) {
    switch (noticeType) {
      case 'S':
        return '校園公告';
      case 'A':
        return '活動公告';
      case 'M':
        return '系統維護';
      default:
        return '公告';
    }
  }

  /// 根據狀態碼取得狀態標籤文字與顏色 (Y: 啟用, N: 停用, S: 草稿)
  (String label, Color bgColor, Color textColor) _getNoticeStatusMeta(String status) {
    switch (status) {
      case 'Y':
        return ('啟用', const Color(0xFFDCF7EC), const Color(0xFF00B074));
      case 'N':
        return ('停用', const Color(0xFFFFEAEA), const Color(0xFFFF4D4F));
      case 'S':
        return ('草稿', const Color(0xFFFEF3D9), const Color(0xFFD99A2B));
      default:
        return (status, const Color(0xFFEEF2F6), const Color(0xFF64748B));
    }
  }

  /// 根據 targetType 取得發送對象文字
  String _getTargetTypeText(String targetType) {
    switch (targetType) {
      case 'A':
        return '全校家長';
      case 'C':
        return '特定班級';
      case 'I':
        return '指定課程';
      case 'S':
        return '指定學生';
      default:
        return targetType;
    }
  }

  /// 管理端公告卡片
  /// 管理端公告卡片（置頂旁含編輯/刪除 + 右下角查看詳情）
  /// 管理端公告卡片（置頂旁含編輯/刪除 + 日期在第二行 + 右下角查看詳情）
  Widget _buildAdminNoticeItemCard(AdminNoticeItem notice) {
    final (tagBgColor, tagTextColor) = _getNoticeTagColors(notice.noticeType);
    final (statusLabel, statusBgColor, statusTextColor) = _getNoticeStatusMeta(notice.status);
    final bool isPinned = notice.pinTop == 'Y';
    final String detailText = notice.detail.trim();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18.r),
        child: Stack(
          children: [
            // 左側紫色飾條
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 4.w,
              child: Container(color: const Color(0xFF6C63FF)),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(18.w, 16.h, 16.w, 14.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 第一行：分類標籤、狀態標籤 + 右側（置頂 / 編輯 / 刪除）
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                        decoration: BoxDecoration(
                          color: tagBgColor,
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: Text(
                          _getNoticeTypeTextByCode(notice.noticeType),
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: tagTextColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      SizedBox(width: 6.w),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                        decoration: BoxDecoration(
                          color: statusBgColor,
                          borderRadius: BorderRadius.circular(8.r),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: statusTextColor,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (isPinned) ...[
                        Text(
                          '置頂',
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: const Color(0xFFE86A58),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(width: 10.w),
                      ],
                      // 編輯按鈕
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _onEditAdminNotice(notice),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.edit_outlined, size: 15.sp, color: const Color(0xFF475569)),
                            SizedBox(width: 2.w),
                            Text(
                              '編輯',
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: const Color(0xFF475569),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 10.w),
                      // 刪除按鈕
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _confirmDeleteNotice(notice),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.delete_outline, size: 15.sp, color: const Color(0xFF475569)),
                            SizedBox(width: 2.w),
                            Text(
                              '刪除',
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: const Color(0xFF475569),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 6.h),

                  // 第二行：日期
                  Text(
                    _formatDateString(notice.startDate),
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: const Color(0xFF94A3B8),
                    ),
                  ),
                  SizedBox(height: 8.h),

                  // 第三行：標題
                  Text(
                    notice.title,
                    style: TextStyle(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E293B),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),

                  // 第四行：內文摘要
                  if (detailText.isNotEmpty) ...[
                    SizedBox(height: 6.h),
                    Text(
                      detailText,
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: const Color(0xFF64748B),
                        height: 1.4,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],

                  SizedBox(height: 12.h),

                  // 底部：統計資訊 + 右下角「查看詳情」
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 10.w,
                          runSpacing: 4.h,
                          children: [
                            Text(
                              '對象：${_getTargetTypeText(notice.targetType)}',
                              style: TextStyle(fontSize: 11.sp, color: const Color(0xFF64748B)),
                            ),
                            if (notice.fileCount > 0)
                              Text(
                                '附件：${notice.fileCount}',
                                style: TextStyle(fontSize: 11.sp, color: const Color(0xFF64748B)),
                              ),
                            Text(
                              '收件 ${notice.sendCount}（成功 ${notice.successCount} / 失敗 ${notice.failCount}）',
                              style: TextStyle(fontSize: 11.sp, color: const Color(0xFF64748B)),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(width: 8.w),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => NoticeDetailPage(adminNotice: notice),
                            ),
                          );
                        },
                        child: _buildDetailLink(),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }




  /// 公告卡片（左側紫色飾條 + 分類色標 + 置頂 + 內文摘要 + 最多2張縮圖 + 查看詳情）
  Widget _buildNoticeItemCard(NoticeItem notice) {
    final (tagBgColor, tagTextColor) = _getNoticeTagColors(notice.noticeType);
    final bool isPinned = notice.pinTop == 'Y';
    final List<String> imageUrls = _getNoticeImageUrls(notice);
    final String detailText = notice.detail.trim();

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => NoticeDetailPage(notice: notice),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18.r),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18.r),
          child: Stack(
            children: [
              // 左側紫色飾條
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 4.w,
                child: Container(color: const Color(0xFF6C63FF)),
              ),
              // 卡片主要內容
              Padding(
                padding: EdgeInsets.fromLTRB(18.w, 16.h, 16.w, 14.h),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 第一行：分類標籤、日期、置頂
                    Row(
                      children: [
                        Container(
                          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
                          decoration: BoxDecoration(
                            color: tagBgColor,
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                          child: Text(
                            _getNoticeTagText(notice),
                            style: TextStyle(
                              fontSize: 11.sp,
                              color: tagTextColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        SizedBox(width: 10.w),
                        Text(
                          _formatDateString(notice.startDate),
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: const Color(0xFF94A3B8),
                          ),
                        ),
                        const Spacer(),
                        if (isPinned)
                          Text(
                            '置頂',
                            style: TextStyle(
                              fontSize: 12.sp,
                              color: const Color(0xFFE86A58),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                      ],
                    ),
                    SizedBox(height: 10.h),

                    // 第二行：標題
                    Text(
                      notice.title,
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1E293B),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),

                    // 第三行：內文摘要（有內容時才顯示）
                    if (detailText.isNotEmpty) ...[
                      SizedBox(height: 6.h),
                      Text(
                        detailText,
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: const Color(0xFF64748B),
                          height: 1.4,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],

                    SizedBox(height: 12.h),

                    // 底部：有圖片時顯示最多 2 張縮圖 + 右下角查看詳情；無圖片時僅顯示右下角查看詳情
                    if (imageUrls.isNotEmpty)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          ...imageUrls.map((url) {
                            return Padding(
                              padding: EdgeInsets.only(right: 8.w),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12.r),
                                child: Image.network(
                                  url,
                                  width: 96.w,
                                  height: 96.w,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (context, child, loadingProgress) {
                                    if (loadingProgress == null) return child;
                                    return Container(
                                      width: 96.w,
                                      height: 96.w,
                                      color: const Color(0xFFF1F5F9),
                                      alignment: Alignment.center,
                                      child: SizedBox(
                                        width: 18.w,
                                        height: 18.w,
                                        child: const CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Color(0xFF6C63FF),
                                        ),
                                      ),
                                    );
                                  },
                                  errorBuilder: (context, error, stackTrace) {
                                    return Container(
                                      width: 96.w,
                                      height: 96.w,
                                      color: const Color(0xFFF1F5F9),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        size: 24.sp,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            );
                          }),
                          const Spacer(),
                          _buildDetailLink(),
                        ],
                      )
                    else
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [_buildDetailLink()],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSurveyView() {
    if (_isLoadingSurveys && _surveys.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 60.h),
        child: const Center(
          child: CircularProgressIndicator(color: Color(0xFF00BA88)),
        ),
      );
    }

    if (_surveyError != null && _surveys.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 40.h),
        child: Center(
          child: Column(
            children: [
              Text(
                _surveyError!,
                style: TextStyle(fontSize: 13.sp, color: const Color(0xFFFF4D4F)),
              ),
              SizedBox(height: 12.h),
              ElevatedButton(
                onPressed: _fetchSurveys,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00BA88),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                ),
                child: const Text('重新載入'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 問卷上方標題與重新整理按鈕
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _buildSectionTitle('問卷列表（共 ${_surveys.length} 份）'),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _isLoadingSurveys ? null : _fetchSurveys,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
                decoration: BoxDecoration(
                  color: const Color(0xFFE4F9EF),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isLoadingSurveys)
                      SizedBox(
                        width: 14.sp,
                        height: 14.sp,
                        child: const CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFF00BA88),
                        ),
                      )
                    else
                      Icon(Icons.refresh, size: 15.sp, color: const Color(0xFF00BA88)),
                    SizedBox(width: 4.w),
                    Text(
                      _isLoadingSurveys ? '更新中...' : '重新整理',
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: const Color(0xFF00BA88),
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 12.h),

        if (_surveys.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: 60.h),
            child: Center(
              child: Text(
                '目前尚無問卷資料',
                style: TextStyle(fontSize: 14.sp, color: const Color(0xFF9E9E9E)),
              ),
            ),
          )
        else
          ..._surveys.map((survey) => _buildSurveyItemBlock(survey)),

        SizedBox(height: 20.h),
      ],
    );
  }

  Widget _buildSurveyItemBlock(AdminSurveyItem survey) {
    final bool isExpanded = _expandedSurveys.contains(survey.surveyNo);
    final bool isLoadingStat = _loadingStats.contains(survey.surveyNo);
    final AdminSurveyStatisticsData? stat = _statisticsMap[survey.surveyNo];
    final String? statError = _statsErrorMap[survey.surveyNo];

    // 改抓問卷統計 API 的 data.summary 欄位
    final summary = stat?.summary;
    final int targetCount = summary?.targetCount ?? 0;
    final int successCount = summary?.successCount ?? 0; // 發送成功 / 共送達
    final int failCount = summary?.failCount ?? 0; // 發送失敗 / 失敗位
    final int responseCount = summary?.responseCount ?? 0; // 家長回覆
    final double responseRate = (summary?.responseRate ?? 0.0).toDouble(); // 回覆率

    // 進度條數值（0.0 ~ 1.0）
    final double rate = targetCount > 0
        ? (responseCount / targetCount).clamp(0.0, 1.0)
        : (responseRate / 100.0).clamp(0.0, 1.0);

    // 整數去掉 .0（如 100.0 -> 100%），非整數保留一位小數
    final String percentText = responseRate % 1 == 0
        ? '${responseRate.toInt()}%'
        : '${responseRate.toStringAsFixed(1)}%';

    final String typeText = '';
    final String subtitleText = survey.detail.isNotEmpty
        ? '$typeText · ${survey.detail}'
        : typeText;

    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(bottom: 16.h),
      padding: EdgeInsets.all(16.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 標題與副標題
          Text(
            stat?.title.isNotEmpty == true ? stat!.title : survey.title,
            style: TextStyle(
              fontSize: 16.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1E1E1E),
            ),
          ),
          SizedBox(height: 4.h),
          Text(
            subtitleText,
            style: TextStyle(fontSize: 11.sp, color: const Color(0xFF9E9E9E)),
          ),

          // 發送時間
          if (survey.addDate.isNotEmpty) ...[
            SizedBox(height: 12.h),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F5FA),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(Icons.access_time, size: 14.sp, color: const Color(0xFF757575)),
                      SizedBox(width: 4.w),
                      Text('發送時間', style: TextStyle(fontSize: 11.sp, color: const Color(0xFF757575))),
                    ],
                  ),
                  Text(
                    survey.addDate,
                    style: TextStyle(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF424242),
                    ),
                  ),
                ],
              ),
            ),
          ],
          SizedBox(height: 14.h),

          // 發送成功 / 發送失敗 / 家長回覆
          Row(
            children: [
              _buildSurveyMetricBox('$successCount', '發送成功', const Color(0xFFE4F9EF), const Color(0xFF00BA88)),
              SizedBox(width: 8.w),
              _buildSurveyMetricBox('$failCount', '發送失敗', const Color(0xFFFFEAEA), const Color(0xFFFF4D4F)),
              SizedBox(width: 8.w),
              _buildSurveyMetricBox('$responseCount', '家長回覆', const Color(0xFFEAF3FF), const Color(0xFF1890FF)),
            ],
          ),
          SizedBox(height: 16.h),

          // 回覆率
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('回覆率', style: TextStyle(fontSize: 11.sp, color: const Color(0xFF616161))),
              Text(
                '$percentText ($responseCount/$targetCount)',
                style: TextStyle(
                  fontSize: 11.sp,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1890FF),
                ),
              ),
            ],
          ),
          SizedBox(height: 6.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(4.r),
            child: LinearProgressIndicator(
              value: rate,
              minHeight: 6.h,
              backgroundColor: const Color(0xFFEEF2F6),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF3872F6)),
            ),
          ),
          SizedBox(height: 6.h),
          Text(
            '共送達 $successCount 位，失敗 $failCount 位（帳號未綁定或已停用）',
            style: TextStyle(fontSize: 10.sp, color: const Color(0xFF9E9E9E)),
          ),

          // 2. 卡片底部：每題答覆狀況（點擊展開 / 收合）
          SizedBox(height: 14.h),
          const Divider(height: 1, color: Color(0xFFF0F2F6)),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggleSurveyExpand(survey.surveyNo),
            child: Padding(
              padding: EdgeInsets.only(top: 12.h, bottom: isExpanded ? 10.h : 2.h),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '每題答覆狀況',
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E1E1E),
                    ),
                  ),
                  Row(
                    children: [
                      Text(
                        isExpanded ? '收合' : '展開',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF00BA88),
                        ),
                      ),
                      SizedBox(width: 2.w),
                      Icon(
                        isExpanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                        size: 18.sp,
                        color: const Color(0xFF00BA88),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // 展開內容區（位於該筆 item 卡片下方）
          if (isExpanded) ...[
            if (isLoadingStat)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 16.h),
                child: const Center(
                  child: CircularProgressIndicator(color: Color(0xFF00BA88)),
                ),
              )
            else if (statError != null)
              Padding(
                padding: EdgeInsets.symmetric(vertical: 8.h),
                child: Center(
                  child: Column(
                    children: [
                      Text(statError, style: TextStyle(fontSize: 12.sp, color: const Color(0xFFFF4D4F))),
                      TextButton(
                        onPressed: () => _fetchSurveyStatistics(survey.surveyNo),
                        child: const Text('重新載入'),
                      ),
                    ],
                  ),
                ),
              )
            else if (stat == null || stat.questions.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 8.h),
                  child: Text(
                    '尚無題目答覆資料',
                    style: TextStyle(fontSize: 12.sp, color: const Color(0xFF9E9E9E)),
                  ),
                )
              else
                ...stat.questions.asMap().entries.map((entry) {
                  final isLast = entry.key == stat.questions.length - 1;
                  return Padding(
                    padding: EdgeInsets.only(bottom: isLast ? 0 : 10.h),
                    child: _buildQuestionStatCard(entry.value),
                  );
                }),

            // 家長回覆狀況
            if (stat != null) ...[
              SizedBox(height: 16.h),
              _buildRespondentsSection(stat.respondents),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildRespondentsSection(List<SurveyRespondent> respondents) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '家長回覆狀況',
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF1E1E1E),
          ),
        ),
        SizedBox(height: 10.h),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: const Color(0xFFE6EBF2), width: 1.0),
          ),
          child: respondents.isEmpty
              ? Padding(
            padding: EdgeInsets.symmetric(vertical: 20.h),
            child: Center(
              child: Text(
                '目前尚無家長回覆',
                style: TextStyle(fontSize: 12.sp, color: const Color(0xFF9E9E9E)),
              ),
            ),
          )
              : Column(
            children: respondents.asMap().entries.map((entry) {
              final index = entry.key;
              final respondent = entry.value;
              final isLast = index == respondents.length - 1;
              return Column(
                children: [
                  _buildRespondentRow(respondent),
                  if (!isLast)
                    const Divider(height: 1, thickness: 1, color: Color(0xFFF0F2F6)),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildRespondentRow(SurveyRespondent r) {
    final String studentNm = r.studentNm.trim();
    final String parentNm = r.parentNm.trim();
    final String classNm = r.classNm.trim();

    // 頭像取學生姓氏（無學生姓名時退回取家長稱謂首字）
    final String avatarText = studentNm.isNotEmpty
        ? studentNm.characters.first
        : (parentNm.isNotEmpty ? parentNm.characters.first : '家');

    // 主標題：學生姓名 家長；副標題：班級 · 家長稱謂
    final String titleText = studentNm.isNotEmpty ? '$studentNm 家長' : parentNm;
    final String subtitleText = [classNm, parentNm].where((e) => e.isNotEmpty).join(' · ');

    final bool hasResponded = r.responseAt.trim().isNotEmpty;
    final String statusText = hasResponded ? '已回覆' : '未回覆';
    final Color badgeBgColor = hasResponded ? const Color(0xFFDCF7EC) : const Color(0xFFFEF3D9);
    final Color badgeTextColor = hasResponded ? const Color(0xFF00B074) : const Color(0xFFD99A2B);
    final String timeText = _formatResponseTime(r.responseAt);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      child: Row(
        children: [
          // 左側圓形姓氏頭像
          Container(
            width: 38.w,
            height: 38.w,
            decoration: const BoxDecoration(
              color: Color(0xFFEDF1F7),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              avatarText,
              style: TextStyle(
                fontSize: 14.sp,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF475569),
              ),
            ),
          ),
          SizedBox(width: 12.w),

          // 中間姓名與班級/家長稱謂
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.bold,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                if (subtitleText.isNotEmpty) ...[
                  SizedBox(height: 3.h),
                  Text(
                    subtitleText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: const Color(0xFF8C98A9),
                    ),
                  ),
                ],
              ],
            ),
          ),
          SizedBox(width: 8.w),

          // 右側回覆狀態膠囊與回覆時間
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: badgeBgColor,
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 10.sp,
                    fontWeight: FontWeight.bold,
                    color: badgeTextColor,
                  ),
                ),
              ),
              SizedBox(height: 5.h),
              Text(
                timeText,
                style: TextStyle(
                  fontSize: 10.sp,
                  color: const Color(0xFF8C98A9),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 將 "2026-07-02 10:15:32" 格式化為 "07-02 10:15"，空值顯示 "–"
  String _formatResponseTime(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '–';
    final dt = DateTime.tryParse(trimmed.replaceFirst(' ', 'T'));
    if (dt != null) {
      final mm = dt.month.toString().padLeft(2, '0');
      final dd = dt.day.toString().padLeft(2, '0');
      final hh = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      return '$mm-$dd $hh:$min';
    }
    return trimmed;
  }

  Widget _buildSurveyMetricBox(String value, String label, Color bgColor, Color textColor) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 10.h),
        decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(12.r)),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold, color: textColor)),
            SizedBox(height: 2.h),
            Text(label, style: TextStyle(fontSize: 10.sp, color: textColor)),
          ],
        ),
      ),
    );
  }

  Widget _buildQuestionStatCard(SurveyStatQuestion q) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Q${q.questionSr}. ',
                style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold, color: const Color(0xFF7B8DB0)),
              ),
              Expanded(
                child: Text(
                  q.question,
                  style: TextStyle(fontSize: 13.sp, fontWeight: FontWeight.bold, color: const Color(0xFF212121)),
                ),
              ),
            ],
          ),
          SizedBox(height: 12.h),
          ...q.options.map((opt) {
            final double optRate = opt.rate;
            // 進度條數值（0.0 ~ 1.0），比照 summary.responseRate 為 0~100 制
            final double progressValue = (optRate / 100.0).clamp(0.0, 1.0);
            // 整數去掉 .0（如 50.0 -> 50%），非整數保留一位小數
            final String rateText = optRate % 1 == 0
                ? '${optRate.toInt()}%'
                : '${optRate.toStringAsFixed(1)}%';

            return Padding(
              padding: EdgeInsets.only(bottom: 8.h),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          opt.optionText,
                          style: TextStyle(fontSize: 11.sp, color: const Color(0xFF616161)),
                        ),
                      ),
                      Row(
                        children: [
                          Text(
                            '${opt.count}',
                            style: TextStyle(
                              fontSize: 11.sp,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF212121),
                            ),
                          ),
                          Text(
                            '($rateText)',
                            style: TextStyle(fontSize: 11.sp, color: const Color(0xFF9E9E9E)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  SizedBox(height: 4.h),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4.r),
                    child: LinearProgressIndicator(
                      value: progressValue,
                      minHeight: 5.h,
                      backgroundColor: const Color(0xFFF0F2F6),
                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00B074)),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 14.sp,
        fontWeight: FontWeight.bold,
        color: const Color(0xFF1E1E1E),
      ),
    );
  }
}
