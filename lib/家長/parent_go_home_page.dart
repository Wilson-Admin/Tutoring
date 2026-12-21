import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/GoHomeResponse.dart';
import '../資料結構/PickupHistoryResponse.dart';

class ParentGoHomePage extends StatefulWidget {
  const ParentGoHomePage({super.key});

  @override
  State<ParentGoHomePage> createState() => _ParentGoHomePageState();
}

class _ParentGoHomePageState extends State<ParentGoHomePage> {
  static const String _allChildrenKey = '__ALL__';

  bool _isLoading = true;
  bool _isSubmitting = false;
  bool _isDropdownOpen = false;

  List<GoHomeStudentItem> _students = [];
  List<int> _pickupMins = [0, 5];

  /// 單一小孩時為該生 csNo；多位小孩預設為 _allChildrenKey（一起呼叫）
  String _selectedCsNo = _allChildrenKey;

  String? _loadError;
  bool _hasCalled = false;
  String? _lastCallSummary;

  // 家長收到的「通知來接學生」紀錄
  bool _isLoadingHistory = false;
  bool _isFetchingHistory = false;
  String? _historyError;
  List<PickupHistoryItem> _pickupHistory = [];
  int _pickupHistoryTotal = 0;

  Timer? _historyTimer;

  @override
  void initState() {
    super.initState();
    _fetchAllData();

    // 每 10 秒自動在背景靜默刷新接送通知紀錄
    _historyTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!mounted || _isLoading) return;
      _fetchPickupHistory(silent: true);
    });
  }

  @override
  void dispose() {
    _historyTimer?.cancel();
    super.dispose();
  }

  /// 並行載入 GoHome 初始資訊與接送通知紀錄
  Future<void> _fetchAllData() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
      _isLoadingHistory = true;
      _isFetchingHistory = true;
      _historyError = null;
    });

    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'P';

    final initFuture = AuthService.getGoHomeInit(
      userNo: userNo,
      xApiKey: xApiKey,
      roleCode: roleCode,
    );
    final historyFuture = AuthService.getPickupHistory(
      userNo: userNo,
      xApiKey: xApiKey,
      roleCode: roleCode,
    );

    final initRes = await initFuture;
    final historyRes = await historyFuture;

    if (!mounted) return;

    setState(() {
      _isLoading = false;
      if (initRes.success) {
        _students = initRes.students;
        _pickupMins = initRes.pickupMin;
        if (_students.length == 1) {
          _selectedCsNo = _students.first.csNo;
        } else if (_selectedCsNo != _allChildrenKey &&
            !_students.any((s) => s.csNo == _selectedCsNo)) {
          _selectedCsNo = _allChildrenKey;
        }
      } else {
        _loadError =
        initRes.message.isNotEmpty ? initRes.message : '無法載入 GoHome 資訊';
      }

      _isLoadingHistory = false;
      _isFetchingHistory = false;
      if (historyRes.success && historyRes.data != null) {
        _pickupHistory = historyRes.data!.items;
        _pickupHistoryTotal = historyRes.data!.total;
        _historyError = null;
      } else {
        _historyError =
        historyRes.msg.isNotEmpty ? historyRes.msg : '無法載入接送通知紀錄';
      }
    });
  }

  /// 單獨重新整理接送通知紀錄（[silent] 為 true 時不顯示 Loading 轉圈，避免定時刷新閃爍）
  Future<void> _fetchPickupHistory({bool silent = false}) async {
    if (_isFetchingHistory) return;
    _isFetchingHistory = true;

    if (!silent) {
      setState(() {
        _isLoadingHistory = true;
        _historyError = null;
      });
    }

    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'P';

    final res = await AuthService.getPickupHistory(
      userNo: userNo,
      xApiKey: xApiKey,
      roleCode: roleCode,
    );

    _isFetchingHistory = false;
    if (!mounted) return;

    setState(() {
      _isLoadingHistory = false;
      if (res.success && res.data != null) {
        _pickupHistory = res.data!.items;
        _pickupHistoryTotal = res.data!.total;
        _historyError = null;
      } else if (!silent || _pickupHistory.isEmpty) {
        _historyError = res.msg.isNotEmpty ? res.msg : '無法載入接送通知紀錄';
      }
    });
  }

  /// 取得目前要發送通知的目標學生清單
  List<GoHomeStudentItem> get _targetStudents {
    if (_students.isEmpty) return [];
    if (_selectedCsNo == _allChildrenKey) {
      return _students;
    }
    return _students.where((s) => s.csNo == _selectedCsNo).toList();
  }

  /// 顯示在最上方「姓名」按鈕上的文字
  String get _selectedDisplayLabel {
    if (_students.isEmpty) return '姓名';
    if (_selectedCsNo == _allChildrenKey) {
      return _students.length > 1
          ? '全部小孩 (${_students.map((e) => e.csNm).join('、')})'
          : _students.first.csNm;
    }
    final match = _students.where((s) => s.csNo == _selectedCsNo);
    return match.isNotEmpty ? match.first.csNm : '姓名';
  }

  String _pickupMinLabel(int min) {
    if (min == 0) return '已到達';
    return '$min分鐘後到達';
  }

  /// 檢查目前選中對象是否至少有一位所屬學校為開放 (used == 'Y')
  bool get _hasAnyEnabledSchool {
    return _targetStudents.any((s) => s.pickupSetting.isUsed);
  }

  /// 點擊「已到達」或「5分鐘後到達」
  Future<void> _onTapPickupButton(int pickupMin) async {
    if (_isSubmitting || _targetStudents.isEmpty) return;

    setState(() => _isDropdownOpen = false);

    // 若全部目標學生的學校都未開放，直接提示
    if (!_hasAnyEnabledSchool) {
      _showTipDialog('本校目前未開放 GoHome 接送通知');
      return;
    }

    final targetNames = _targetStudents.map((e) => e.csNm).join('、');
    final actionText = _pickupMinLabel(pickupMin);

    final confirmed = await _showConfirmDialog(
      subtitle: '$targetNames\n$actionText',
    );
    if (confirmed != true) return;

    await _submitGoHome(pickupMin);
  }

  /// 送出 POST /api/tutoring/gohome（多人時逐一送出並彙整結果）
  Future<void> _submitGoHome(int pickupMin) async {
    setState(() => _isSubmitting = true);

    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'P';

    final targets = _targetStudents;
    final List<String> succeededNames = [];
    final List<String> failedMessages = [];

    final results = await Future.wait(
      targets.map(
            (student) => AuthService.sendGoHome(
          csNo: student.csNo,
          pickupMin: pickupMin,
          userNo: userNo,
          xApiKey: xApiKey,
          roleCode: roleCode,
        ),
      ),
    );

    for (int i = 0; i < targets.length; i++) {
      final student = targets[i];
      final res = results[i];
      if (res.success) {
        succeededNames.add(student.csNm);
      } else {
        final msg = res.message.isNotEmpty ? res.message : '發送失敗';
        failedMessages.add(
          targets.length > 1 ? '${student.csNm}：$msg' : msg,
        );
      }
    }

    if (!mounted) return;

    setState(() {
      _isSubmitting = false;
      if (succeededNames.isNotEmpty) {
        _hasCalled = true;
        _lastCallSummary =
        '${succeededNames.join('、')}（${_pickupMinLabel(pickupMin)}）';
      }
    });

    if (failedMessages.isNotEmpty) {
      final prefix = succeededNames.isNotEmpty
          ? '已送出：${succeededNames.join('、')}\n\n'
          : '';
      _showTipDialog('$prefix${failedMessages.join('\n')}');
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

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () {
        if (_isDropdownOpen) {
          setState(() => _isDropdownOpen = false);
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F8FC),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF6F8FC),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Icon(
              Icons.arrow_back_ios_new,
              color: const Color(0xFF1B2B48),
              size: 20.sp,
            ),
            onPressed: () => Navigator.pop(context),
          ),
        ),
        body: SafeArea(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _loadError != null
              ? _buildErrorView()
              : _students.isEmpty
              ? _buildEmptyView()
              : _buildMainContent(),
        ),
      ),
    );
  }

  Widget _buildErrorView() {
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 28.w),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _loadError!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15.sp, color: const Color(0xFF666666)),
            ),
            SizedBox(height: 16.h),
            ElevatedButton(
              onPressed: _fetchAllData,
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

  Widget _buildEmptyView() {
    return RefreshIndicator(
      onRefresh: _fetchAllData,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: 26.w),
        child: Column(
          children: [
            SizedBox(height: 40.h),
            Text(
              '目前尚無可接送的學生資料',
              style: TextStyle(fontSize: 15.sp, color: const Color(0xFF888888)),
            ),
            SizedBox(height: 32.h),
            _buildPickupHistorySection(),
            SizedBox(height: 36.h),
          ],
        ),
      ),
    );
  }

  Widget _buildMainContent() {
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _fetchAllData,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 26.w),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(height: 6.h),
                Text(
                  'Go home',
                  style: TextStyle(
                    fontSize: 24.sp,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1B2B48),
                    letterSpacing: 0.5,
                  ),
                ),
                SizedBox(height: 26.h),

                // 1. 姓名選擇按鈕 + 下拉清單
                _buildGlossyBlueButton(
                  label: _selectedDisplayLabel,
                  onTap: () {
                    setState(() => _isDropdownOpen = !_isDropdownOpen);
                  },
                  trailing: _students.length > 1
                      ? Icon(
                    _isDropdownOpen
                        ? Icons.keyboard_arrow_up
                        : Icons.keyboard_arrow_down,
                    color: Colors.white,
                    size: 22.sp,
                  )
                      : null,
                ),

                if (_isDropdownOpen && _students.isNotEmpty) ...[
                  SizedBox(height: 6.h),
                  _buildStudentDropdownList(),
                ],

                SizedBox(height: 18.h),

                // 2. 動態產生接送按鈕（已到達 / 5分鐘後到達）
                ..._pickupMins.map(
                      (min) => Padding(
                    padding: EdgeInsets.only(bottom: 18.h),
                    child: _buildGlossyBlueButton(
                      label: _pickupMinLabel(min),
                      onTap: () => _onTapPickupButton(min),
                    ),
                  ),
                ),

                SizedBox(height: 6.h),
                const Divider(
                  color: Color(0xFF9E9E9E),
                  thickness: 1,
                  height: 1,
                ),
                SizedBox(height: 16.h),

                // 3. 顯示學校開放狀態 / 開放時段資訊
                _buildOpenTimeHintSection(),

                // 4. 已呼叫! 狀態卡片
                if (_hasCalled) ...[
                  SizedBox(height: 28.h),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 28.w,
                      vertical: 14.h,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14.r),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5CA9F8).withOpacity(0.18),
                          blurRadius: 18,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Text(
                      '已呼叫!',
                      style: TextStyle(
                        fontSize: 20.sp,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF6BB5F9),
                      ),
                    ),
                  ),
                  if (_lastCallSummary != null) ...[
                    SizedBox(height: 10.h),
                    Text(
                      _lastCallSummary!,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: const Color(0xFF7B8794),
                      ),
                    ),
                  ],
                ],

                SizedBox(height: 28.h),

                // 5. 下方接送通知紀錄列表（家長收到的通知來接學生紀錄）
                _buildPickupHistorySection(),

                SizedBox(height: 36.h),
              ],
            ),
          ),
        ),

        // 送出中的遮罩 Loading
        if (_isSubmitting)
          Container(
            color: Colors.black.withOpacity(0.18),
            child: const Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }

  /// 下方「接送通知紀錄」區塊
  Widget _buildPickupHistorySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.notifications_active_outlined,
              size: 18.sp,
              color: const Color(0xFF1B2B48),
            ),
            SizedBox(width: 6.w),
            Text(
              '接送通知紀錄',
              style: TextStyle(
                fontSize: 15.sp,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF1B2B48),
              ),
            ),
            if (!_isLoadingHistory && _pickupHistoryTotal > 0) ...[
              SizedBox(width: 8.w),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                decoration: BoxDecoration(
                  color: const Color(0xFFE7EFFD),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Text(
                  '$_pickupHistoryTotal 筆',
                  style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF2F5FB8),
                  ),
                ),
              ),
            ],
            const Spacer(),
            GestureDetector(
              onTap: _isLoadingHistory ? null : () => _fetchPickupHistory(),
              behavior: HitTestBehavior.opaque,
              child: Padding(
                padding: EdgeInsets.all(4.w),
                child: Icon(
                  Icons.refresh_rounded,
                  size: 20.sp,
                  color: _isLoadingHistory
                      ? const Color(0xFFB0BAC5)
                      : const Color(0xFF5A6B82),
                ),
              ),
            ),
          ],
        ),
        SizedBox(height: 12.h),
        if (_isLoadingHistory)
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(vertical: 28.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16.r),
            ),
            child: const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            ),
          )
        else if (_historyError != null)
          Container(
            width: double.infinity,
            padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 20.h),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16.r),
              border: Border.all(color: const Color(0xFFE9EEF5)),
            ),
            child: Column(
              children: [
                Text(
                  _historyError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.sp,
                    color: const Color(0xFF7B8794),
                  ),
                ),
                SizedBox(height: 10.h),
                TextButton(
                  onPressed: () => _fetchPickupHistory(),
                  child: Text(
                    '重新載入',
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF2F5FB8),
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (_pickupHistory.isEmpty)
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: 28.h),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16.r),
                border: Border.all(color: const Color(0xFFE9EEF5)),
              ),
              child: Center(
                child: Text(
                  '目前尚無接送通知紀錄',
                  style: TextStyle(
                    fontSize: 13.sp,
                    color: const Color(0xFF9AA4B2),
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _pickupHistory.length,
              separatorBuilder: (_, __) => SizedBox(height: 10.h),
              itemBuilder: (context, index) {
                return _buildPickupHistoryCard(_pickupHistory[index]);
              },
            ),
      ],
    );
  }

  /// 單筆接送通知紀錄卡片
  Widget _buildPickupHistoryCard(PickupHistoryItem item) {
    final bool isRead = item.isRead;
    final Color statusBg =
    isRead ? const Color(0xFFE6F6EE) : const Color(0xFFFFF3DC);
    final Color statusTextColor =
    isRead ? const Color(0xFF00995C) : const Color(0xFFD9820B);
    final String statusLabel = isRead ? '已讀' : '未讀';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 13.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: isRead ? const Color(0xFFE9EEF5) : const Color(0xFFF6D9A6),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 第一列：學生姓名膠囊 + 狀態標籤 + 發送時間
          Row(
            children: [
              Container(
                padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: const Color(0xFFEEF3FC),
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Text(
                  item.csNm.isNotEmpty ? item.csNm : item.csNo,
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1F4A9A),
                  ),
                ),
              ),
              SizedBox(width: 6.w),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8.w, vertical: 3.h),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(10.r),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w700,
                    color: statusTextColor,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                item.sentDt,
                style: TextStyle(
                  fontSize: 11.sp,
                  color: const Color(0xFF8C96A5),
                ),
              ),
            ],
          ),
          SizedBox(height: 9.h),

          // 第二列：通知訊息
          Text(
            item.message,
            style: TextStyle(
              fontSize: 14.sp,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF1B2B48),
              height: 1.4,
            ),
          ),

          // 第三列：若有已讀時間則顯示
          if (item.readAt != null && item.readAt!.isNotEmpty) ...[
            SizedBox(height: 6.h),
            Row(
              children: [
                Icon(
                  Icons.done_all_rounded,
                  size: 13.sp,
                  color: const Color(0xFF00995C),
                ),
                SizedBox(width: 4.w),
                Text(
                  '已讀時間：${item.readAt}',
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: const Color(0xFF8C96A5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// 藍色光澤漸層按鈕（還原設計圖視覺）
  Widget _buildGlossyBlueButton({
    required String label,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 52.h,
        padding: EdgeInsets.symmetric(horizontal: 18.w),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF7EB0E8),
              Color(0xFF3E6EC0),
              Color(0xFF1F4A9A),
            ],
            stops: [0.0, 0.52, 1.0],
          ),
          borderRadius: BorderRadius.circular(14.r),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF1F4A9A).withOpacity(0.24),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: trailing != null ? 24.w : 0,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  letterSpacing: 0.5,
                ),
              ),
            ),
            if (trailing != null)
              Align(
                alignment: Alignment.centerRight,
                child: trailing,
              ),
          ],
        ),
      ),
    );
  }

  /// 姓名下拉選單（選中項為深藍底白字，未選中為白底深藍字）
  Widget _buildStudentDropdownList() {
    final List options = [
    if (_students.length > 1)
    {'id': _allChildrenKey, 'label': '全部小孩（預設一起呼叫）'},
    ..._students.map((s) => {'id': s.csNo, 'label': s.csNm}),
    ];

    return Container(
    width: double.infinity,
    decoration: BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(12.r),
    boxShadow: [
    BoxShadow(
    color: Colors.black.withOpacity(0.10),
    blurRadius: 12,
    offset: const Offset(0, 4),
    ),
    ],
    ),
    child: ClipRRect(
    borderRadius: BorderRadius.circular(12.r),
    child: Column(
    mainAxisSize: MainAxisSize.min,
    children: List.generate(options.length, (index) {
    final item = options[index];
    final isSelected = _selectedCsNo == item['id'];

    return InkWell(
    onTap: () {
    setState(() {
    _selectedCsNo = item['id']!;
    _isDropdownOpen = false;
    });
    },
    child: Container(
    width: double.infinity,
    height: 44.h,
    alignment: Alignment.center,
    color: isSelected ? const Color(0xFF1B2B48) : Colors.white,
    child: Text(
    item['label']!,
    style: TextStyle(
    fontSize: 15.sp,
    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
    color: isSelected ? Colors.white : const Color(0xFF1B2B48),
    ),
    ),
    ),
    );
    }),
    ),
    ),
    );
  }

  /// 顯示開放狀態與開放時段提示
  Widget _buildOpenTimeHintSection() {
    final targets = _targetStudents;
    if (targets.isEmpty) return const SizedBox.shrink();

    return Column(
      children: targets.map((student) {
        final setting = student.pickupSetting;
        final text = targets.length > 1
            ? '${student.csNm}：${setting.statusText}'
            : setting.statusText;

        return Padding(
          padding: EdgeInsets.only(bottom: 4.h),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.sp,
              fontWeight: FontWeight.w500,
              color: setting.isUsed
                  ? const Color(0xFF5A6B82)
                  : const Color(0xFFE55353),
            ),
          ),
        );
      }).toList(),
    );
  }
}
