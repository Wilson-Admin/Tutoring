import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/DailyResponse.dart';

/// 單一聯絡簿卡片視覺模型（整合所屬課程與項目）
class _FlattenedDailyItem {
  final String courseNo;
  final String courseNm;
  final String teacherNm;
  final DailyCourseItem item;

  const _FlattenedDailyItem({
    required this.courseNo,
    required this.courseNm,
    required this.teacherNm,
    required this.item,
  });
}

/// 單筆項目樣式分類
enum _DailyItemRenderType {
  scheduleText, // 課程進度
  classroomPerformance, // 課堂表現 (傑出 / 佳 / 再加油!)
  regularGrades, // 平時成績 (優等 / 佳 / 需加強)
  reviewTimeNumber, // 在家複習時間 (分鐘)
  homework, // 家庭作業 (完成了! / 尚未完成)
  homeworkCompletion, // 回家功課完成狀況 (已完成! / 未完成 / 其他)
  schoolBehavior, // 今日學校表現 / 今日在校表現 (非常棒 / 佳 / 需要更加油)
  assignmentSubmission, // 作業繳交 (有繳交 / 未繳交)
  sentHomeToday, // 今日發回 (收費袋 / 發票 / 收據 / 找零 / 其他)
  subjectProgress, // 國語/數學/自然/社會/其他科目進度
  teacherNote, // 老師聯絡事項
}

class _ItemStyleMeta {
  final _DailyItemRenderType renderType;
  final int groupOrder;
  final String emoji;
  final String subtitleEn;
  final Color headerColor;
  final Color borderColor;

  const _ItemStyleMeta({
    required this.renderType,
    required this.groupOrder,
    required this.emoji,
    required this.subtitleEn,
    required this.headerColor,
    required this.borderColor,
  });
}

class ParentDailyPage extends StatefulWidget {
  /// 透過 IndexedStack 切進此頁時自動刷新
  final bool isActive;

  /// 回報聯絡簿未讀總數給底部導航列
  final ValueChanged<int>? onUnreadChanged;

  const ParentDailyPage({
    super.key,
    this.isActive = false,
    this.onUnreadChanged,
  });

  @override
  State<ParentDailyPage> createState() => _ParentDailyPageState();
}

class _ParentDailyPageState extends State<ParentDailyPage> {
  static const String _allCoursesKey = '__ALL__';

  DateTime _selectedDate = DateTime.now();

  bool _isLoadingList = true;
  bool _isLoadingDetail = false;
  bool _isSubmittingReply = false;

  String? _listError;
  String? _detailError;

  List<DailyStudentOverview> _students = [];
  int _selectedStudentIndex = 0;

  DailyDetailResponse? _currentDetail;
  String _selectedCourseNo = _allCoursesKey;

  final TextEditingController _replyController = TextEditingController();
  final FocusNode _replyFocusNode = FocusNode();

  String _savedDefaultSignUrl = '';
  String _currentUserName = '';

  final List<List<Color>> _avatarGradients = const [
    [Color(0xFF6B8DFD), Color(0xFF4267E8)],
    [Color(0xFF43C59E), Color(0xFF1F9D76)],
    [Color(0xFFF6A74C), Color(0xFFE07C24)],
    [Color(0xFFF27398), Color(0xFFD64B76)],
  ];

  @override
  void initState() {
    super.initState();
    _loadLocalProfile();
    _fetchDailyList();
  }

