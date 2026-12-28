import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/pickup_models.dart';

class TeacherPickupPage extends StatefulWidget {
  const TeacherPickupPage({super.key});

  @override
  State<TeacherPickupPage> createState() => _TeacherPickupPageState();
}

class _TeacherPickupPageState extends State<TeacherPickupPage> {
  static const Color _bgColor = Color(0xFFF6F7FB);
  static const Color _navyDark = Color(0xFF0F2142);
  static const Color _selectedAccent = Color(0xFF6B6EF9);
  static const Color _selectedBg = Color(0xFFECEDFF);
  static const Color _unselectedBg = Color(0xFFECEEF4);
  static const Color _unselectedBorder = Color(0xFFD5D8E2);
  static const Color _unselectedAvatarBg = Color(0xFFC5C9D6);

  final TextEditingController _searchController = TextEditingController();
  final LayerLink _dropdownLayerLink = LayerLink();
  final GlobalKey _dropdownTriggerKey = GlobalKey();

  OverlayEntry? _dropdownOverlay;
  OverlayEntry? _toastOverlay;
  Timer? _toastTimer;

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  List<PickupStudentItem> _allStudents = <PickupStudentItem>[];
  List<ClassFilterOption> _classOptions = <ClassFilterOption>[
    const ClassFilterOption(classNo: '', classNm: '全部班級'),
  ];

  String _selectedClassNo = '';
  String _searchKeyword = '';
  final Set<String> _selectedCsNos = <String>{};

  @override
  void initState() {
    super.initState();
    _loadStudents();
  }

  @override
  void dispose() {
    _removeDropdownOverlay(notify: false);
    _removeToastOverlay();
    _searchController.dispose();
    super.dispose();
  }

