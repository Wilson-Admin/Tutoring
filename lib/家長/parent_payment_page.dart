import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/PaymentResponse.dart';
import '../資料結構/StudentListResponse.dart';

/// 畫面統一顯示用的繳費卡片模型（保留歷史發票欄位以利後續擴充）
class _PaymentDisplayRecord {
  final bool isUnpaid;
  final String csNo;
  final String csNm;
  final String depmNo;
  final String month; // e.g. 202608
  final String monthNm; // e.g. 2026 年 08 月
  final int amount;
  final List<PaymentFeeItem> items;

  // 歷史發票欄位（待繳費為 null）
  final String? invoiceType; // 'E' / 'M'
  final String? invoiceTypeNm; // 電子發票 / 手開發票
  final String? ivcNo;
  final String? ivcDt;
  final bool hasCarrier;
  final String? carrier;

  const _PaymentDisplayRecord({
    required this.isUnpaid,
    required this.csNo,
    required this.csNm,
    required this.depmNo,
    required this.month,
    required this.monthNm,
    required this.amount,
    required this.items,
    this.invoiceType,
    this.invoiceTypeNm,
    this.ivcNo,
    this.ivcDt,
    this.hasCarrier = false,
    this.carrier,
  });

  /// 左側方形徽章用的短月份文字，例如 "8 月"
  String get shortMonthBadge {
    if (month.length >= 6) {
      final m = int.tryParse(month.substring(4, 6));
      if (m != null) return '$m 月';
    }
    return monthNm.isNotEmpty ? monthNm : month;
  }
}

class ParentPaymentPage extends StatefulWidget {
  const ParentPaymentPage({super.key});

  @override
  State<ParentPaymentPage> createState() => _ParentPaymentPageState();
}

class _ParentPaymentPageState extends State<ParentPaymentPage> {
  static const String _allKey = '__ALL__';

  /// 是否顯示「全部月份」下拉選單（先隱藏）
  final bool _showMonthFilter = false;

  bool _isLoading = true;
  String? _errorMsg;

  List<_PaymentDisplayRecord> _allRecords = [];

  // 來自 API 的篩選清單
  List<PaymentFilterStudent> _studentFilters = [];
  List<PaymentFilterMonth> _monthFilters = [];
  List<PaymentFilterInvoiceType> _invoiceTypeFilters = [];

  String _selectedCsNo = _allKey;
  String _selectedMonth = _allKey;
  String _selectedInvoiceType = _allKey;

  final List<Color> _itemDotColors = const [
    Color(0xFF4E73F8),
    Color(0xFF00B578),
    Color(0xFFF5A623),
    Color(0xFFFF5A79),
    Color(0xFF8C52FF),
  ];

  @override
  void initState() {
    super.initState();
    _fetchPaymentData();
  }