  @override
  void didUpdateWidget(covariant ParentDailyPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _loadLocalProfile();
      _fetchDailyList(silent: _students.isNotEmpty);
    }
  }

  @override
  void dispose() {
    _replyController.dispose();
    _replyFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadLocalProfile() async {
    final prefs = await SharedPreferences.getInstance();
    final signUrl = (prefs.getString('sign_link') ??
        prefs.getString('signLink') ??
        prefs.getString('signature_url') ??
        prefs.getString('signatureUrl') ??
        prefs.getString('sign_url') ??
        '')
        .trim();
    final userNm = (prefs.getString('user_nm') ??
        prefs.getString('userNm') ??
        AuthService.userNameNotifier.value)
        .trim();

    if (!mounted) return;
    setState(() {
      _savedDefaultSignUrl = signUrl;
      _currentUserName = userNm;
    });
  }

  String _formatApiDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  String _weekdayChinese(int weekday) {
    const names = ['一', '二', '三', '四', '五', '六', '日'];
    if (weekday >= 1 && weekday <= 7) return '星期${names[weekday - 1]}';
    return '';
  }

  String _resolveFullUrl(String rawLink) {
    final trimmed = rawLink.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('/')) {
      return '${AuthService.baseUrl}$trimmed';
    }
    return '${AuthService.baseUrl}/$trimmed';
  }

  String _formatShortTime(String? rawDt) {
    if (rawDt == null || rawDt.trim().isEmpty) return '';
    final normalized = rawDt.trim().replaceFirst('T', ' ');
    if (normalized.length >= 16) {
      return normalized.substring(0, 16);
    }
    return normalized;
  }

  /// 1. 取得指定日期的家長聯絡簿列表
  Future<void> _fetchDailyList({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoadingList = true;
        _listError = null;
      });
    }

    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'P';

    final res = await AuthService.getDailyList(
      date: _formatApiDate(_selectedDate),
      userNo: userNo,
      xApiKey: xApiKey,
      roleCode: roleCode,
    );

    if (!mounted) return;

    if (!res.success) {
      setState(() {
        _isLoadingList = false;
        _listError =
        res.message.isNotEmpty ? res.message : '無法取得聯絡簿資料，請稍後再試';
      });
      return;
    }

    widget.onUnreadChanged?.call(res.summary.unread);

    final previousCsNo =
    (_students.isNotEmpty && _selectedStudentIndex < _students.length)
        ? _students[_selectedStudentIndex].csNo
        : null;

    int nextIndex = 0;
    if (previousCsNo != null) {
      final foundIdx = res.students.indexWhere((s) => s.csNo == previousCsNo);
      if (foundIdx >= 0) nextIndex = foundIdx;
    }

    setState(() {
      _isLoadingList = false;
      _listError = null;
      _students = res.students;
      _selectedStudentIndex = nextIndex;
      _selectedCourseNo = _allCoursesKey;
      if (_students.isEmpty) {
        _currentDetail = null;
        _detailError = null;
        _replyController.clear();
      }
    });

    if (_students.isNotEmpty) {
      await _fetchSelectedStudentDetail();
    }
  }

  /// 2. 取得目前選中學生的聯絡簿明細（開啟即由後端將 U 更新為 R）
  Future<void> _fetchSelectedStudentDetail() async {
    if (_students.isEmpty || _selectedStudentIndex >= _students.length) {
      setState(() {
        _currentDetail = null;
        _detailError = null;
      });
      return;
    }

    final student = _students[_selectedStudentIndex];
    final dailyNos = student.uniqueDailyNos;

    if (dailyNos.isEmpty) {
      setState(() {
        _isLoadingDetail = false;
        _currentDetail = null;
        _detailError = null;
        _replyController.clear();
      });
      return;
    }

    setState(() {
      _isLoadingDetail = true;
      _detailError = null;
    });

    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'P';

    final detailRes = await AuthService.getDailyDetail(
      dailyNo: dailyNos.first,
      userNo: userNo,
      xApiKey: xApiKey,
      roleCode: roleCode,
    );

    if (!mounted) return;

    if (!detailRes.success) {
      setState(() {
        _isLoadingDetail = false;
        _currentDetail = null;
        _detailError =
        detailRes.message.isNotEmpty ? detailRes.message : '無法讀取聯絡簿明細';
      });
      return;
    }

    // 若原本為未讀 U，讀取明細後將列表快取同步為最新狀態
    if (student.status == 'U' && detailRes.status.isNotEmpty) {
      _students[_selectedStudentIndex] = DailyStudentOverview(
        csNo: student.csNo,
        csNm: student.csNm,
        dailyCount: student.dailyCount,
        status: detailRes.status,
        statusNm: detailRes.statusNm.isNotEmpty ? detailRes.statusNm : '已讀',
        items: student.items,
      );
      final remainingUnread =
          _students.where((s) => s.status == 'U').length;
      widget.onUnreadChanged?.call(remainingUnread);
    }

    setState(() {
      _isLoadingDetail = false;
      _detailError = null;
      _currentDetail = detailRes;
      _selectedCourseNo = _allCoursesKey;
      _replyController.text = detailRes.replyInfo.reply ?? '';
    });
  }

  /// 判斷目前是否可新增回簽或修改回簽
  bool get _canSignOrEdit {
    final detail = _currentDetail;
    if (detail == null) return false;
    final info = detail.replyInfo;
    if (!info.replied) return true;
    return info.isMine && info.editable;
  }

  /// 僅修改文字留言（已回簽且 2 小時內本人可修改，不需重畫簽名）
  Future<void> _submitReplyTextOnly() async {
    final detail = _currentDetail;
    if (detail == null || !detail.replyInfo.replied) return;
    if (!detail.replyInfo.isMine || !detail.replyInfo.editable) return;

    FocusScope.of(context).unfocus();
    final confirmed = await _showConfirmDialog(
      subtitle: '確定更新給老師的回覆內容嗎？',
    );
    if (confirmed != true) return;

    await _executeSaveReply(
      isUpdate: true,
      replyText: _replyController.text.trim(),
      signBytes: null,
    );
  }

  /// 打開簽名底部彈窗（新增回簽或重新簽名修改）
  Future<void> _openSignatureModal() async {
    final detail = _currentDetail;
    if (detail == null) return;

    FocusScope.of(context).unfocus();

    final replyInfo = detail.replyInfo;
    if (replyInfo.replied && !replyInfo.isMine) {
      _showTipDialog(
        '此聯絡簿已由 ${replyInfo.userNm ?? '其他家長'} 完成回簽，無法重複簽名。',
      );
      return;
    }
    if (replyInfo.replied && !replyInfo.editable) {
      _showTipDialog('已超過首次回簽後 2 小時修改時限，無法再次修改。');
      return;
    }

    final Uint8List? capturedSign = await showModalBottomSheet<Uint8List>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _ParentSignatureSheet(
          defaultSignUrl: _resolveFullUrl(_savedDefaultSignUrl),
          signerLabel:
          _currentUserName.isNotEmpty ? _currentUserName : '預設簽名',
        );
      },
    );

    if (capturedSign == null || capturedSign.isEmpty || !mounted) return;

    final confirmed = await _showConfirmDialog();
    if (confirmed != true) return;

    await _executeSaveReply(
      isUpdate: replyInfo.replied,
      replyText: _replyController.text.trim(),
      signBytes: capturedSign,
    );
  }

  Future<void> _executeSaveReply({
    required bool isUpdate,
    required String replyText,
    required Uint8List? signBytes,
  }) async {
    final detail = _currentDetail;
    if (detail == null) return;

    setState(() => _isSubmittingReply = true);

    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'P';

    final DailyReplyResponse res;
    if (isUpdate) {
      res = await AuthService.updateDailyReply(
        dailyNo: detail.dailyNo,
        csNo: detail.student.csNo,
        reply: replyText,
        signBytes: signBytes,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );
    } else {
      res = await AuthService.submitDailyReply(
        dailyNo: detail.dailyNo,
        reply: replyText,
        signBytes: signBytes!,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );
    }

    if (!mounted) return;
    setState(() => _isSubmittingReply = false);

    if (res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message.isNotEmpty
                ? res.message
                : (isUpdate ? '回簽修改成功' : '聯絡簿回簽成功'),
          ),
          backgroundColor: const Color(0xFF00A36C),
          duration: const Duration(seconds: 2),
        ),
      );
      await _fetchSelectedStudentDetail();
    } else {
      _showTipDialog(
        res.message.isNotEmpty ? res.message : '回簽送出失敗，請稍後再試。',
      );
      if (res.code == 'DAILY_ALREADY_REPLIED') {
        await _fetchSelectedStudentDetail();
      }
    }
  }

  /// 打開自訂月曆底部彈窗（Frame 89）
  Future<void> _openCalendarSheet() async {
    FocusScope.of(context).unfocus();
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return _DailyCalendarSheet(initialDate: _selectedDate);
      },
    );

    if (picked != null && !_isSameDay(picked, _selectedDate) && mounted) {
      setState(() => _selectedDate = picked);
      await _fetchDailyList();
    }
  }

  /// 依設計圖樣式打造的「確定送出?」確認彈窗
  Future<bool?> _showConfirmDialog({String? subtitle}) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: Container(
            width: 260.w,
            decoration: BoxDecoration(
              color: const Color(0xFFFDFBF7),
              borderRadius: BorderRadius.circular(14.r),
              border: Border.all(color: const Color(0xFFD6CFC7), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13.r),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 20.w,
                      vertical: 22.h,
                    ),
                    child: Column(
                      children: [
                        Text(
                          '確定送出?',
                          style: TextStyle(
                            fontSize: 18.sp,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1B2B48),
                          ),
                        ),
                        if (subtitle != null && subtitle.isNotEmpty) ...[
                          SizedBox(height: 8.h),
                          Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.sp,
                              color: const Color(0xFF5A6577),
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const Divider(
                    height: 1,
                    thickness: 1,
                    color: Color(0xFFE0DAD1),
                  ),
                  SizedBox(
                    height: 46.h,
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => Navigator.of(dialogContext).pop(false),
                            child: Container(
                              color: Colors.white,
                              alignment: Alignment.center,
                              child: Text(
                                '取消',
                                style: TextStyle(
                                  fontSize: 15.sp,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF1B2B48),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () => Navigator.of(dialogContext).pop(true),
                            child: Container(
                              color: const Color(0xFF1B2B48),
                              alignment: Alignment.center,
                              child: Text(
                                '確定',
                                style: TextStyle(
                                  fontSize: 15.sp,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  void _showTipDialog(String message) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14.r),
          ),
          title: Text(
            '提示',
            style: TextStyle(
              fontSize: 17.sp,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF1B2B48),
            ),
          ),
          content: Text(
            message,
            style: TextStyle(
              fontSize: 14.sp,
              color: const Color(0xFF333333),
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                '確定',
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF1B2B48),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 依 itemNm / itemNo 對應設計圖 13 種卡片顏色與排版
  _ItemStyleMeta _resolveItemStyle(DailyCourseItem item) {
    final name = item.itemNm;
    final no = item.itemNo;

    if (name.contains('課堂表現') || no == '0201') {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.classroomPerformance,
        groupOrder: 20,
        emoji: '🌟',
        subtitleEn: 'Classroom performance',
        headerColor: Color(0xFFD6EAFF),
        borderColor: Color(0xFFBBD9FA),
      );
    }
    if (name.contains('平時成績')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.regularGrades,
        groupOrder: 30,
        emoji: '📝',
        subtitleEn: 'Regular grades',
        headerColor: Color(0xFFC3F0D8),
        borderColor: Color(0xFFA7E3C4),
      );
    }
    if (name.contains('在校表現') || name.contains('學校表現')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.schoolBehavior,
        groupOrder: 40,
        emoji: '😊',
        subtitleEn: "Today's School Behavior",
        headerColor: Color(0xFFFAC97E),
        borderColor: Color(0xFFF3B75E),
      );
    }
    if (name.contains('作業繳交') || no == '0203') {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.assignmentSubmission,
        groupOrder: 50,
        emoji: '📥',
        subtitleEn: 'Assignment Submission',
        headerColor: Color(0xFFE6EEF9),
        borderColor: Color(0xFFD3E1F4),
      );
    }
    if (name.contains('在家複習')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.reviewTimeNumber,
        groupOrder: 60,
        emoji: '🏠',
        subtitleEn: 'At-Home Review Time',
        headerColor: Color(0xFFD9F5C7),
        borderColor: Color(0xFFC4EAA9),
      );
    }
    if (name.contains('回家功課')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.homeworkCompletion,
        groupOrder: 70,
        emoji: '🏠',
        subtitleEn: 'Homework Completion Status',
        headerColor: Color(0xFFC8F3EF),
        borderColor: Color(0xFFAEE6E0),
      );
    }
    if (name.contains('家庭作業')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.homework,
        groupOrder: 80,
        emoji: '🏠',
        subtitleEn: 'Homework',
        headerColor: Color(0xFFE5E6FF),
        borderColor: Color(0xFFD3D5FA),
      );
    }
    if (name.contains('今日發回')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.sentHomeToday,
        groupOrder: 90,
        emoji: '💌',
        subtitleEn: 'Sent Home Today',
        headerColor: Color(0xFFFCE2E0),
        borderColor: Color(0xFFF5CBC8),
      );
    }
    if (name.contains('國語進度')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.subjectProgress,
        groupOrder: 100,
        emoji: '📖',
        subtitleEn: 'Mandarin progress',
        headerColor: Color(0xFFE3F0A8),
        borderColor: Color(0xFFD2E289),
      );
    }
    if (name.contains('數學進度')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.subjectProgress,
        groupOrder: 101,
        emoji: '📐',
        subtitleEn: 'Math progress',
        headerColor: Color(0xFFE3F0A8),
        borderColor: Color(0xFFD2E289),
      );
    }
    if (name.contains('自然進度')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.subjectProgress,
        groupOrder: 102,
        emoji: '🌿',
        subtitleEn: 'Natural progress',
        headerColor: Color(0xFFE3F0A8),
        borderColor: Color(0xFFD2E289),
      );
    }
    if (name.contains('社會進度')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.subjectProgress,
        groupOrder: 103,
        emoji: '🌍',
        subtitleEn: 'Social progress',
        headerColor: Color(0xFFE3F0A8),
        borderColor: Color(0xFFD2E289),
      );
    }
    if (name.contains('其他科目進度')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.subjectProgress,
        groupOrder: 104,
        emoji: '📚',
        subtitleEn: 'Progress in other subjects',
        headerColor: Color(0xFFE3F0A8),
        borderColor: Color(0xFFD2E289),
      );
    }
    if (name.contains('聯絡事項') || name.contains('老師')) {
      return const _ItemStyleMeta(
        renderType: _DailyItemRenderType.teacherNote,
        groupOrder: 110,
        emoji: '💬',
        subtitleEn: 'Teacher Note',
        headerColor: Color(0xFFDFCBF3),
        borderColor: Color(0xFFCBB1E8),
      );
    }

    // 預設：課程進度
    return const _ItemStyleMeta(
      renderType: _DailyItemRenderType.scheduleText,
      groupOrder: 10,
      emoji: '📖',
      subtitleEn: 'Schedule',
      headerColor: Color(0xFFC7E1FF),
      borderColor: Color(0xFFB3D4FA),
    );
  }

  /// 展平並依規則排序：「不同科同類放一起」
  List<_FlattenedDailyItem> get _displayItems {
    final detail = _currentDetail;
    if (detail == null) return const [];

    final List<_FlattenedDailyItem> result = [];
    for (final course in detail.courses) {
      if (_selectedCourseNo != _allCoursesKey &&
          course.courseNo != _selectedCourseNo) {
        continue;
      }
      for (final item in course.items) {
        result.add(
          _FlattenedDailyItem(
            courseNo: course.courseNo,
            courseNm: course.courseNm,
            teacherNm: course.teacherNm,
            item: item,
          ),
        );
      }
    }

    // 依項目類型分組排序，確保不同科目的同類項目排在一起
    result.sort((a, b) {
      final styleA = _resolveItemStyle(a.item);
      final styleB = _resolveItemStyle(b.item);
      final orderCmp = styleA.groupOrder.compareTo(styleB.groupOrder);
      if (orderCmp != 0) return orderCmp;
      final itemCmp = a.item.itemNo.compareTo(b.item.itemNo);
      if (itemCmp != 0) return itemCmp;
      return a.courseNo.compareTo(b.courseNo);
    });

    return result;
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => FocusScope.of(context).unfocus(),
      child: Stack(
        children: [
          Container(
            color: const Color(0xFFF6F8FC),
            child: Column(
              children: [
                _buildTopAvatarAndDateBar(),
                Expanded(
                  child: _isLoadingList
                      ? const Center(child: CircularProgressIndicator())
                      : _listError != null
                      ? _buildErrorCard(
                    _listError!,
                    onRetry: _fetchDailyList,
                  )
                      : RefreshIndicator(
                    onRefresh: () => _fetchDailyList(),
                    child: _buildScrollableBody(),
                  ),
                ),
              ],
            ),
          ),
          if (_isSubmittingReply)
            Container(
              color: Colors.black.withOpacity(0.18),
              child: const Center(child: CircularProgressIndicator()),
            ),
        ],
      ),
    );
  }

  /// 頂部列：學生頭像切換（2位以上可切換）+ 右側日期選擇卡片
  /// 頂部列：左側學生頭像（吃剩餘寬度可橫向捲動）+ 右側日期選擇卡片（依內容完整顯示不截斷）
  Widget _buildTopAvatarAndDateBar() {
    final bool isToday = _isSameDay(_selectedDate, DateTime.now());
    final String dateTitle =
        '${_selectedDate.year}年${_selectedDate.month}月${_selectedDate.day}日';
    final String weekdaySub =
        '${_weekdayChinese(_selectedDate.weekday)}${isToday ? ' (今天)' : ''}';

    return MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: const TextScaler.linear(1.0),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 10.h),
        child: Row(
          children: <Widget>[
            // 左側：學生頭像列（使用 Expanded 佔用剩餘寬度，多位小朋友時橫向捲動）
            if (_students.isNotEmpty) ...[
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: List<Widget>.generate(_students.length, (int index) {
                      final DailyStudentOverview student = _students[index];
                      final bool isSelected = _selectedStudentIndex == index;
                      final List<Color> colors =
                      _avatarGradients[index % _avatarGradients.length];
                      final double avatarSize =
                      _students.length > 1 && isSelected ? 44.w : 38.w;
                      final String shortName = student.csNm.isNotEmpty
                          ? (student.csNm.length > 2
                          ? student.csNm.substring(student.csNm.length - 2)
                          : student.csNm)
                          : '生';

                      return Padding(
                        padding: EdgeInsets.only(right: 8.w),
                        child: GestureDetector(
                          onTap: () {
                            if (_selectedStudentIndex == index) return;
                            setState(() => _selectedStudentIndex = index);
                            _fetchSelectedStudentDetail();
                          },
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Stack(
                                clipBehavior: Clip.none,
                                children: <Widget>[
                                  AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    width: avatarSize,
                                    height: avatarSize,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: colors,
                                      ),
                                      border: Border.all(
                                        color: isSelected
                                            ? const Color(0xFF1B2B48)
                                            : Colors.white,
                                        width: isSelected ? 2.4 : 1.5,
                                      ),
                                      boxShadow: <BoxShadow>[
                                        BoxShadow(
                                          color: Colors.black.withOpacity(
                                            isSelected ? 0.14 : 0.06,
                                          ),
                                          blurRadius: 6,
                                          offset: const Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      shortName,
                                      style: TextStyle(
                                        fontSize: isSelected ? 12.sp : 11.sp,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  // 未讀紅點
                                  if (student.status == 'U')
                                    Positioned(
                                      right: -1,
                                      top: -1,
                                      child: Container(
                                        width: 11.w,
                                        height: 11.w,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFFF4D4F),
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 1.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              SizedBox(height: 3.h),
                              Text(
                                student.csNm,
                                style: TextStyle(
                                  fontSize: 10.sp,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                  color: isSelected
                                      ? const Color(0xFF1B2B48)
                                      : const Color(0xFF8C96A5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              SizedBox(width: 8.w),
              // 右側：日期卡片依文字自然寬度顯示，不會被截斷
              _buildDateSelectorCard(
                dateTitle: dateTitle,
                weekdaySub: weekdaySub,
                expandToFullWidth: false,
              ),
            ] else
            // 無學生資料時，日期卡片撐滿整列
              Expanded(
                child: _buildDateSelectorCard(
                  dateTitle: dateTitle,
                  weekdaySub: weekdaySub,
                  expandToFullWidth: true,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 日期選擇卡片
  Widget _buildDateSelectorCard({
    required String dateTitle,
    required String weekdaySub,
    required bool expandToFullWidth,
  }) {
    final Widget textColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(
          dateTitle,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF1B2B48),
          ),
        ),
        Text(
          weekdaySub,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            fontSize: 10.sp,
            color: const Color(0xFF8C96A5),
          ),
        ),
      ],
    );

    return GestureDetector(
      onTap: _openCalendarSheet,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14.r),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize:
          expandToFullWidth ? MainAxisSize.max : MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 28.w,
              height: 28.w,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1F1),
                borderRadius: BorderRadius.circular(8.r),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.calendar_today_rounded,
                size: 15.sp,
                color: const Color(0xFFD9534F),
              ),
            ),
            SizedBox(width: 8.w),
            if (expandToFullWidth)
              Expanded(child: textColumn)
            else
              textColumn,
            SizedBox(width: 4.w),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18.sp,
              color: const Color(0xFF8C96A5),
            ),
          ],
        ),
      ),
    );
  }


  Widget _buildScrollableBody() {
    if (_students.isEmpty) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 32.h),
        child: _buildEmptyDailyPlaceholder('今日尚無聯絡簿資料'),
      );
    }

    if (_isLoadingDetail) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_detailError != null) {
      return _buildErrorCard(
        _detailError!,
        onRetry: _fetchSelectedStudentDetail,
      );
    }

    final detail = _currentDetail;
    if (detail == null) {
      final studentNm = _students[_selectedStudentIndex].csNm;
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 32.h),
        child: _buildEmptyDailyPlaceholder('$studentNm 今日尚無聯絡簿資料'),
      );
    }

    final displayItems = _displayItems;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(16.w, 4.h, 16.w, 28.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. 頂部簽名提醒 / 回簽狀態橫幅
          _buildSignStatusBanner(detail),
          SizedBox(height: 12.h),

          // 2. 課程篩選頁籤（全部 / 各科）
          _buildCourseFilterTabs(detail.courses),
          SizedBox(height: 14.h),

          // 3. 聯絡簿各類項目卡片
          if (displayItems.isEmpty)
            _buildEmptyDailyPlaceholder('此科目尚無聯絡簿項目')
          else
            ...displayItems.map(
                  (entry) => Padding(
                padding: EdgeInsets.only(bottom: 12.h),
                child: _buildDailyItemCard(entry),
              ),
            ),

          SizedBox(height: 4.h),

          // 4. 家長回覆卡片
          _buildParentReplyCard(detail),
          SizedBox(height: 12.h),

          // 5. 家長簽名卡片
          _buildParentSignatureCard(detail),
          SizedBox(height: 16.h),
        ],
      ),
    );
  }

  /// 頂部藍色簽名提醒橫幅（Frame 57）
  Widget _buildSignStatusBanner(DailyDetailResponse detail) {
    final info = detail.replyInfo;

    if (!info.replied) {
      return Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFC7E0FF), Color(0xFF9AC5FF)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16.r),
        ),
        child: Row(
          children: [
            Text('🔔', style: TextStyle(fontSize: 22.sp)),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '請記得簽名確認',
                    style: TextStyle(
                      fontSize: 14.sp,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1F4A9A),
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    '老師已填寫今日聯絡簿',
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: const Color(0xFF42639B),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 8.w),
            GestureDetector(
              onTap: _openSignatureModal,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 7.h),
                decoration: BoxDecoration(
                  color: const Color(0xFF3E7BFA),
                  borderRadius: BorderRadius.circular(12.r),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF3E7BFA).withOpacity(0.28),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Text(
                  '立即簽名',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    // 已回簽狀態
    final signerName = info.userNm ?? '家長';
    final replyTimeText = _formatShortTime(info.updateAt ?? info.replyAt);
    final editableUntilText = _formatShortTime(info.editableUntil);
    final bool canEdit = info.isMine && info.editable;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFDDF6EA), Color(0xFFC3EEDB)],
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
        ),
        borderRadius: BorderRadius.circular(16.r),
      ),
      child: Row(
        children: [
          Icon(
            Icons.verified_rounded,
            size: 24.sp,
            color: const Color(0xFF00995C),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '已由 $signerName 完成回簽',
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF0F6B46),
                  ),
                ),
                SizedBox(height: 2.h),
                Text(
                  canEdit && editableUntilText.isNotEmpty
                      ? '可於 $editableUntilText 前修改'
                      : (replyTimeText.isNotEmpty
                      ? '回簽時間：$replyTimeText'
                      : '已完成回簽確認'),
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: const Color(0xFF2D7A5B),
                  ),
                ),
              ],
            ),
          ),
          if (canEdit) ...[
            SizedBox(width: 8.w),
            GestureDetector(
              onTap: _openSignatureModal,
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
                decoration: BoxDecoration(
                  color: const Color(0xFF00A36C),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Text(
                  '修改簽名',
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 科目篩選橫向膠囊列（全部 / 英文 / 數學 ...）
  Widget _buildCourseFilterTabs(List<DailyCourseDetail> courses) {
    final List tabs = [
    {'id': _allCoursesKey, 'label': '全部'},
    ...courses.map((c) => {'id': c.courseNo, 'label': c.courseNm}),
    ];

    return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
    children: tabs.map((tab) {
    final isSelected = _selectedCourseNo == tab['id'];
    return Padding(
    padding: EdgeInsets.only(right: 8.w),
    child: GestureDetector(
    onTap: () {
    if (_selectedCourseNo == tab['id']) return;
    setState(() => _selectedCourseNo = tab['id']!);
    },
    child: Container(
    constraints: BoxConstraints(minWidth: 66.w),
    padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 7.h),
    decoration: BoxDecoration(
    color: isSelected
    ? const Color(0xFF5B8DEF)
        : const Color(0xFFC4C8D0),
    borderRadius: BorderRadius.circular(10.r),
    ),
    alignment: Alignment.center,
    child: Text(
    tab['label']!,
    style: TextStyle(
    fontSize: 13.sp,
    fontWeight: FontWeight.w700,
    color: Colors.white,
    ),
    ),
    ),
    ),
    );
    }).toList(),
    ),
    );
  }

  /// 單一聯絡簿項目卡片（依設計圖分類渲染，點擊可開啟詳細內容）
  Widget _buildDailyItemCard(_FlattenedDailyItem entry) {
    final meta = _resolveItemStyle(entry.item);
    final bool showCoursePrefix =
        _selectedCourseNo == _allCoursesKey && entry.courseNm.isNotEmpty;
    final String cardTitle = showCoursePrefix
        ? '${entry.courseNm}${entry.item.itemNm}'
        : entry.item.itemNm;

    return GestureDetector(
      onTap: () => _showItemDetailSheet(entry, meta),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: meta.borderColor, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15.r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 彩色卡片標頭
              Container(
                width: double.infinity,
                color: meta.headerColor,
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 9.h),
                child: Row(
                  children: [
                    Text(meta.emoji, style: TextStyle(fontSize: 15.sp)),
                    SizedBox(width: 6.w),
                    Flexible(
                      child: Text(
                        cardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1B2B48),
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Text(
                      meta.subtitleEn,
                      style: TextStyle(
                        fontSize: 10.sp,
                        color: const Color(0xFF5A6577),
                      ),
                    ),
                    const Spacer(),
                    if (entry.teacherNm.isNotEmpty)
                      Text(
                        entry.teacherNm,
                        style: TextStyle(
                          fontSize: 10.sp,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF475569),
                        ),
                      ),
                  ],
                ),
              ),

              // 卡片內容區
              Padding(
                padding: EdgeInsets.all(14.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildItemBodyContent(entry.item, meta.renderType),

                    // 照片縮圖（若有）
                    if (entry.item.photos.isNotEmpty) ...[
                      SizedBox(height: 10.h),
                      _buildPhotoStrip(entry.item.photos),
                    ],

                    // 外部連結（若有）
                    if (entry.item.urls.isNotEmpty) ...[
                      SizedBox(height: 10.h),
                      _buildUrlChips(entry.item.urls),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 依不同項目類型渲染內容本體
  Widget _buildItemBodyContent(
      DailyCourseItem item,
      _DailyItemRenderType type,
      ) {
    final text = item.dataText;

    switch (type) {
      case _DailyItemRenderType.classroomPerformance:
        return _buildThreeOptionCircles(
          options: const [
            {'label': '傑出', 'emoji': '🏆', 'match': '傑出'},
            {'label': '佳', 'emoji': '👍', 'match': '佳'},
            {'label': '再加油!', 'emoji': '💪', 'match': '加油|加強'},
          ],
          rawValue: text,
          activeColor: const Color(0xFF5B9BF8),
        );

      case _DailyItemRenderType.regularGrades:
        return _buildThreeOptionCircles(
          options: const [
            {'label': '優等', 'emoji': '🏆', 'match': '優'},
            {'label': '佳', 'emoji': '👍', 'match': '佳'},
            {'label': '需加強', 'emoji': '💪', 'match': '加強|加油'},
          ],
          rawValue: text,
          activeColor: const Color(0xFF39B97A),
          showExtraTextIfUnmatched: true,
        );

      case _DailyItemRenderType.schoolBehavior:
        return _buildThreeOptionCircles(
          options: const [
            {'label': '非常棒', 'emoji': '🏆', 'match': '非常棒|棒|傑出'},
            {'label': '佳', 'emoji': '👍', 'match': '佳'},
            {'label': '需要更加油', 'emoji': '💪', 'match': '加油|加強'},
          ],
          rawValue: text,
          activeColor: const Color(0xFFF5A623),
        );

      case _DailyItemRenderType.reviewTimeNumber:
        final minutes = RegExp(r'\d+').firstMatch(text)?.group(0) ?? text;
        return Row(
          children: [
            Text(
              '在家複習時間',
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1E1E1E),
              ),
            ),
            SizedBox(width: 10.w),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 5.h),
              decoration: BoxDecoration(
                color: const Color(0xFFE5F7D9),
                borderRadius: BorderRadius.circular(12.r),
              ),
              child: Text(
                minutes.isNotEmpty ? minutes : '0',
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF2B6E1F),
                ),
              ),
            ),
            SizedBox(width: 10.w),
            Text(
              '分鐘',
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1E1E1E),
              ),
            ),
          ],
        );

      case _DailyItemRenderType.homework:
        final isIncomplete =
            text.contains('未完成') || text.contains('尚未') || text == '否';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildStatusPill(
              label: isIncomplete ? '❌ 尚未完成' : '✅ 完成了!',
              bgColor: isIncomplete
                  ? const Color(0xFFFF7A1A)
                  : const Color(0xFFEDF0FF),
              textColor: isIncomplete ? Colors.white : const Color(0xFF1B2B48),
            ),
            if (text.isNotEmpty &&
                text != '完成' &&
                text != '完成了' &&
                text != '完成了!' &&
                text != '未完成' &&
                text != '尚未完成') ...[
              SizedBox(height: 8.h),
              Text(
                text,
                style: TextStyle(
                  fontSize: 13.sp,
                  color: const Color(0xFF334155),
                  height: 1.45,
                ),
              ),
            ],
          ],
        );

      case _DailyItemRenderType.homeworkCompletion:
        final isIncomplete = text.contains('未完成') || text == '否';
        final isOther = text.contains('其他');
        return _buildStatusPill(
          label: isIncomplete
              ? '❌ 未完成'
              : (isOther ? text : '✅ 已完成!'),
          bgColor: isIncomplete
              ? const Color(0xFFFF7A1A)
              : (isOther
              ? const Color(0xFFFFF3C4)
              : const Color(0xFFD9F7F4)),
          textColor: isIncomplete ? Colors.white : const Color(0xFF1B2B48),
        );

      case _DailyItemRenderType.assignmentSubmission:
        final isSubmitted = text == '是' ||
            text.contains('有繳交') ||
            text.contains('已繳') ||
            (!text.contains('未') && text != '否' && text.isNotEmpty);
        return Container(
          width: double.infinity,
          padding: EdgeInsets.symmetric(vertical: 10.h),
          decoration: BoxDecoration(
            color: isSubmitted
                ? const Color(0xFFEBF3FE)
                : const Color(0xFFFFECCE),
            borderRadius: BorderRadius.circular(12.r),
          ),
          alignment: Alignment.center,
          child: Text(
            isSubmitted ? '✅ 有繳交' : '❌ 未繳交',
            style: TextStyle(
              fontSize: 13.sp,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1B2B48),
            ),
          ),
        );

      case _DailyItemRenderType.sentHomeToday:
        final tags = text
            .split(RegExp(r'[,、，/\s]+'))
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (tags.isEmpty) {
          return Text(
            '無發回項目',
            style: TextStyle(fontSize: 13.sp, color: const Color(0xFF94A3B8)),
          );
        }
        return Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: tags
              .map(
                (t) => _buildStatusPill(
              label: '✅ $t',
              bgColor: const Color(0xFFFDF2F2),
              textColor: const Color(0xFF1B2B48),
            ),
          )
              .toList(),
        );

      case _DailyItemRenderType.scheduleText:
      case _DailyItemRenderType.subjectProgress:
      case _DailyItemRenderType.teacherNote:
        return Text(
          text.isNotEmpty ? text : '（無內容）',
          style: TextStyle(
            fontSize: 13.sp,
            color: text.isNotEmpty
                ? const Color(0xFF263238)
                : const Color(0xFF9AA4B2),
            height: 1.5,
          ),
        );
    }
  }

  Widget _buildThreeOptionCircles({
    required List options,
    required String rawValue,
    required Color activeColor,
    bool showExtraTextIfUnmatched = false,
  }) {
    int selectedIndex = -1;
    for (int i = 0; i < options.length; i++) {
      final patterns = options[i]['match']!.split('|');
      if (patterns.any((p) => rawValue.contains(p))) {
        selectedIndex = i;
        break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(options.length, (i) {
            final opt = options[i];
            final isSelected = selectedIndex == i;
            return Column(
              children: [
                Container(
                  width: 44.w,
                  height: 44.w,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isSelected
                        ? activeColor.withOpacity(0.22)
                        : const Color(0xFFF2F3F5),
                    border: Border.all(
                      color: isSelected
                          ? activeColor
                          : const Color(0xFFE0E4EA),
                      width: isSelected ? 2 : 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    opt['emoji']!,
                    style: TextStyle(fontSize: 20.sp),
                  ),
                ),
                SizedBox(height: 6.h),
                Text(
                  opt['label']!,
                  style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight:
                    isSelected ? FontWeight.w800 : FontWeight.w500,
                    color: isSelected
                        ? const Color(0xFF1B2B48)
                        : const Color(0xFF8C96A5),
                  ),
                ),
              ],
            );
          }),
        ),
        if (rawValue.isNotEmpty &&
            (showExtraTextIfUnmatched || selectedIndex == -1)) ...[
          SizedBox(height: 10.h),
          Text(
            rawValue,
            style: TextStyle(
              fontSize: 12.sp,
              color: const Color(0xFF475569),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStatusPill({
    required String label,
    required Color bgColor,
    required Color textColor,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 6.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12.sp,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }

  /// 項目附圖縮圖列
  Widget _buildPhotoStrip(List<DailyPhotoItem> photos) {
    return SizedBox(
      height: 76.w,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photos.length,
        separatorBuilder: (_, __) => SizedBox(width: 8.w),
        itemBuilder: (context, index) {
          final photo = photos[index];
          final fullUrl = _resolveFullUrl(photo.photoLink);
          return GestureDetector(
            onTap: () => _showPhotoViewer(fullUrl, photo.photoNm),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10.r),
              child: Container(
                width: 76.w,
                height: 76.w,
                color: const Color(0xFFF1F5F9),
                child: fullUrl.isNotEmpty
                    ? Image.network(
                  fullUrl,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.broken_image_outlined,
                    color: Color(0xFF94A3B8),
                  ),
                )
                    : const Icon(
                  Icons.image_outlined,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 項目參考連結膠囊列
  Widget _buildUrlChips(List<DailyUrlItem> urls) {
    return Wrap(
      spacing: 8.w,
      runSpacing: 6.h,
      children: urls.map((u) {
        return GestureDetector(
          onTap: () {
            Clipboard.setData(ClipboardData(text: u.urlLink));
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('已複製連結：${u.urlLink}'),
                duration: const Duration(seconds: 2),
              ),
            );
          },
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF4FF),
              borderRadius: BorderRadius.circular(10.r),
              border: Border.all(color: const Color(0xFFCFE0FF)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.link_rounded,
                  size: 14.sp,
                  color: const Color(0xFF2F5FB8),
                ),
                SizedBox(width: 4.w),
                Flexible(
                  child: Text(
                    u.urlNm.isNotEmpty ? u.urlNm : u.urlLink,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF2F5FB8),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  /// 點擊卡片檢視單項完整詳細內容
  void _showItemDetailSheet(_FlattenedDailyItem entry, _ItemStyleMeta meta) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.80,
          ),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: 10.h),
                Container(
                  width: 38.w,
                  height: 4.h,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD6DCE5),
                    borderRadius: BorderRadius.circular(4.r),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(20.w, 14.h, 14.w, 10.h),
                  child: Row(
                    children: [
                      Text(meta.emoji, style: TextStyle(fontSize: 20.sp)),
                      SizedBox(width: 8.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${entry.courseNm} · ${entry.item.itemNm}',
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.w800,
                                color: const Color(0xFF1B2B48),
                              ),
                            ),
                            if (entry.teacherNm.isNotEmpty)
                              Text(
                                '任課老師：${entry.teacherNm}',
                                style: TextStyle(
                                  fontSize: 12.sp,
                                  color: const Color(0xFF8C96A5),
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(20.w),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildItemBodyContent(entry.item, meta.renderType),
                        if (entry.item.photos.isNotEmpty) ...[
                          SizedBox(height: 16.h),
                          Text(
                            '相關照片 (${entry.item.photos.length})',
                            style: TextStyle(
                              fontSize: 13.sp,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF475569),
                            ),
                          ),
                          SizedBox(height: 8.h),
                          _buildPhotoStrip(entry.item.photos),
                        ],
                        if (entry.item.urls.isNotEmpty) ...[
                          SizedBox(height: 16.h),
                          Text(
                            '參考連結（點擊複製）',
                            style: TextStyle(
                              fontSize: 13.sp,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF475569),
                            ),
                          ),
                          SizedBox(height: 8.h),
                          _buildUrlChips(entry.item.urls),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showPhotoViewer(String imageUrl, String title) {
    if (imageUrl.isEmpty) return;
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.black,
          insetPadding: EdgeInsets.all(14.w),
          child: Stack(
            children: [
              InteractiveViewer(
                child: Center(
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        '圖片載入失敗',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                left: 12,
                right: 48,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.sp,
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(dialogContext),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// 家長回覆卡片（對應設計圖暖黃標頭卡片）
  Widget _buildParentReplyCard(DailyDetailResponse detail) {
    final info = detail.replyInfo;
    final bool canEdit = _canSignOrEdit;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFF3E2AF), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15.r),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              color: const Color(0xFFFDF2CE),
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 9.h),
              child: Row(
                children: [
                  Text('💬', style: TextStyle(fontSize: 15.sp)),
                  SizedBox(width: 6.w),
                  Text(
                    '家長回覆',
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1B2B48),
                    ),
                  ),
                  SizedBox(width: 6.w),
                  Text(
                    'Your Reply',
                    style: TextStyle(
                      fontSize: 10.sp,
                      color: const Color(0xFF8C7B48),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.all(14.w),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  TextField(
                    controller: _replyController,
                    focusNode: _replyFocusNode,
                    enabled: canEdit,
                    maxLines: 3,
                    minLines: 2,
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: const Color(0xFF1E1E1E),
                    ),
                    decoration: InputDecoration(
                      hintText: canEdit ? '給老師的留言…（選填）' : '無留言內容',
                      hintStyle: TextStyle(
                        fontSize: 13.sp,
                        color: const Color(0xFFB5A98A),
                      ),
                      filled: true,
                      fillColor: const Color(0xFFFFFBF0),
                      contentPadding: EdgeInsets.all(12.w),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12.r),
                        borderSide:
                        const BorderSide(color: Color(0xFFF3E6BE)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12.r),
                        borderSide:
                        const BorderSide(color: Color(0xFFF3E6BE)),
                      ),
                      disabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12.r),
                        borderSide:
                        const BorderSide(color: Color(0xFFF3ECE0)),
                      ),
                    ),
                  ),
                  // 若本人已回簽且在 2 小時內，提供只更新文字的按鈕
                  if (info.replied && info.isMine && info.editable) ...[
                    SizedBox(height: 8.h),
                    TextButton(
                      onPressed: _submitReplyTextOnly,
                      style: TextButton.styleFrom(
                        backgroundColor: const Color(0xFFFFF3C8),
                        padding: EdgeInsets.symmetric(
                          horizontal: 14.w,
                          vertical: 6.h,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10.r),
                        ),
                      ),
                      child: Text(
                        '更新留言',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF8A6500),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 家長簽名卡片（對應設計圖藍色標頭卡片）
  Widget _buildParentSignatureCard(DailyDetailResponse detail) {
    final info = detail.replyInfo;
    final signFullUrl =
    info.signLink != null ? _resolveFullUrl(info.signLink!) : '';
    final bool canSign = _canSignOrEdit;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16.r),
        border: Border.all(color: const Color(0xFFACD4FB), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15.r),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              color: const Color(0xFF8BC4FA),
              padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 9.h),
              child: Row(
                children: [
                  Text('✍️', style: TextStyle(fontSize: 15.sp)),
                  SizedBox(width: 6.w),
                  Text(
                    '家長簽名',
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1B2B48),
                    ),
                  ),
                  SizedBox(width: 6.w),
                  Text(
                    'Parent Signature',
                    style: TextStyle(
                      fontSize: 10.sp,
                      color: const Color(0xFF284D7B),
                    ),
                  ),
                  const Spacer(),
                  if (info.replied && info.userNm != null)
                    Text(
                      info.userNm!,
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1B2B48),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.all(14.w),
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    height: 92.h,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF6FAFF),
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(
                        color: const Color(0xFFC5DDFB),
                        width: 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: signFullUrl.isNotEmpty
                        ? Padding(
                      padding: EdgeInsets.all(8.w),
                      child: Image.network(
                        signFullUrl,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => Text(
                          '已完成簽名',
                          style: TextStyle(
                            fontSize: 13.sp,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    )
                        : Text(
                      '尚未簽名',
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: const Color(0xFF9AA4B2),
                      ),
                    ),
                  ),
                  if (canSign) ...[
                    SizedBox(height: 12.h),
                    GestureDetector(
                      onTap: _openSignatureModal,
                      child: Container(
                        width: double.infinity,
                        height: 44.h,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color(0xFF7EB0E8),
                              Color(0xFF3E6EC0),
                              Color(0xFF1F4A9A),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(12.r),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF1F4A9A).withOpacity(0.22),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          info.replied ? '🖊️ 修改簽名' : '🖊️ 點此簽名',
                          style: TextStyle(
                            fontSize: 14.sp,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyDailyPlaceholder(String message) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 48.h, horizontal: 20.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
      ),
      child: Column(
        children: [
          Icon(
            Icons.menu_book_rounded,
            size: 42.sp,
            color: const Color(0xFFCBD5E1),
          ),
          SizedBox(height: 10.h),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.sp,
              color: const Color(0xFF94A3B8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(String message, {required VoidCallback onRetry}) {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 28.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.sp, color: const Color(0xFF64748B)),
            ),
            SizedBox(height: 14.h),
            ElevatedButton(
              onPressed: onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B2B48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12.r),
                ),
              ),
              child: const Text('重新載入', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// 底部彈窗 1：家長簽名（預設簽名 / 自行簽名）
// =========================================================================

class _ParentSignatureSheet extends StatefulWidget {
  final String defaultSignUrl;
  final String signerLabel;

  const _ParentSignatureSheet({
    required this.defaultSignUrl,
    required this.signerLabel,
  });

  @override
  State<_ParentSignatureSheet> createState() => _ParentSignatureSheetState();
}

class _ParentSignatureSheetState extends State<_ParentSignatureSheet> {
  // 0 = 預設簽名, 1 = 自行簽名
  int _tabIndex = 1;
  final List<List<Offset>> _strokes = <List<Offset>>[];
  final GlobalKey _padKey = GlobalKey();
  bool _isExporting = false;

  bool get _hasDrawn => _strokes.any((s) => s.isNotEmpty);
  bool get _hasDefaultSign => widget.defaultSignUrl.isNotEmpty;

  Future<void> _onConfirm() async {
    if (_isExporting) return;

    if (_tabIndex == 0) {
      if (!_hasDefaultSign) return;
      setState(() => _isExporting = true);
      try {
        final response = await http
            .get(Uri.parse(widget.defaultSignUrl))
            .timeout(const Duration(seconds: 15));
        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          if (mounted) Navigator.pop(context, response.bodyBytes);
          return;
        }
      } catch (_) {}
      if (mounted) {
        setState(() => _isExporting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('無法載入預設簽名檔，請改用「自行簽名」。')),
        );
      }
      return;
    }

    if (!_hasDrawn) return;
    setState(() => _isExporting = true);
    try {
      final boundary =
      _padKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary != null) {
        final ui.Image image = await boundary.toImage(pixelRatio: 2.0);
        final ByteData? byteData =
        await image.toByteData(format: ui.ImageByteFormat.png);
        if (byteData != null && mounted) {
          Navigator.pop(context, byteData.buffer.asUint8List());
          return;
        }
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _isExporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('簽名匯出失敗，請重試。')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool canConfirm =
        !_isExporting && (_tabIndex == 0 ? _hasDefaultSign : _hasDrawn);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 22.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 頂部拖曳條
              Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: const Color(0xFFD6DCE5),
                  borderRadius: BorderRadius.circular(4.r),
                ),
              ),
              SizedBox(height: 16.h),

              // 標題列
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '家長簽名',
                        style: TextStyle(
                          fontSize: 18.sp,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF1B2B48),
                        ),
                      ),
                      SizedBox(height: 2.h),
                      Text(
                        '選擇簽名方式',
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: const Color(0xFF8C96A5),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 32.w,
                      height: 32.w,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close,
                        size: 18.sp,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16.h),

              // 切換列：預設簽名 / 自行簽名
              Container(
                padding: EdgeInsets.all(4.w),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3EFE8),
                  borderRadius: BorderRadius.circular(14.r),
                ),
                child: Row(
                  children: [
                    _buildModeTab(index: 0, label: '🖋️ 預設簽名'),
                    _buildModeTab(index: 1, label: '✍️ 自行簽名'),
                  ],
                ),
              ),
              SizedBox(height: 16.h),

              if (_tabIndex == 1) ...[
                // 手寫畫布
                Container(
                  width: double.infinity,
                  height: 180.h,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7FAFF),
                    borderRadius: BorderRadius.circular(16.r),
                    border: Border.all(
                      color: const Color(0xFFC5DDFB),
                      width: 1.2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(15.r),
                    child: GestureDetector(
                      onPanStart: (details) {
                        setState(() {
                          _strokes.add(<Offset>[details.localPosition]);
                        });
                      },
                      onPanUpdate: (details) {
                        setState(() {
                          if (_strokes.isEmpty) {
                            _strokes.add(<Offset>[details.localPosition]);
                          } else {
                            _strokes.last.add(details.localPosition);
                          }
                        });
                      },
                      child: RepaintBoundary(
                        key: _padKey,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Container(color: Colors.white),
                            if (!_hasDrawn)
                              Center(
                                child: Text(
                                  '在此處簽名…',
                                  style: TextStyle(
                                    fontSize: 14.sp,
                                    color: const Color(0xFFCBD5E1),
                                  ),
                                ),
                              ),
                            CustomPaint(
                              painter: _SignatureCanvasPainter(_strokes),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: 12.h),

                // 清除重寫按鈕
                GestureDetector(
                  onTap: () {
                    setState(() => _strokes.clear());
                  },
                  child: Container(
                    width: double.infinity,
                    height: 40.h,
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F1),
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(color: const Color(0xFFFAD2D2)),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '🗑️ 清除重寫',
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFD9534F),
                      ),
                    ),
                  ),
                ),
              ] else ...[
                // 預設簽名預覽區
                Container(
                  width: double.infinity,
                  height: 120.h,
                  padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 12.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBF2),
                    borderRadius: BorderRadius.circular(16.r),
                    border: Border.all(
                      color: const Color(0xFFE7DEC8),
                      width: 1.2,
                    ),
                  ),
                  child: _hasDefaultSign
                      ? Row(
                    children: [
                      Expanded(
                        child: Image.network(
                          widget.defaultSignUrl,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(
                              '預設簽名圖片載入失敗',
                              style: TextStyle(
                                fontSize: 13.sp,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(width: 10.w),
                      Text(
                        widget.signerLabel,
                        style: TextStyle(
                          fontSize: 12.sp,
                          color: const Color(0xFF8C7B65),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  )
                      : Center(
                    child: Text(
                      '尚未設定預設簽名，請至設定頁建立\n或切換至「自行簽名」手寫簽署',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.sp,
                        color: const Color(0xFF8C96A5),
                        height: 1.5,
                      ),
                    ),
                  ),
                ),
              ],

              SizedBox(height: 16.h),

              // 確認簽名按鈕
              GestureDetector(
                onTap: canConfirm ? _onConfirm : null,
                child: Container(
                  width: double.infinity,
                  height: 48.h,
                  decoration: BoxDecoration(
                    gradient: canConfirm
                        ? const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFF7EB0E8),
                        Color(0xFF3E6EC0),
                        Color(0xFF1F4A9A),
                      ],
                    )
                        : null,
                    color: canConfirm ? null : const Color(0xFFD9DCE2),
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  alignment: Alignment.center,
                  child: _isExporting
                      ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                      : Text(
                    '確認簽名',
                    style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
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

  Widget _buildModeTab({required int index, required String label}) {
    final isSelected = _tabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _tabIndex = index),
        child: Container(
          height: 36.h,
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(11.r),
            boxShadow: isSelected
                ? [
              BoxShadow(
                color: Colors.black.withOpacity(0.06),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ]
                : null,
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.sp,
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
              color: isSelected
                  ? const Color(0xFF834513)
                  : const Color(0xFF8C857A),
            ),
          ),
        ),
      ),
    );
  }
}

class _SignatureCanvasPainter extends CustomPainter {
  final List<List<Offset>> strokes;

  _SignatureCanvasPainter(this.strokes);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1B2B48)
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;

    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.6, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
      } else {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (int i = 1; i < stroke.length; i++) {
          path.lineTo(stroke[i].dx, stroke[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SignatureCanvasPainter oldDelegate) => true;
}

// =========================================================================
// 底部彈窗 2：點選日期月曆（Frame 89）
// =========================================================================

class _DailyCalendarSheet extends StatefulWidget {
  final DateTime initialDate;

  const _DailyCalendarSheet({required this.initialDate});

  @override
  State<_DailyCalendarSheet> createState() => _DailyCalendarSheetState();
}

class _DailyCalendarSheetState extends State<_DailyCalendarSheet> {
  late DateTime _displayMonth;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    _selected = DateTime(
      widget.initialDate.year,
      widget.initialDate.month,
      widget.initialDate.day,
    );
    _displayMonth = DateTime(_selected.year, _selected.month, 1);
  }

  void _changeMonth(int delta) {
    setState(() {
      _displayMonth = DateTime(
        _displayMonth.year,
        _displayMonth.month + delta,
        1,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    final int firstWeekdaySundayZero = _displayMonth.weekday % 7;
    final int daysInMonth =
        DateTime(_displayMonth.year, _displayMonth.month + 1, 0).day;
    final int totalCells = firstWeekdaySundayZero + daysInMonth;

    const weekHeaders = ['日', '一', '二', '三', '四', '五', '六'];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(18.w, 12.h, 18.w, 22.h),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40.w,
                height: 4.h,
                decoration: BoxDecoration(
                  color: const Color(0xFFD6DCE5),
                  borderRadius: BorderRadius.circular(4.r),
                ),
              ),
              SizedBox(height: 16.h),

              // 頂部控制列：關閉 / < 2026 • 8月 > / 今日
              Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 30.w,
                      height: 30.w,
                      decoration: const BoxDecoration(
                        color: Color(0xFFF1F5F9),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close,
                        size: 16.sp,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => _changeMonth(-1),
                    child: Container(
                      width: 28.w,
                      height: 28.w,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEEF4FF),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.chevron_left,
                        size: 18.sp,
                        color: const Color(0xFF3E7BFA),
                      ),
                    ),
                  ),
                  SizedBox(width: 14.w),
                  Text(
                    '${_displayMonth.year} • ${_displayMonth.month}月',
                    style: TextStyle(
                      fontSize: 16.sp,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1B2B48),
                    ),
                  ),
                  SizedBox(width: 14.w),
                  GestureDetector(
                    onTap: () => _changeMonth(1),
                    child: Container(
                      width: 28.w,
                      height: 28.w,
                      decoration: const BoxDecoration(
                        color: Color(0xFFEEF4FF),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.chevron_right,
                        size: 18.sp,
                        color: const Color(0xFF3E7BFA),
                      ),
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.pop(context, today),
                    child: Container(
                      padding:
                      EdgeInsets.symmetric(horizontal: 12.w, vertical: 5.h),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14.r),
                        border: Border.all(
                          color: const Color(0xFF5B8DEF),
                          width: 1.2,
                        ),
                      ),
                      child: Text(
                        '今日',
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF3E7BFA),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16.h),

              // 星期列
              Row(
                children: List.generate(7, (i) {
                  final Color labelColor = i == 0
                      ? const Color(0xFFE55353)
                      : (i == 6
                      ? const Color(0xFF3E7BFA)
                      : const Color(0xFF8C96A5));
                  return Expanded(
                    child: Center(
                      child: Text(
                        weekHeaders[i],
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w700,
                          color: labelColor,
                        ),
                      ),
                    ),
                  );
                }),
              ),
              SizedBox(height: 10.h),

              // 日期格線
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: totalCells,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 6,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1.1,
                ),
                itemBuilder: (context, index) {
                  if (index < firstWeekdaySundayZero) {
                    return const SizedBox.shrink();
                  }
                  final int day = index - firstWeekdaySundayZero + 1;
                  final cellDate =
                  DateTime(_displayMonth.year, _displayMonth.month, day);
                  final bool isSelected = cellDate.year == _selected.year &&
                      cellDate.month == _selected.month &&
                      cellDate.day == _selected.day;
                  final bool isToday = cellDate.year == today.year &&
                      cellDate.month == today.month &&
                      cellDate.day == today.day;
                  final int col = index % 7;

                  Color textColor;
                  if (isSelected) {
                    textColor = Colors.white;
                  } else if (col == 0) {
                    textColor = const Color(0xFFE55353);
                  } else if (col == 6) {
                    textColor = const Color(0xFF3E7BFA);
                  } else {
                    textColor = const Color(0xFF1E1E1E);
                  }

                  return GestureDetector(
                    onTap: () => Navigator.pop(context, cellDate),
                    child: Center(
                      child: Container(
                        width: 34.w,
                        height: 34.w,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? const Color(0xFF6BB5F9)
                              : Colors.transparent,
                          border: !isSelected && isToday
                              ? Border.all(
                            color: const Color(0xFF6BB5F9),
                            width: 1.4,
                          )
                              : null,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '$day',
                          style: TextStyle(
                            fontSize: 13.sp,
                            fontWeight: isSelected || isToday
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