  Future _readAuthCredentials() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String userNo = prefs.getString('user_no') ?? '';
    final String xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final String roleCode = prefs.getString('role_code') ?? 'T';
    return <String, String>{
      'userNo': userNo,
      'xApiKey': xApiKey,
      'roleCode': roleCode,
    };
  }

  Future<void> _loadStudents() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final Map<String, String> creds = await _readAuthCredentials();
      final PickupStudentListResponse res = await AuthService.getPickupStudents(
        userNo: creds['userNo'] ?? '',
        xApiKey: creds['xApiKey'] ?? '',
        roleCode: creds['roleCode'] ?? 'T',
      );

      if (!mounted) return;

      if (!res.success) {
        setState(() {
          _errorMessage =
          res.msg.isNotEmpty ? res.msg : '讀取學生列表失敗，請稍後再試';
          _isLoading = false;
        });
        return;
      }

      final List<PickupStudentItem> students = res.items;

      // 由學生清單中去重組出班級下拉選單
      final Map<String, String> classMap = <String, String>{};
      for (final PickupStudentItem s in students) {
        if (s.classNo.isNotEmpty && !classMap.containsKey(s.classNo)) {
          classMap[s.classNo] = s.classNm.isNotEmpty ? s.classNm : s.classNo;
        }
      }

      final List<ClassFilterOption> options = <ClassFilterOption>[
        const ClassFilterOption(classNo: '', classNm: '全部班級'),
        ...classMap.entries.map(
              (MapEntry<String, String> e) => ClassFilterOption(
            classNo: e.key,
            classNm: e.value,
          ),
        ),
      ];

      setState(() {
        _allStudents = students;
        _classOptions = options;
        if (!options.any((ClassFilterOption o) => o.classNo == _selectedClassNo)) {
          _selectedClassNo = '';
        }
        final Set<String> validCsNos =
        students.map((PickupStudentItem s) => s.csNo).toSet();
        _selectedCsNos.removeWhere((String csNo) => !validCsNos.contains(csNo));
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = '讀取學生列表失敗，請檢查網路連線';
        _isLoading = false;
      });
    }
  }

  List<PickupStudentItem> get _filteredStudents {
    final String keyword = _searchKeyword.trim().toLowerCase();
    return _allStudents.where((PickupStudentItem s) {
      final bool matchClass =
          _selectedClassNo.isEmpty || s.classNo == _selectedClassNo;
      final bool matchName =
          keyword.isEmpty || s.csNm.toLowerCase().contains(keyword);
      return matchClass && matchName;
    }).toList();
  }

  List<PickupStudentItem> get _selectedStudents {
    return _allStudents
        .where((PickupStudentItem s) => _selectedCsNos.contains(s.csNo))
        .toList();
  }

  String get _selectedClassLabel {
    final ClassFilterOption current = _classOptions.firstWhere(
          (ClassFilterOption o) => o.classNo == _selectedClassNo,
      orElse: () => const ClassFilterOption(classNo: '', classNm: '全部班級'),
    );
    return current.classNm;
  }

  bool get _isAllFilteredSelected {
    final List<PickupStudentItem> visible = _filteredStudents;
    if (visible.isEmpty) return false;
    return visible.every((PickupStudentItem s) => _selectedCsNos.contains(s.csNo));
  }

  void _toggleStudent(String csNo) {
    setState(() {
      if (_selectedCsNos.contains(csNo)) {
        _selectedCsNos.remove(csNo);
      } else {
        _selectedCsNos.add(csNo);
      }
    });
  }

  void _toggleSelectAllFiltered() {
    final List<PickupStudentItem> visible = _filteredStudents;
    if (visible.isEmpty) return;

    setState(() {
      if (_isAllFilteredSelected) {
        for (final PickupStudentItem s in visible) {
          _selectedCsNos.remove(s.csNo);
        }
      } else {
        for (final PickupStudentItem s in visible) {
          _selectedCsNos.add(s.csNo);
        }
      }
    });
  }

  void _toggleDropdown() {
    FocusScope.of(context).unfocus();
    if (_dropdownOverlay != null) {
      _removeDropdownOverlay();
      return;
    }

    final RenderBox? renderBox =
    _dropdownTriggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final Size triggerSize = renderBox.size;

    _dropdownOverlay = OverlayEntry(
      builder: (BuildContext overlayContext) {
        return Stack(
          children: <Widget>[
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _removeDropdownOverlay,
              ),
            ),
            CompositedTransformFollower(
              link: _dropdownLayerLink,
              showWhenUnlinked: false,
              offset: Offset(0, triggerSize.height + 6.h),
              child: MediaQuery(
                data: MediaQuery.of(overlayContext).copyWith(
                  textScaler: const TextScaler.linear(1.0),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    width: triggerSize.width,
                    constraints: BoxConstraints(maxHeight: 260.h),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12.r),
                      border: Border.all(color: const Color(0xFFE4E7F0)),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 12.r,
                          offset: Offset(0, 4.h),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12.r),
                      child: ListView.builder(
                        padding: EdgeInsets.zero,
                        shrinkWrap: true,
                        itemCount: _classOptions.length,
                        itemBuilder: (BuildContext context, int index) {
                          final ClassFilterOption option = _classOptions[index];
                          final bool isSelected =
                              option.classNo == _selectedClassNo;
                          return InkWell(
                            onTap: () {
                              setState(() {
                                _selectedClassNo = option.classNo;
                              });
                              _removeDropdownOverlay();
                            },
                            child: Container(
                              color: isSelected ? _navyDark : Colors.white,
                              padding: EdgeInsets.symmetric(
                                horizontal: 16.w,
                                vertical: 12.h,
                              ),
                              child: Text(
                                option.classNm,
                                style: TextStyle(
                                  fontSize: 15.sp,
                                  fontWeight: isSelected
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isSelected ? Colors.white : _navyDark,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

    Overlay.of(context).insert(_dropdownOverlay!);
    setState(() {});
  }

  void _removeDropdownOverlay({bool notify = true}) {
    _dropdownOverlay?.remove();
    _dropdownOverlay = null;
    if (notify && mounted) {
      setState(() {});
    }
  }

  Future<void> _onTapNotify() async {
    FocusScope.of(context).unfocus();
    _removeDropdownOverlay();

    if (_selectedCsNos.isEmpty || _isSubmitting) return;

    final bool? confirmed = await _showConfirmDialog();
    if (confirmed != true || !mounted) return;

    setState(() {
      _isSubmitting = true;
    });

    try {
      final Map<String, String> creds = await _readAuthCredentials();
      final PickupSendResult result =
      await AuthService.sendPickupNotifications(
        csNos: _selectedCsNos.toList(),
        userNo: creds['userNo'] ?? '',
        xApiKey: creds['xApiKey'] ?? '',
        roleCode: creds['roleCode'] ?? 'T',
      );

      if (!mounted) return;

      setState(() {
        _isSubmitting = false;
      });

      if (!result.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.msg.isNotEmpty ? result.msg : '發送接送通知失敗，請稍後再試',
            ),
          ),
        );
        return;
      }

      setState(() {
        _selectedCsNos.clear();
      });

      if (result.failCount == 0) {
        _showNotifiedToast();
      } else {
        await _showSendResultDialog(result);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('發送接送通知失敗，請檢查網路連線')),
      );
    }
  }

  /// 對應設計稿：確定送出?（取消 / 確定）
  Future<bool?> _showConfirmDialog() {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return MediaQuery(
          data: MediaQuery.of(dialogContext).copyWith(
            textScaler: const TextScaler.linear(1.0),
          ),
          child: Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: EdgeInsets.symmetric(horizontal: 44.w),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFFAF7F0),
                borderRadius: BorderRadius.circular(18.r),
                border: Border.all(
                  color: const Color(0xFFDAD3C5),
                  width: 1.5,
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16.5.r),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: 26.h,
                        horizontal: 20.w,
                      ),
                      child: Text(
                        '確定送出?',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 20.sp,
                          fontWeight: FontWeight.w700,
                          color: _navyDark,
                        ),
                      ),
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFE0DACD),
                    ),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: InkWell(
                            onTap: () => Navigator.of(dialogContext).pop(false),
                            child: Container(
                              height: 48.h,
                              alignment: Alignment.center,
                              color: Colors.white,
                              child: Text(
                                '取消',
                                style: TextStyle(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.w500,
                                  color: _navyDark,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () => Navigator.of(dialogContext).pop(true),
                            child: Container(
                              height: 48.h,
                              alignment: Alignment.center,
                              color: _navyDark,
                              child: Text(
                                '確定',
                                style: TextStyle(
                                  fontSize: 16.sp,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// 對應設計稿：已通知! 浮動提示（全部成功時顯示）
  void _showNotifiedToast() {
    _removeToastOverlay();

    _toastOverlay = OverlayEntry(
      builder: (BuildContext overlayContext) {
        return IgnorePointer(
          child: MediaQuery(
            data: MediaQuery.of(overlayContext).copyWith(
              textScaler: const TextScaler.linear(1.0),
            ),
            child: Center(
              child: Material(
                color: Colors.transparent,
                child: Container(
                  padding:
                  EdgeInsets.symmetric(horizontal: 34.w, vertical: 18.h),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16.r),
                    boxShadow: <BoxShadow>[
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 18.r,
                        offset: Offset(0, 6.h),
                      ),
                    ],
                  ),
                  child: Text(
                    '已通知!',
                    style: TextStyle(
                      fontSize: 22.sp,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF7BC0F8),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    Overlay.of(context).insert(_toastOverlay!);
    _toastTimer =
        Timer(const Duration(milliseconds: 1600), _removeToastOverlay);
  }

  void _removeToastOverlay() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _toastOverlay?.remove();
    _toastOverlay = null;
  }

  /// 發送結果明細彈窗（含失敗項目時顯示，失敗排前、成功排後）
  Future<void> _showSendResultDialog(PickupSendResult result) {
    final List<PickupSendItemResult> sortedItems = <PickupSendItemResult>[
      ...result.items.where((PickupSendItemResult e) => !e.isSuccess),
      ...result.items.where((PickupSendItemResult e) => e.isSuccess),
    ];

    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (BuildContext dialogContext) {
        return MediaQuery(
          data: MediaQuery.of(dialogContext).copyWith(
            textScaler: const TextScaler.linear(1.0),
          ),
          child: Dialog(
            backgroundColor: Colors.transparent,
            elevation: 0,
            insetPadding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 32.h),
            child: Container(
              constraints: BoxConstraints(maxHeight: 520.h),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18.r),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.14),
                    blurRadius: 18.r,
                    offset: Offset(0, 6.h),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18.r),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    // 標題與統計摘要
                    Padding(
                      padding: EdgeInsets.fromLTRB(20.w, 20.h, 20.w, 14.h),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            '接送通知發送結果',
                            style: TextStyle(
                              fontSize: 18.sp,
                              fontWeight: FontWeight.w800,
                              color: _navyDark,
                            ),
                          ),
                          SizedBox(height: 10.h),
                          Row(
                            children: <Widget>[
                              _buildResultStatBadge(
                                label: '共 ${result.total} 筆',
                                bgColor: const Color(0xFFF0F2F7),
                                textColor: const Color(0xFF4A5568),
                              ),
                              SizedBox(width: 8.w),
                              _buildResultStatBadge(
                                label: '成功 ${result.successCount}',
                                bgColor: const Color(0xFFE6F7EE),
                                textColor: const Color(0xFF0A8F55),
                              ),
                              SizedBox(width: 8.w),
                              _buildResultStatBadge(
                                label: '失敗 ${result.failCount}',
                                bgColor: const Color(0xFFFFECEC),
                                textColor: const Color(0xFFD93025),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFECEEF4),
                    ),

                    // 明細列表
                    Flexible(
                      child: sortedItems.isEmpty
                          ? Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 20.w,
                          vertical: 24.h,
                        ),
                        child: Text(
                          result.msg.isNotEmpty
                              ? result.msg
                              : '無回傳明細資料',
                          style: TextStyle(
                            fontSize: 14.sp,
                            color: const Color(0xFF7B8090),
                          ),
                        ),
                      )
                          : ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.symmetric(
                          horizontal: 16.w,
                          vertical: 12.h,
                        ),
                        itemCount: sortedItems.length,
                        separatorBuilder: (_, __) =>
                            SizedBox(height: 8.h),
                        itemBuilder: (BuildContext context, int index) {
                          return _buildSendResultRow(sortedItems[index]);
                        },
                      ),
                    ),

                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFFECEEF4),
                    ),

                    // 底部確認按鈕
                    InkWell(
                      onTap: () => Navigator.of(dialogContext).pop(),
                      child: Container(
                        width: double.infinity,
                        height: 48.h,
                        alignment: Alignment.center,
                        color: _navyDark,
                        child: Text(
                          '知道了',
                          style: TextStyle(
                            fontSize: 16.sp,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildResultStatBadge({
    required String label,
    required Color bgColor,
    required Color textColor,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 4.h),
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

  Widget _buildSendResultRow(PickupSendItemResult item) {
    final bool ok = item.isSuccess;
    final String displayName =
    item.csNm.isNotEmpty ? item.csNm : (item.csNo.isNotEmpty ? item.csNo : '未知學生');
    final String parentNo = (item.parentNo ?? '').trim();
    final String failReason =
    (item.fcmMessage != null && item.fcmMessage!.isNotEmpty)
        ? item.fcmMessage!
        : '推播發送失敗';

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFF5FBF8) : const Color(0xFFFFF7F7),
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(
          color: ok ? const Color(0xFFC8EBD9) : const Color(0xFFFAD2D2),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Icon(
            ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            size: 18.sp,
            color: ok ? const Color(0xFF0A8F55) : const Color(0xFFD93025),
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w700,
                          color: _navyDark,
                        ),
                      ),
                    ),
                    SizedBox(width: 6.w),
                    Container(
                      padding:
                      EdgeInsets.symmetric(horizontal: 7.w, vertical: 2.h),
                      decoration: BoxDecoration(
                        color: ok
                            ? const Color(0xFFE0F5EA)
                            : const Color(0xFFFFE4E4),
                        borderRadius: BorderRadius.circular(8.r),
                      ),
                      child: Text(
                        ok ? '已通知' : '發送失敗',
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w700,
                          color: ok
                              ? const Color(0xFF0A8F55)
                              : const Color(0xFFD93025),
                        ),
                      ),
                    ),
                  ],
                ),
                if (parentNo.isNotEmpty) ...[
                  SizedBox(height: 3.h),
                  Text(
                    '主要家長：$parentNo',
                    style: TextStyle(
                      fontSize: 12.sp,
                      color: const Color(0xFF6B7280),
                    ),
                  ),
                ],
                if (!ok) ...[
                  SizedBox(height: 3.h),
                  Text(
                    '原因：$failReason',
                    style: TextStyle(
                      fontSize: 12.sp,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFFD93025),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<PickupStudentItem> filtered = _filteredStudents;
    final List<PickupStudentItem> selectedList = _selectedStudents;
    final bool canPop = Navigator.of(context).canPop();

    return PopScope(
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        _removeDropdownOverlay(notify: false);
        _removeToastOverlay();
      },
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: const TextScaler.linear(1.0),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () {
            FocusScope.of(context).unfocus();
            if (_dropdownOverlay != null) {
              _removeDropdownOverlay();
            }
          },
          child: Scaffold(
            backgroundColor: _bgColor,
            body: SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    SizedBox(height: 12.h),
                    // 標題列（由首頁推入時顯示返回鍵）
                    Row(
                      children: <Widget>[
                        if (canPop) ...[
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              _removeDropdownOverlay(notify: false);
                              _removeToastOverlay();
                              Navigator.of(context).pop();
                            },
                            child: Padding(
                              padding: EdgeInsets.only(
                                right: 8.w,
                                top: 4.h,
                                bottom: 4.h,
                              ),
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 20.sp,
                                color: _navyDark,
                              ),
                            ),
                          ),
                        ],
                        Text(
                          '接送通知',
                          style: TextStyle(
                            fontSize: 22.sp,
                            fontWeight: FontWeight.w800,
                            color: _navyDark,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 14.h),

                    // 班級下拉選單
                    CompositedTransformTarget(
                      link: _dropdownLayerLink,
                      child: GestureDetector(
                        key: _dropdownTriggerKey,
                        onTap: _toggleDropdown,
                        child: Container(
                          height: 44.h,
                          padding: EdgeInsets.symmetric(horizontal: 16.w),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14.r),
                            border: Border.all(color: const Color(0xFFE5E7EF)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  _selectedClassLabel,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 15.sp,
                                    fontWeight: FontWeight.w500,
                                    color: _navyDark,
                                  ),
                                ),
                              ),
                              Icon(
                                _dropdownOverlay != null
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: const Color(0xFF8C92A4),
                                size: 22.sp,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 12.h),

                    // 搜尋列 + 全選按鈕
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Container(
                            height: 40.h,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFEBECEF),
                              borderRadius: BorderRadius.circular(12.r),
                              border: Border.all(
                                color: const Color(0xFFD9DCE5),
                              ),
                            ),
                            child: TextField(
                              controller: _searchController,
                              textAlignVertical: TextAlignVertical.center,
                              onChanged: (String value) {
                                setState(() {
                                  _searchKeyword = value;
                                });
                              },
                              style: TextStyle(
                                fontSize: 14.sp,
                                color: _navyDark,
                              ),
                              decoration: InputDecoration(
                                hintText: '搜尋學生姓名…',
                                hintStyle: TextStyle(
                                  fontSize: 14.sp,
                                  color: const Color(0xFFB1B5C3),
                                ),
                                border: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 14.w,
                                  vertical: 0,
                                ),
                                suffixIcon: _searchKeyword.isNotEmpty
                                    ? IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: BoxConstraints(
                                    minWidth: 36.w,
                                    minHeight: 36.h,
                                  ),
                                  icon: Icon(
                                    Icons.close_rounded,
                                    size: 18.sp,
                                    color: const Color(0xFF8C92A4),
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {
                                      _searchKeyword = '';
                                    });
                                  },
                                )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                        SizedBox(width: 10.w),
                        InkWell(
                          onTap: _toggleSelectAllFiltered,
                          borderRadius: BorderRadius.circular(20.r),
                          child: Container(
                            height: 36.h,
                            padding: EdgeInsets.symmetric(horizontal: 14.w),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: _isAllFilteredSelected
                                  ? _selectedAccent
                                  : const Color(0xFFE8EAFF),
                              borderRadius: BorderRadius.circular(20.r),
                            ),
                            child: Text(
                              _isAllFilteredSelected ? '取消' : '全選',
                              style: TextStyle(
                                fontSize: 13.sp,
                                fontWeight: FontWeight.w600,
                                color: _isAllFilteredSelected
                                    ? Colors.white
                                    : _selectedAccent,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 14.h),

                    // 學生三欄網格清單
                    Expanded(
                      child: _buildStudentGridBody(filtered),
                    ),

                    SizedBox(height: 10.h),

                    // 已選列（已選：王小明 陳怡君 張志偉 3 人）
                    _buildSelectedSummaryBar(selectedList),

                    SizedBox(height: 10.h),
                    const Divider(
                      height: 1,
                      thickness: 1,
                      color: Color(0xFF5D6270),
                    ),
                    SizedBox(height: 16.h),

                    // 通知家長接送按鈕
                    _buildSubmitButton(),
                    SizedBox(height: 16.h),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStudentGridBody(List<PickupStudentItem> students) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14.sp, color: Colors.red.shade700),
            ),
            SizedBox(height: 12.h),
            ElevatedButton(
              onPressed: _loadStudents,
              child: const Text('重新載入'),
            ),
          ],
        ),
      );
    }

    if (students.isEmpty) {
      return RefreshIndicator(
        onRefresh: _loadStudents,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: <Widget>[
            SizedBox(height: 80.h),
            Center(
              child: Text(
                '查無符合條件的學生',
                style: TextStyle(
                  fontSize: 14.sp,
                  color: const Color(0xFF8C92A4),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadStudents,
      child: GridView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(bottom: 6.h),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          crossAxisSpacing: 8.w,
          mainAxisSpacing: 8.h,
          childAspectRatio: 1.48,
        ),
        itemCount: students.length,
        itemBuilder: (BuildContext context, int index) {
          final PickupStudentItem student = students[index];
          final bool isSelected = _selectedCsNos.contains(student.csNo);
          return _buildStudentCard(student, isSelected);
        },
      ),
    );
  }

  Widget _buildStudentCard(PickupStudentItem student, bool isSelected) {
    return GestureDetector(
      onTap: () => _toggleStudent(student.csNo),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        decoration: BoxDecoration(
          color: isSelected ? _selectedBg : _unselectedBg,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(
            color: isSelected ? _selectedAccent : _unselectedBorder,
            width: isSelected ? 1.6 : 1.0,
          ),
        ),
        child: Stack(
          children: <Widget>[
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 30.w,
                    height: 30.w,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color:
                      isSelected ? _selectedAccent : _unselectedAvatarBg,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      student.avatarText,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight: FontWeight.w700,
                        color:
                        isSelected ? Colors.white : const Color(0xFF4A4E5A),
                      ),
                    ),
                  ),
                  SizedBox(height: 5.h),
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4.w),
                    child: Text(
                      student.csNm,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.sp,
                        fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected
                            ? _selectedAccent
                            : const Color(0xFF4A4E5A),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (isSelected)
              Positioned(
                top: 5.h,
                right: 5.w,
                child: Container(
                  width: 15.w,
                  height: 15.w,
                  decoration: const BoxDecoration(
                    color: _selectedAccent,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    size: 10.sp,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedSummaryBar(List<PickupStudentItem> selectedList) {
    return SizedBox(
      height: 28.h,
      child: Row(
        children: <Widget>[
          Text(
            '已選：',
            style: TextStyle(
              fontSize: 12.sp,
              color: const Color(0xFF7B8090),
            ),
          ),
          Expanded(
            child: selectedList.isEmpty
                ? Text(
              '尚未選擇學生',
              style: TextStyle(
                fontSize: 12.sp,
                color: const Color(0xFFB1B5C3),
              ),
            )
                : SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: <Widget>[
                  ...selectedList.map(
                        (PickupStudentItem s) => Container(
                      margin: EdgeInsets.only(right: 6.w),
                      padding: EdgeInsets.symmetric(
                        horizontal: 8.w,
                        vertical: 3.h,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4FF),
                        borderRadius: BorderRadius.circular(12.r),
                        border: Border.all(
                          color: const Color(0xFFBEC1FF),
                        ),
                      ),
                      child: Text(
                        s.csNm,
                        style: TextStyle(
                          fontSize: 11.sp,
                          fontWeight: FontWeight.w500,
                          color: _selectedAccent,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: 8.w,
                      vertical: 3.h,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF3D6),
                      borderRadius: BorderRadius.circular(12.r),
                    ),
                    child: Text(
                      '${selectedList.length} 人',
                      style: TextStyle(
                        fontSize: 11.sp,
                        fontWeight: FontWeight.w600,
                        color: _selectedAccent,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    final bool enabled = _selectedCsNos.isNotEmpty && !_isSubmitting;

    return GestureDetector(
      onTap: enabled ? _onTapNotify : null,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 150),
        opacity: enabled ? 1.0 : 0.45,
        child: Container(
          width: double.infinity,
          height: 52.h,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16.r),
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: <Color>[
                Color(0xFF6697F5),
                Color(0xFF2550B5),
                Color(0xFF173680),
              ],
            ),
            boxShadow: enabled
                ? <BoxShadow>[
              BoxShadow(
                color: const Color(0xFF2550B5).withValues(alpha: 0.28),
                blurRadius: 10.r,
                offset: Offset(0, 4.h),
              ),
            ]
                : <BoxShadow>[],
          ),
          child: _isSubmitting
              ? SizedBox(
            width: 22.w,
            height: 22.w,
            child: const CircularProgressIndicator(
              strokeWidth: 2.4,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          )
              : Text(
            '通知家長接送',
            style: TextStyle(
              fontSize: 18.sp,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 1.0,
            ),
          ),
        ),
      ),
    );
  }
}
