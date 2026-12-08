import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/NoticeResponse.dart';
import '../資料結構/Structures.dart';
import '../資料結構/SurveyResponse.dart';
import 'SurveyDetailPage.dart';
import '../共用函式/notice_detail_page.dart';

class ParentNotificationPage extends StatefulWidget {
  final Function(int unreadCount)? onNoticeCountChanged;

  const ParentNotificationPage({super.key, this.onNoticeCountChanged});

  @override
  State<ParentNotificationPage> createState() => _ParentNotificationPageState();
}

class _ParentNotificationPageState extends State<ParentNotificationPage> {
  int _tabIndex = 0; // 0: 公告, 1: 問卷
  String _selectedNoticeType = 'ALL'; // ALL: 全部, S: 校園公告, A: 活動公告, M: 系統維護
  bool _isLoading = true;
  List<NoticeItem> _notices = [];

  // 取得 API Base URL
  final String baseUrl = AuthService.baseUrl;

  List<SurveyItem> _surveys = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    // 只有在非下拉刷新（例如剛進頁面 _isLoading 為 true）時才顯示全版載入框，避免下拉時畫面閃爍
    if (_notices.isEmpty && _surveys.isEmpty) {
      setState(() => _isLoading = true);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '0900000016';
      final xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'P';

      // 同時或分別抓取公告與問卷
      final noticeRes = await AuthService.getActiveNotices(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      final surveyRes = await AuthService.getActiveSurveys(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (mounted) {
        setState(() {
          _isLoading = false;
          if (noticeRes.success && noticeRes.data != null) {
            _notices = noticeRes.data!.items;
          }
          if (surveyRes.success && surveyRes.data != null) {
            _surveys = surveyRes.data!.items;
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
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

  /// 處理時間格式為 YYYY.MM.DD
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

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      // 加上 RefreshIndicator 實現下拉刷新
      child: RefreshIndicator(
        onRefresh: _fetchData,
        color: const Color(0xFF6366F1),
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              // 必須設定 AlwaysScrollableScrollPhysics，才能在內容不足一頁時也能下拉刷新
              physics: const AlwaysScrollableScrollPhysics(
                parent: ClampingScrollPhysics(),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                  minWidth: constraints.maxWidth,
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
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
                              onTap: () => setState(() => _tabIndex = 1),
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

                      _isLoading
                          ? Padding(
                        padding: EdgeInsets.symmetric(vertical: 50.h),
                        child: const Center(child: CircularProgressIndicator()),
                      )
                          : (_tabIndex == 0 ? _buildNoticeTab() : _buildSurveyTab()),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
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

  Widget _buildNoticeTab() {
    // 依選擇的頁籤代碼過濾公告
    final List<NoticeItem> filteredNotices = _selectedNoticeType == 'ALL'
        ? List<NoticeItem>.from(_notices)
        : _notices.where((e) => e.noticeType == _selectedNoticeType).toList();

    // 置頂公告 (pinTop == 'Y') 排在最上方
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

  /// 新版公告卡片（左側紫色飾條 + 分類色標 + 置頂 + 內文摘要 + 最多2張縮圖 + 查看詳情）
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

  Widget _buildSurveyTab() {
    if (_surveys.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 50.h),
        child: Center(
          child: Text(
            '目前沒有任何問卷',
            style: TextStyle(fontSize: 14.sp, color: const Color(0xFF9E9E9E)),
          ),
        ),
      );
    }

    // 依照規則：家長先看到還沒填的問卷（優先取第一筆未填寫的作為置頂綠底框），再看到已完成的歷史問卷
    final SurveyItem? topUnanswered = _surveys.cast<SurveyItem?>().firstWhere(
          (element) => element?.answered == false,
      orElse: () => null,
    );

    // 剩下的問卷列表（排除置頂的那一筆未填問卷）
    final listSurveys = topUnanswered != null
        ? _surveys
        .where((e) => e.surveyNo != topUnanswered.surveyNo || e.csNo != topUnanswered.csNo)
        .toList()
        : _surveys;

    // 格式化結束日期的小幫手函式
    String formatEndDate(String? dateStr) {
      if (dateStr == null || dateStr.isEmpty) return '長期有效';
      return dateStr.replaceAll('-', '/');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. 若有尚未作答的問卷，最上方以綠底重要卡片呈現
        if (topUnanswered != null) ...[
          GestureDetector(
            onTap: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => SurveyDetailPage(
                    surveyNo: topUnanswered.surveyNo,
                    csNo: topUnanswered.csNo,
                    answered: topUnanswered.answered,
                  ),
                ),
              );
              if (result == true) {
                _fetchData(); // 填寫完成返回後重新整理列表
              }
            },
            child: Container(
              width: double.infinity,
              padding: EdgeInsets.all(18.w),
              decoration: BoxDecoration(
                color: const Color(0xFF2A9D8F), // 質感綠底
                borderRadius: BorderRadius.circular(20.r),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF2A9D8F).withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text('📋', style: TextStyle(fontSize: 18.sp)),
                      SizedBox(width: 6.w),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        margin: EdgeInsets.only(right: 6.w),
                        child: Text(
                          '重要',
                          style: TextStyle(
                            fontSize: 10.sp,
                            color: const Color(0xFFFF4D4F),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                        margin: EdgeInsets.only(right: 8.w),
                        child: Text(
                          '待填答',
                          style: TextStyle(
                            fontSize: 10.sp,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Text(
                        '對象：${topUnanswered.csNm}',
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: Colors.white70,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12.h),
                  Text(
                    topUnanswered.title,
                    style: TextStyle(
                      fontSize: 18.sp,
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  SizedBox(height: 6.h),
                  Text(
                    '發布 ${topUnanswered.startDate.replaceAll('-', '/')} • 截止 ${formatEndDate(topUnanswered.endDate)}',
                    style: TextStyle(fontSize: 12.sp, color: Colors.white70),
                  ),
                  SizedBox(height: 8.h),
                  Text(
                    topUnanswered.detail,
                    style: TextStyle(fontSize: 13.sp, color: Colors.white.withValues(alpha: 0.9)),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 16.h),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        '前往填寫',
                        style: TextStyle(
                          fontSize: 14.sp,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(width: 4.w),
                      Icon(Icons.chevron_right, size: 18.sp, color: Colors.white),
                    ],
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: 16.h),
          const Divider(color: Color(0xFFE0E0E0), thickness: 0.8),
          SizedBox(height: 16.h),
        ],

        // 2. 下方其餘的問卷列表
        ...listSurveys.map((survey) {
          return Padding(
            padding: EdgeInsets.only(bottom: 14.h),
            child: _buildSurveyItemCard(survey),
          );
        }),
        SizedBox(height: 20.h),
      ],
    );
  }

  /// 已作答或一般清單的白底卡片
  Widget _buildSurveyItemCard(SurveyItem survey) {
    final bool isAnswered = survey.answered;
    final endDateStr = (survey.endDate == null || survey.endDate!.isEmpty)
        ? '長期有效'
        : survey.endDate!.replaceAll('-', '/');

    return GestureDetector(
      onTap: () async {
        // 點擊列表中的任一問卷，導向詳情頁面（會自動依據 answered 狀態呼叫對應 API）
        final result = await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => SurveyDetailPage(
              surveyNo: survey.surveyNo,
              csNo: survey.csNo,
              answered: survey.answered,
            ),
          ),
        );
        if (result == true) {
          _fetchData(); // 填寫完成返回後重新整理列表
        }
      },
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(16.w),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            // 左側狀態標籤或圖示
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 4.h),
                        decoration: BoxDecoration(
                          color: isAnswered ? const Color(0xFFE2F0D9) : const Color(0xFFFFF2CC),
                          borderRadius: BorderRadius.circular(20.r),
                        ),
                        child: Text(
                          isAnswered ? '已完成' : '待填答',
                          style: TextStyle(
                            fontSize: 11.sp,
                            color: isAnswered
                                ? const Color(0xFF385723)
                                : const Color(0xFFB45F06),
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Text(
                        '對象：${survey.csNm}',
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: const Color(0xFF9E9E9E),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 10.h),
                  Text(
                    survey.title,
                    style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E1E1E),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: 6.h),
                  Row(
                    children: [
                      Icon(Icons.access_time, size: 13.sp, color: const Color(0xFF9E9E9E)),
                      SizedBox(width: 4.w),
                      Text(
                        '截止 $endDateStr',
                        style: TextStyle(fontSize: 12.sp, color: const Color(0xFF9E9E9E)),
                      ),
                      if (isAnswered && survey.responseAt != null) ...[
                        SizedBox(width: 12.w),
                        Text(
                          '已回覆',
                          style: TextStyle(fontSize: 12.sp, color: const Color(0xFF2A9D8F)),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20.sp, color: const Color(0xFFBDBDBD)),
          ],
        ),
      ),
    );
  }
}