  Future<void> _fetchPaymentData() async {
    setState(() {
      _isLoading = true;
      _errorMsg = null;
    });

    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'P';

    // 並行取得「家長名下學生」與「待繳費資料」（先不呼叫歷史繳費紀錄 API）
    final results = await Future.wait<Object>([
      AuthService.getStudents(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      ),
      AuthService.getUnpaidPayments(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      ),
    ]);

    if (!mounted) return;

    final studentRes = results[0] as StudentListResponse;
    final unpaidRes = results[1] as UnpaidPaymentResponse;

    if (!unpaidRes.success) {
      setState(() {
        _isLoading = false;
        _errorMsg = unpaidRes.message.isNotEmpty
            ? unpaidRes.message
            : '無法取得繳費資料，請稍後再試';
      });
      return;
    }

    final List<_PaymentDisplayRecord> records = [];

    // 1. 展平待繳費資料
    for (final student in unpaidRes.groups) {
      for (final m in student.months) {
        records.add(
          _PaymentDisplayRecord(
            isUnpaid: true,
            csNo: student.csNo,
            csNm: student.csNm,
            depmNo: student.depmNo,
            month: m.month,
            monthNm: m.monthNm,
            amount: m.amount,
            items: m.items,
          ),
        );
      }
    }

    // 排序：月份新到舊
    records.sort((a, b) => b.month.compareTo(a.month));

    // 2. 合併學生清單（先納入家長全部學生，再以待繳費 filters / groups 補齊）
    final Map<String, PaymentFilterStudent> studentMap = {};
    if (studentRes.success && studentRes.data != null) {
      for (final s in studentRes.data!.items) {
        if (s.csNo.isNotEmpty) {
          studentMap.putIfAbsent(
            s.csNo,
                () => PaymentFilterStudent(csNo: s.csNo, csNm: s.csNm),
          );
        }
      }
    }
    for (final s in unpaidRes.filters.students) {
      if (s.csNo.isNotEmpty) studentMap.putIfAbsent(s.csNo, () => s);
    }
    for (final g in unpaidRes.groups) {
      if (g.csNo.isNotEmpty) {
        studentMap.putIfAbsent(
          g.csNo,
              () => PaymentFilterStudent(csNo: g.csNo, csNm: g.csNm),
        );
      }
    }

    // 3. 整理 filters.months（MONTH DESC）
    final Map<String, PaymentFilterMonth> monthMap = {};
    for (final m in unpaidRes.filters.months) {
      if (m.month.isNotEmpty) monthMap.putIfAbsent(m.month, () => m);
    }
    final mergedMonths = monthMap.values.toList()
      ..sort((a, b) => b.month.compareTo(a.month));

    final mergedStudents = studentMap.values.toList();

    setState(() {
      _isLoading = false;
      _allRecords = records;
      _studentFilters = mergedStudents;
      _monthFilters = mergedMonths;
      _invoiceTypeFilters = const [];

      // 只有一位學生時，預設直接選中該學生；多位學生時預設全部（或保留既有選擇）
      if (_studentFilters.length == 1) {
        _selectedCsNo = _studentFilters.first.csNo;
      } else if (_studentFilters.length > 1) {
        if (_selectedCsNo != _allKey &&
            !_studentFilters.any((s) => s.csNo == _selectedCsNo)) {
          _selectedCsNo = _allKey;
        }
      } else {
        _selectedCsNo = _allKey;
      }

      if (!_showMonthFilter ||
          (_selectedMonth != _allKey &&
              !_monthFilters.any((m) => m.month == _selectedMonth))) {
        _selectedMonth = _allKey;
      }
      _selectedInvoiceType = _allKey;
    });
  }

  /// 套用學生、月份、發票種類篩選後的列表
  List<_PaymentDisplayRecord> get _filteredRecords {
    return _allRecords.where((r) {
      if (_selectedCsNo != _allKey && r.csNo != _selectedCsNo) return false;
      if (_showMonthFilter &&
          _selectedMonth != _allKey &&
          r.month != _selectedMonth) {
        return false;
      }
      if (_selectedInvoiceType != _allKey) {
        if (r.isUnpaid || r.invoiceType != _selectedInvoiceType) return false;
      }
      return true;
    }).toList();
  }

  /// 目前篩選範圍（依學生與月份）的未繳總額
  int get _currentUnpaidTotal {
    return _allRecords.where((r) {
      if (!r.isUnpaid) return false;
      if (_selectedCsNo != _allKey && r.csNo != _selectedCsNo) return false;
      if (_showMonthFilter &&
          _selectedMonth != _allKey &&
          r.month != _selectedMonth) {
        return false;
      }
      return true;
    }).fold<int>(0, (sum, r) => sum + r.amount);
  }

  /// 目前選擇的學生名稱（供卡片標題顯示）
  String? get _selectedStudentName {
    if (_selectedCsNo == _allKey) return null;
    for (final s in _studentFilters) {
      if (s.csNo == _selectedCsNo) return s.csNm;
    }
    return null;
  }

  /// 千分位金額格式化：NT$ 13,200
  String _formatCurrency(int amount) {
    final isNegative = amount < 0;
    final digits = amount.abs().toString();
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final posFromRight = digits.length - i;
      if (i > 0 && posFromRight % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return '${isNegative ? '-' : ''}NT\$ ${buffer.toString()}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FC),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _errorMsg != null
                  ? _buildErrorView()
                  : RefreshIndicator(
                onRefresh: _fetchPaymentData,
                child: _buildBodyContent(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: EdgeInsets.fromLTRB(20.w, 12.h, 20.w, 8.h),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              width: 38.w,
              height: 38.w,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE5EAF2), width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.03),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Icon(
                Icons.chevron_left,
                size: 22.sp,
                color: const Color(0xFF1B2B48),
              ),
            ),
          ),
          SizedBox(width: 14.w),
          Text(
            '學費繳納',
            style: TextStyle(
              fontSize: 20.sp,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E1E1E),
            ),
          ),
        ],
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
              _errorMsg!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15.sp, color: const Color(0xFF666666)),
            ),
            SizedBox(height: 16.h),
            ElevatedButton(
              onPressed: _fetchPaymentData,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF162744),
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

  Widget _buildBodyContent() {
    final records = _filteredRecords;
    final showStudentNameOnCard =
        _studentFilters.length > 1 && _selectedCsNo == _allKey;
    final bool hasVisibleMonthDropdown =
        _showMonthFilter && _monthFilters.isNotEmpty;

    return SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(horizontal: 20.w),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(height: 12.h),

          // 只要有 1 位以上學生，於最上方顯示學生下拉式選單
          if (_studentFilters.isNotEmpty) ...[
            _buildTopStudentDropdown(),
            SizedBox(height: 14.h),
          ],

          // 深藍未繳總額卡片
          _buildUnpaidSummaryCard(),
          SizedBox(height: 22.h),

          // 「每月繳費」標題 + 篩選器
          Row(
            children: [
              Text(
                '每月繳費',
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1E1E1E),
                ),
              ),
              const Spacer(),
              if (hasVisibleMonthDropdown)
                _buildCompactFilterDropdown<String>(
                  value: _selectedMonth,
                  hint: '全部月份',
                  items: <DropdownMenuItem<String>>[
                    const DropdownMenuItem<String>(
                      value: _allKey,
                      child: Text('全部月份'),
                    ),
                    ..._monthFilters.map(
                          (m) => DropdownMenuItem<String>(
                        value: m.month,
                        child: Text(m.monthNm),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedMonth = val);
                  },
                ),
              if (_invoiceTypeFilters.isNotEmpty) ...[
                if (hasVisibleMonthDropdown) SizedBox(width: 8.w),
                _buildCompactFilterDropdown<String>(
                  value: _selectedInvoiceType,
                  hint: '全部發票',
                  items: <DropdownMenuItem<String>>[
                    const DropdownMenuItem<String>(
                      value: _allKey,
                      child: Text('全部發票'),
                    ),
                    ..._invoiceTypeFilters.map(
                          (t) => DropdownMenuItem<String>(
                        value: t.invoiceType,
                        child: Text(t.invoiceTypeNm),
                      ),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedInvoiceType = val);
                    }
                  },
                ),
              ],
            ],
          ),
          SizedBox(height: 12.h),

          // 每月繳費卡片清單
          if (records.isEmpty)
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(vertical: 42.h),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18.r),
              ),
              child: Center(
                child: Text(
                  '目前無待繳費紀錄',
                  style: TextStyle(
                    fontSize: 14.sp,
                    color: const Color(0xFF9AA4B2),
                  ),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: records.length,
              separatorBuilder: (_, __) => SizedBox(height: 12.h),
              itemBuilder: (context, index) {
                return _buildMonthlyPaymentCard(
                  records[index],
                  showStudentName: showStudentNameOnCard,
                );
              },
            ),

          SizedBox(height: 32.h),
        ],
      ),
    );
  }

  /// 上方學生下拉式選單（1 位或多位學生皆顯示）
  Widget _buildTopStudentDropdown() {
    final bool hasMultipleStudents = _studentFilters.length > 1;

    final List<DropdownMenuItem<String>> items = <DropdownMenuItem<String>>[
      if (hasMultipleStudents)
        DropdownMenuItem<String>(
          value: _allKey,
          child: Row(
            children: [
              Icon(
                Icons.people_outline,
                size: 18.sp,
                color: const Color(0xFF162744),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  '全部學生（${_studentFilters.length} 位）',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: _selectedCsNo == _allKey
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: const Color(0xFF1B2B48),
                  ),
                ),
              ),
            ],
          ),
        ),
      ..._studentFilters.map(
            (s) => DropdownMenuItem<String>(
          value: s.csNo,
          child: Row(
            children: [
              Icon(
                Icons.person_outline,
                size: 18.sp,
                color: const Color(0xFF4E73F8),
              ),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  s.csNm,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.sp,
                    fontWeight: _selectedCsNo == s.csNo
                        ? FontWeight.w700
                        : FontWeight.w500,
                    color: const Color(0xFF1B2B48),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ];

    final String? effectiveValue = items.any((e) => e.value == _selectedCsNo)
        ? _selectedCsNo
        : (items.isNotEmpty ? items.first.value : null);

    return Container(
      width: double.infinity,
      height: 48.h,
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: const Color(0xFFE5EAF2), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: effectiveValue,
          isExpanded: true,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(14.r),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 22.sp,
            color: const Color(0xFF1B2B48),
          ),
          items: items,
          onChanged: (val) {
            if (val != null && val != _selectedCsNo) {
              setState(() => _selectedCsNo = val);
            }
          },
        ),
      ),
    );
  }

  Widget _buildCompactFilterDropdown<T>({
    required T value,
    required String hint,
    required List<DropdownMenuItem<T>> items,
    required ValueChanged<T?> onChanged,
  }) {
    return Container(
      height: 30.h,
      padding: EdgeInsets.symmetric(horizontal: 10.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10.r),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          dropdownColor: Colors.white,
          borderRadius: BorderRadius.circular(12.r),
          icon: Icon(
            Icons.keyboard_arrow_down,
            size: 16.sp,
            color: const Color(0xFF64748B),
          ),
          style: TextStyle(
            fontSize: 11.sp,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF334155),
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  /// 頂部深藍未繳總額卡
  Widget _buildUnpaidSummaryCard() {
    final studentLabel = _selectedStudentName;
    final titleText =
    studentLabel != null ? '目前未繳總額 · $studentLabel' : '目前未繳總額';

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 22.w, vertical: 22.h),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFF172A47),
            Color(0xFF102038),
          ],
        ),
        borderRadius: BorderRadius.circular(20.r),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF162744).withOpacity(0.28),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titleText,
            style: TextStyle(
              fontSize: 12.sp,
              color: Colors.white.withOpacity(0.75),
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 8.h),
          Text(
            _formatCurrency(_currentUnpaidTotal),
            style: TextStyle(
              fontSize: 32.sp,
              fontWeight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: 0.5,
            ),
          ),
          SizedBox(height: 14.h),
          Row(
            children: [
              Icon(
                Icons.access_time,
                size: 14.sp,
                color: Colors.white.withOpacity(0.7),
              ),
              SizedBox(width: 6.w),
              Expanded(
                child: Text(
                  '點選月份可檢視發票與收費明細',
                  style: TextStyle(
                    fontSize: 12.sp,
                    color: Colors.white.withOpacity(0.75),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 每月繳費單筆卡片
  Widget _buildMonthlyPaymentCard(
      _PaymentDisplayRecord record, {
        required bool showStudentName,
      }) {
    final bool isUnpaid = record.isUnpaid;

    final Color monthBg =
    isUnpaid ? const Color(0xFFEAF0FF) : const Color(0xFFE3F7EE);
    final Color monthTextColor =
    isUnpaid ? const Color(0xFF4E73F8) : const Color(0xFF00A86B);

    final Color statusBg =
    isUnpaid ? const Color(0xFFFFF4DC) : const Color(0xFFDFF7EC);
    final Color statusTextColor =
    isUnpaid ? const Color(0xFFE59A1A) : const Color(0xFF00A86B);

    final List<String> subParts = [];
    if (showStudentName && record.csNm.isNotEmpty) {
      subParts.add(record.csNm);
    }
    subParts.add('${record.items.length} 項收費');
    if (!isUnpaid && (record.ivcDt ?? '').isNotEmpty) {
      subParts.add('開立 ${record.ivcDt}');
    } else if (!isUnpaid && (record.invoiceTypeNm ?? '').isNotEmpty) {
      subParts.add(record.invoiceTypeNm!);
    }

    return GestureDetector(
      onTap: () => _showPaymentDetailSheet(record),
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18.r),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            // 左側月份方形徽章
            Container(
              width: 48.w,
              height: 48.w,
              decoration: BoxDecoration(
                color: monthBg,
                borderRadius: BorderRadius.circular(14.r),
              ),
              alignment: Alignment.center,
              child: Text(
                record.shortMonthBadge,
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w800,
                  color: monthTextColor,
                ),
              ),
            ),
            SizedBox(width: 14.w),

            // 中間標題與副標
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.monthNm.isNotEmpty ? record.monthNm : record.month,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.sp,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF1E1E1E),
                    ),
                  ),
                  SizedBox(height: 4.h),
                  Text(
                    subParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: const Color(0xFF9AA4B2),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 10.w),

            // 右側金額與狀態標籤
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _formatCurrency(record.amount),
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1E1E1E),
                  ),
                ),
                SizedBox(height: 6.h),
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 12.w,
                    vertical: 3.h,
                  ),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(12.r),
                  ),
                  child: Text(
                    isUnpaid ? '未繳' : '已繳費',
                    style: TextStyle(
                      fontSize: 11.sp,
                      fontWeight: FontWeight.bold,
                      color: statusTextColor,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 底部明細彈窗
  void _showPaymentDetailSheet(_PaymentDisplayRecord record) {
    final bool isUnpaid = record.isUnpaid;
    final Color statusBg =
    isUnpaid ? const Color(0xFFFFF4DC) : const Color(0xFFDFF7EC);
    final Color statusTextColor =
    isUnpaid ? const Color(0xFFE59A1A) : const Color(0xFF00A86B);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.84,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF6F8FC),
            borderRadius: BorderRadius.vertical(top: Radius.circular(26.r)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(height: 12.h),
                // 頂部拖曳條
                Container(
                  width: 40.w,
                  height: 4.h,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD6DCE5),
                    borderRadius: BorderRadius.circular(4.r),
                  ),
                ),
                SizedBox(height: 18.h),

                // 彈窗標題列
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 22.w),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              record.monthNm.isNotEmpty
                                  ? record.monthNm
                                  : record.month,
                              style: TextStyle(
                                fontSize: 20.sp,
                                fontWeight: FontWeight.w900,
                                color: const Color(0xFF1E1E1E),
                              ),
                            ),
                            SizedBox(height: 2.h),
                            Text(
                              record.csNm.isNotEmpty
                                  ? '${record.csNm} · 繳費明細'
                                  : '繳費明細',
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: const Color(0xFF8C96A5),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12.w,
                          vertical: 5.h,
                        ),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(14.r),
                        ),
                        child: Text(
                          isUnpaid ? '未繳' : '已繳費',
                          style: TextStyle(
                            fontSize: 12.sp,
                            fontWeight: FontWeight.bold,
                            color: statusTextColor,
                          ),
                        ),
                      ),
                      SizedBox(width: 10.w),
                      GestureDetector(
                        onTap: () => Navigator.pop(sheetContext),
                        child: Container(
                          width: 34.w,
                          height: 34.w,
                          decoration: const BoxDecoration(
                            color: Colors.white,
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
                ),
                SizedBox(height: 18.h),

                // 可捲動內容區
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(22.w, 0, 22.w, 24.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // 發票與載具資訊卡片
                        Container(
                          width: double.infinity,
                          padding: EdgeInsets.symmetric(
                            horizontal: 18.w,
                            vertical: 16.h,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18.r),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.025),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              _buildInfoRow(
                                '發票號碼',
                                isUnpaid
                                    ? '繳費後開立'
                                    : ((record.ivcNo ?? '').isNotEmpty
                                    ? record.ivcNo!
                                    : '-'),
                              ),
                              if (!isUnpaid &&
                                  (record.invoiceTypeNm ?? '').isNotEmpty) ...[
                                SizedBox(height: 14.h),
                                _buildInfoRow(
                                  '發票種類',
                                  record.invoiceTypeNm!,
                                ),
                              ],
                              SizedBox(height: 14.h),
                              _buildInfoRow(
                                '載具號碼',
                                isUnpaid
                                    ? '繳費後開立'
                                    : (record.hasCarrier &&
                                    (record.carrier ?? '').isNotEmpty
                                    ? record.carrier!
                                    : '無載具'),
                              ),
                              if (!isUnpaid &&
                                  (record.ivcDt ?? '').isNotEmpty) ...[
                                SizedBox(height: 14.h),
                                _buildInfoRow('開立日期', record.ivcDt!),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: 20.h),

                        // 收費項目明細標題
                        Text(
                          '收費項目明細',
                          style: TextStyle(
                            fontSize: 15.sp,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF1E1E1E),
                          ),
                        ),
                        SizedBox(height: 12.h),

                        // 明細表格卡片
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18.r),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.025),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18.r),
                            child: Column(
                              children: [
                                // 表頭
                                Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 16.w,
                                    vertical: 12.h,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '項目',
                                        style: TextStyle(
                                          fontSize: 12.sp,
                                          color: const Color(0xFF8C96A5),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        '小計',
                                        style: TextStyle(
                                          fontSize: 12.sp,
                                          color: const Color(0xFF8C96A5),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Divider(
                                  height: 1,
                                  color: Color(0xFFEDF1F7),
                                ),

                                // 明細列
                                if (record.items.isEmpty)
                                  Padding(
                                    padding:
                                    EdgeInsets.symmetric(vertical: 20.h),
                                    child: Text(
                                      '無收費項目明細',
                                      style: TextStyle(
                                        fontSize: 13.sp,
                                        color: const Color(0xFF9AA4B2),
                                      ),
                                    ),
                                  )
                                else
                                  ...List.generate(record.items.length, (i) {
                                    final item = record.items[i];
                                    final dotColor = _itemDotColors[
                                    i % _itemDotColors.length];
                                    final isLast = i == record.items.length - 1;

                                    return Column(
                                      children: [
                                        Padding(
                                          padding: EdgeInsets.symmetric(
                                            horizontal: 16.w,
                                            vertical: 14.h,
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 8.w,
                                                height: 8.w,
                                                decoration: BoxDecoration(
                                                  color: dotColor,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              SizedBox(width: 10.w),
                                              Expanded(
                                                child: Text(
                                                  item.itemNm,
                                                  style: TextStyle(
                                                    fontSize: 14.sp,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                    const Color(0xFF1E1E1E),
                                                  ),
                                                ),
                                              ),
                                              SizedBox(width: 12.w),
                                              Text(
                                                _formatCurrency(item.amount),
                                                style: TextStyle(
                                                  fontSize: 14.sp,
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                  const Color(0xFF1E1E1E),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (!isLast)
                                          const Divider(
                                            height: 1,
                                            indent: 16,
                                            endIndent: 16,
                                            color: Color(0xFFF0F3F8),
                                          ),
                                      ],
                                    );
                                  }),

                                // 合計列
                                Container(
                                  width: double.infinity,
                                  color: const Color(0xFFF4F6FA),
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 16.w,
                                    vertical: 14.h,
                                  ),
                                  child: Row(
                                    mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '合計',
                                        style: TextStyle(
                                          fontSize: 15.sp,
                                          fontWeight: FontWeight.w800,
                                          color: const Color(0xFF1E1E1E),
                                        ),
                                      ),
                                      Text(
                                        _formatCurrency(record.amount),
                                        style: TextStyle(
                                          fontSize: 17.sp,
                                          fontWeight: FontWeight.w900,
                                          color: const Color(0xFF1E1E1E),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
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

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 14.sp,
            color: const Color(0xFF64748B),
            fontWeight: FontWeight.w500,
          ),
        ),
        SizedBox(width: 12.w),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 14.sp,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1E1E1E),
            ),
          ),
        ),
      ],
    );
  }
}
