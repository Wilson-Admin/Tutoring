import 'dart:async';
import 'dart:ui';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:geolocator/geolocator.dart';
import '../API/auth_service.dart';
import '../資料結構/AttendanceResponse.dart';
import '../資料結構/Structures.dart';

/// 老師端－上下班打卡頁面（串接 GET / POST /api/tutoring/attendance）
class TeacherAttendancePage extends StatefulWidget {
  final String userName;
  final String roleTitle;
  final String? roleCode;
  final String? depmNo;
  final String? depmNm;
  final LoginData? loginData;
  final List<SchoolRole>? schools;

  const TeacherAttendancePage({
    super.key,
    this.userName = '',
    this.roleTitle = '',
    this.roleCode,
    this.depmNo,
    this.depmNm,
    this.loginData,
    this.schools,
  });

  @override
  State<TeacherAttendancePage> createState() => _TeacherAttendancePageState();
}

class _TeacherAttendancePageState extends State<TeacherAttendancePage> {
  // 頁面配色常數（維持原本設計風格）
  static const Color _bgColor = Color(0xFFF4F6FC);
  static const Color _darkNavy = Color(0xFF14213D);
  static const Color _primaryBlue = Color(0xFF4B6BFD);
  static const Color _cardTopColor = Color(0xFF363E53);
  static const Color _cardBottomColor = Color(0xFF2D3549);
  static const Color _titleColor = Color(0xFF1E293B);
  static const Color _subTextColor = Color(0xFF94A3B8);
  static const Color _borderColor = Color(0xFFECEFF6);

  // ⚠️ 測試用假座標開關（僅於 kDebugMode 生效，Release 正式版會自動走真實 GPS）
  static const bool _useMockLocation = true;

  // 依分校編號對應測試座標（格式：[latitude, longitude]）
  static const Map<String, List<double>> _mockCoordsByDepmNo = {
    '4101': [22.98810852, 120.19975494], // 綠光分校（API 文件範例座標）
    // '4102': [23.xxxx, 120.xxxx],      // 五王分校（測試他校時可補上）
    // '4103': [23.xxxx, 120.xxxx],      // 五王課後
  };
  static const List<double> _defaultMockCoord = [22.98810852, 120.19975494];

  final ScrollController _scrollController = ScrollController();

  // 登入與分校資訊（直接取自 LoginData / SchoolRole 資料結構）
  String _userName = '';
  String _userNo = '';
  String _xApiKey = '';
  String _roleCode = 'T';
  String _depmNo = '';
  String _depmNm = '';
  List<SchoolRole> _schools = [];

  // 查詢月份（預設當月）
  late DateTime _selectedMonth;

  // API 狀態與資料
  bool _isLoadingToday = true;
  bool _isLoadingMonth = true;
  bool _isPunching = false;
  String? _punchingType;
  String? _errorMsg;

  // 請求序號，避免切換分校或月份時舊回應覆蓋新畫面
  int _todayRequestId = 0;
  int _monthRequestId = 0;

  AttendanceDayItem? _todayItem;
  List<AttendanceDayItem> _monthItems = [];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month);
    _initSessionData();
    if (_depmNo.isNotEmpty) {
      _fetchAllAttendance();
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// 直接從 LoginData / SchoolRole 初始化憑證與有效分校清單
  void _initSessionData() {
    final loginData = widget.loginData ?? AuthService.currentLoginData;

    final preferredRole = widget.roleCode?.trim().toUpperCase();
    final rawSchools = widget.schools != null
        ? LoginData(
      userNo: loginData?.userNo ?? '',
      userNm: loginData?.userNm ?? '',
      picLink: loginData?.picLink ?? '',
      signLink: loginData?.signLink ?? '',
      fcm: loginData?.fcm ?? '',
      xApiKey: loginData?.xApiKey ?? '',
      schools: widget.schools!,
    ).getAttendanceSchools(preferredRoleCode: preferredRole)
        : (loginData?.getAttendanceSchools(preferredRoleCode: preferredRole) ??
        const <SchoolRole>[]);

    _userName = widget.userName.trim().isNotEmpty
        ? widget.userName.trim()
        : (loginData?.userNm.trim() ?? '');
    _userNo = loginData?.userNo.trim() ?? '';
    _xApiKey = loginData?.xApiKey.trim() ?? '';
    _schools = rawSchools;

    String depmNo = (widget.depmNo ?? '').trim();
    String depmNm = (widget.depmNm ?? '').trim();
    String roleCode = (preferredRole != null &&
        preferredRole.isNotEmpty &&
        preferredRole != 'P')
        ? preferredRole
        : (loginData?.primaryStaffRoleCode ?? 'T');

    if (depmNo.isNotEmpty) {
      final matched = _schools.where((s) => s.depmNo == depmNo).toList();
      if (matched.isNotEmpty) {
        if (depmNm.isEmpty) depmNm = matched.first.depmNm;
        roleCode = matched.first.roleCode.toUpperCase();
      }
    } else if (_schools.length == 1) {
      // 規格：只有一所就自動選取
      depmNo = _schools.first.depmNo;
      depmNm = _schools.first.depmNm;
      roleCode = _schools.first.roleCode.toUpperCase();
    } else {
      // 規格：多所由老師於上方下拉選單選擇
      depmNo = '';
      depmNm = '';
    }

    _depmNo = depmNo;
    _depmNm = depmNm;
    _roleCode = roleCode;

    if (kDebugMode) {
      debugPrint(
        '[Attendance] userNo=$_userNo, roleCode=$_roleCode, '
            'schools=${_schools.map((e) => '${e.depmNo}:${e.depmNm}(${e.roleCode})').toList()}, '
            'selectedDepmNo=$_depmNo',
      );
    }

    if (_depmNo.isEmpty) {
      _isLoadingToday = false;
      _isLoadingMonth = false;
      _errorMsg = _schools.length > 1
          ? '請先於上方下拉選單選擇任職分校後查詢與打卡。'
          : '尚未取得分校編號 (depmNo)，請先確認登入資料。';
    }
  }

  /// 切換分校後清空舊狀態並整頁重新載入資料
  void _onSchoolChanged(String? newDepmNo) {
    if (newDepmNo == null || newDepmNo.isEmpty || newDepmNo == _depmNo) return;
    if (_isPunching) return;

    final matched = _schools.where((s) => s.depmNo == newDepmNo).toList();
    if (matched.isEmpty) return;

    final selected = matched.first;
    FocusScope.of(context).unfocus();

    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }

    setState(() {
      _depmNo = selected.depmNo;
      _depmNm = selected.depmNm;
      if (selected.roleCode.isNotEmpty) {
        _roleCode = selected.roleCode.toUpperCase();
      }
      _todayItem = null;
      _monthItems = [];
      _errorMsg = null;
      _isLoadingToday = true;
      _isLoadingMonth = true;
    });

    _fetchAllAttendance();
  }

  /// 同步載入今日出勤（不帶日期條件）與所選月份出勤明細
  Future<void> _fetchAllAttendance() async {
    if (_depmNo.isEmpty) return;
    await Future.wait([
      _fetchTodayAttendance(),
      _fetchMonthAttendance(),
    ]);
  }

  /// 查詢今日出勤：GET /api/tutoring/attendance?depmNo={depmNo}
  Future<void> _fetchTodayAttendance() async {
    if (_depmNo.isEmpty) return;

    final reqId = ++_todayRequestId;
    final targetDepmNo = _depmNo;
    final targetRoleCode = _roleCode;

    if (mounted) {
      setState(() {
        _isLoadingToday = true;
      });
    }

    final res = await AuthService.getAttendance(
      depmNo: targetDepmNo,
      userNo: _userNo,
      xApiKey: _xApiKey,
      roleCode: targetRoleCode,
    );

    if (!mounted || reqId != _todayRequestId) return;

    setState(() {
      _todayItem = (res.success && res.items.isNotEmpty) ? res.items.first : null;
      _isLoadingToday = false;
    });
  }

  /// 查詢指定月份出勤：GET /api/tutoring/attendance?depmNo={depmNo}&month=yyyy-MM
  Future<void> _fetchMonthAttendance() async {
    if (_depmNo.isEmpty) return;

    final reqId = ++_monthRequestId;
    final targetDepmNo = _depmNo;
    final targetRoleCode = _roleCode;
    final monthStr = _formatMonthParam(_selectedMonth);

    if (mounted) {
      setState(() {
        _isLoadingMonth = true;
        _errorMsg = null;
      });
    }

    final res = await AuthService.getAttendance(
      depmNo: targetDepmNo,
      month: monthStr,
      userNo: _userNo,
      xApiKey: _xApiKey,
      roleCode: targetRoleCode,
    );

    if (!mounted || reqId != _monthRequestId) return;

    if (res.success) {
      final items = List<AttendanceDayItem>.from(res.items)
        ..sort((a, b) => b.date.compareTo(a.date));

      final todayDateStr = _formatDateParam(DateTime.now());
      AttendanceDayItem? matchedToday;
      for (final item in items) {
        if (item.date == todayDateStr) {
          matchedToday = item;
          break;
        }
      }

      setState(() {
        _monthItems = items;
        if (_todayItem == null && matchedToday != null) {
          _todayItem = matchedToday;
        }
        _isLoadingMonth = false;
        _errorMsg = null;
      });
    } else {
      setState(() {
        _monthItems = [];
        _isLoadingMonth = false;
        _errorMsg =
        res.message.isNotEmpty ? res.message : '取得出勤資料失敗，請稍後再試。';
      });
    }
  }

  // ==========================================
  // 手動 GPS 打卡流程（POST /api/tutoring/attendance）
  // ==========================================

  Future<void> _onPunchPressed(String type) async {
    if (_isPunching || _isLoadingToday) return;

    // 1. 必須有選定的 depmNo
    if (_depmNo.isEmpty) {
      if (_schools.isNotEmpty) {
        _showSchoolPicker();
      } else {
        await _showInfoDialog(
          title: '無法打卡',
          message: '尚未取得有效的任職分校編號 (depmNo)，請重新登入後再試。',
          isError: true,
        );
      }
      return;
    }

    // 2. 檢查登入驗證資訊
    if (_userNo.isEmpty || _xApiKey.isEmpty) {
      await _showInfoDialog(
        title: '無法打卡',
        message: '尚未取得登入驗證資訊，請重新登入後再試。',
        isError: true,
      );
      return;
    }

    // 3. 打卡確認彈窗（顯示選定分校，多校時提供切換分校按鈕）
    final typeLabel = _punchTypeToLabel(type);
    final schoolDisplay =
    _depmNm.isNotEmpty ? '$_depmNm（$_depmNo）' : '分校 $_depmNo';

    final action = await _showConfirmPunchDialog(
      typeLabel: typeLabel,
      schoolDisplay: schoolDisplay,
    );
    if (!mounted) return;
    if (action == 'switch') {
      _showSchoolPicker();
      return;
    }
    if (action != 'confirm') return;

    setState(() {
      _isPunching = true;
      _punchingType = type;
    });

    try {
      // 4. 取得 GPS 座標（Debug 開啟假座標時直接餵測試座標）
      late final double latitude;
      late final double longitude;

      if (kDebugMode && _useMockLocation) {
        final coord = _mockCoordsByDepmNo[_depmNo] ?? _defaultMockCoord;
        latitude = coord[0];
        longitude = coord[1];
        debugPrint(
          '[GPS][MOCK] 使用假座標打卡 depmNo=$_depmNo -> lat=$latitude, lng=$longitude',
        );
      } else {
        final position = await _getCurrentPositionWithHandling();
        if (position == null || !mounted) return;
        latitude = position.latitude;
        longitude = position.longitude;
      }

      // 5. 呼叫 POST /api/tutoring/attendance
      final res = await AuthService.submitAttendance(
        depmNo: _depmNo,
        type: type,
        latitude: latitude,
        longitude: longitude,
        userNo: _userNo,
        xApiKey: _xApiKey,
        roleCode: _roleCode,
      );

      if (!mounted) return;

      if (res.success) {
        final att = res.attendance;
        final lines = <String>[
          '分校：$schoolDisplay',
          if (att != null && att.time.isNotEmpty) '時間：${att.time}',
          if (att != null && att.distance != null && att.allowedRange != null)
            '距離：${_formatMeters(att.distance!)}（允許範圍 ${_formatMeters(att.allowedRange!)}）',
        ];

        await _showInfoDialog(
          title: res.message.isNotEmpty ? res.message : '$typeLabel成功',
          message: lines.join('\n'),
          isSuccess: true,
        );

        // 打卡成功後重新同步今日狀態與本月出勤明細
        await _fetchAllAttendance();
      } else {
        final lines = <String>[
          if (res.message.isNotEmpty) res.message else '$typeLabel失敗，請稍後再試。',
          if (res.distance != null && res.allowedRange != null)
            '目前距離：${_formatMeters(res.distance!)}\n允許範圍：${_formatMeters(res.allowedRange!)}',
        ];

        await _showInfoDialog(
          title: '$typeLabel失敗',
          message: lines.join('\n\n'),
          isError: true,
        );

        // 若與後端狀態不同步（例如重複打卡、已下班、外出中），重新載入今日狀態
        if (res.message.contains('今日已完成') ||
            res.message.contains('外出狀態') ||
            res.message.contains('請先執行')) {
          await _fetchAllAttendance();
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isPunching = false;
          _punchingType = null;
        });
      }
    }
  }

  /// 取得目前手機 GPS 位置，未開定位、未授權或異常時顯示具體原因
  Future<Position?> _getCurrentPositionWithHandling() async {
    final sw = Stopwatch()..start();
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (kDebugMode) {
        debugPrint('[GPS] isLocationServiceEnabled=$serviceEnabled');
      }
      if (!serviceEnabled) {
        if (!mounted) return null;
        final goSettings = await _showActionDialog(
          title: '定位服務未開啟',
          message: '請先開啟手機的定位（GPS）服務，才能驗證打卡位置。',
          confirmText: '前往開啟',
        );
        if (goSettings == true) {
          await Geolocator.openLocationSettings();
        }
        return null;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (kDebugMode) {
        debugPrint('[GPS] checkPermission=$permission');
      }
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (kDebugMode) {
          debugPrint('[GPS] requestPermission=$permission');
        }
      }

      if (permission == LocationPermission.denied) {
        if (!mounted) return null;
        await _showInfoDialog(
          title: '需要定位權限',
          message: '請允許使用位置資訊，以便驗證您是否位於允許打卡範圍內。',
          isError: true,
        );
        return null;
      }

      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return null;
        final goSettings = await _showActionDialog(
          title: '定位權限已停用',
          message: '您已停用本 App 的定位權限，請至系統設定開啟後再打卡。',
          confirmText: '前往設定',
        );
        if (goSettings == true) {
          await Geolocator.openAppSettings();
        }
        return null;
      }

      final pos = await _requestPositionWithFallback();
      if (kDebugMode) {
        debugPrint(
          '[GPS] 定位成功 (${sw.elapsedMilliseconds}ms): '
              'lat=${pos.latitude}, lng=${pos.longitude}, '
              'accuracy=${pos.accuracy}m, time=${pos.timestamp}',
        );
      }
      return pos;
    } on MissingPluginException catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[GPS] MissingPluginException: $e\n$stack');
      }
      if (!mounted) return null;
      await _showInfoDialog(
        title: '定位外掛未載入',
        message: '請完全停止 App 後重新編譯安裝（請勿僅使用 Hot Reload）。',
        isError: true,
      );
      return null;
    } on PermissionDefinitionsNotFoundException catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[GPS] PermissionDefinitionsNotFoundException: $e\n$stack');
      }
      if (!mounted) return null;
      await _showInfoDialog(
        title: '尚未設定定位權限宣告',
        message: '請確認 AndroidManifest.xml 或 Info.plist 已加入定位權限設定並重新編譯。',
        isError: true,
      );
      return null;
    } on LocationServiceDisabledException catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[GPS] LocationServiceDisabledException: $e\n$stack');
      }
      if (!mounted) return null;
      final goSettings = await _showActionDialog(
        title: '定位服務未開啟',
        message: '請先開啟手機的定位（GPS）服務，才能驗證打卡位置。',
        confirmText: '前往開啟',
      );
      if (goSettings == true) {
        await Geolocator.openLocationSettings();
      }
      return null;
    } on PermissionDeniedException catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[GPS] PermissionDeniedException: $e\n$stack');
      }
      if (!mounted) return null;
      await _showInfoDialog(
        title: '定位權限不足',
        message: '無法存取位置資訊，請確認已允許本 App 使用精確定位權限。',
        isError: true,
      );
      return null;
    } on TimeoutException catch (e, stack) {
      if (kDebugMode) {
        debugPrint('[GPS] TimeoutException (${sw.elapsedMilliseconds}ms): $e\n$stack');
      }
      if (!mounted) return null;
      await _showInfoDialog(
        title: '定位逾時',
        message: '取得 GPS 位置逾時，請確認位於收訊良好處或開啟 Wi-Fi 輔助定位後再試一次。',
        isError: true,
      );
      return null;
    } catch (e, stack) {
      if (kDebugMode) {
        debugPrint(
          '[GPS] 未知錯誤 (${sw.elapsedMilliseconds}ms): '
              '${e.runtimeType} - $e\n$stack',
        );
      }
      if (!mounted) return null;
      final detail = kDebugMode ? '\n\n[Debug] ${e.runtimeType}: $e' : '';
      await _showInfoDialog(
        title: '定位失敗',
        message: '無法取得目前 GPS 座標，請稍後再試。$detail',
        isError: true,
      );
      return null;
    }
  }

  /// 取得定位座標（Android 主查詢失敗時改用 LocationManager 備援，最後嘗試 2 分鐘內快取）
  Future<Position> _requestPositionWithFallback() async {
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;

    try {
      final settings = isAndroid
          ? AndroidSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 12),
      )
          : AppleSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: const Duration(seconds: 15),
      );
      return await Geolocator.getCurrentPosition(locationSettings: settings);
    } catch (firstError) {
      if (firstError is MissingPluginException ||
          firstError is PermissionDefinitionsNotFoundException ||
          firstError is LocationServiceDisabledException ||
          firstError is PermissionDeniedException) {
        rethrow;
      }

      if (kDebugMode) {
        debugPrint('[GPS] 主要定位失敗，改用備援方式: ${firstError.runtimeType} - $firstError');
      }

      // Android 備援：改走系統原生 LocationManager（避開無 GMS 或 FusedLocationProvider 問題）
      if (isAndroid) {
        try {
          return await Geolocator.getCurrentPosition(
            locationSettings: AndroidSettings(
              accuracy: LocationAccuracy.medium,
              forceLocationManager: true,
              timeLimit: const Duration(seconds: 12),
            ),
          );
        } catch (secondError) {
          if (kDebugMode) {
            debugPrint(
              '[GPS] Android LocationManager 備援失敗: '
                  '${secondError.runtimeType} - $secondError',
            );
          }
        }
      }

      // 最後備援：若有 2 分鐘內的最後已知位置則採用，避免室內短暫抓不到訊號
      final lastPos = await Geolocator.getLastKnownPosition();
      if (lastPos != null) {
        final ageSeconds =
        DateTime.now().difference(lastPos.timestamp).inSeconds.abs();
        if (kDebugMode) {
          debugPrint('[GPS] lastKnownPosition age=${ageSeconds}s');
        }
        if (ageSeconds <= 120) {
          return lastPos;
        }
      }

      rethrow;
    }
  }

  // ==========================================
  // 資料計算（全部源自 API 回傳值）
  // ==========================================

  String get _displayName {
    if (_userName.isNotEmpty) return _userName;
    if (AuthService.userNameNotifier.value.trim().isNotEmpty) {
      return AuthService.userNameNotifier.value.trim();
    }
    return _userNo.isNotEmpty ? _userNo : '員工';
  }

  String get _displaySubtitle {
    final roleLabel = widget.roleTitle.trim().isNotEmpty
        ? widget.roleTitle.trim()
        : _roleCodeToLabel(_roleCode);

    if (_depmNm.isNotEmpty && _depmNo.isNotEmpty) {
      return '$_depmNm（$_depmNo）· $roleLabel';
    }
    if (_depmNm.isNotEmpty) {
      return '$_depmNm · $roleLabel';
    }
    if (_depmNo.isNotEmpty) {
      return '分校 $_depmNo · $roleLabel';
    }
    if (_schools.length > 1) {
      return '請選擇任職分校 · $roleLabel';
    }
    return roleLabel;
  }

  String get _todayBadgeLabel {
    final dateStr = (_todayItem != null && _todayItem!.date.isNotEmpty)
        ? _formatMonthDay(_todayItem!.date)
        : _formatMonthDay(_formatDateParam(DateTime.now()));
    final statusText = _todayStatusLabel;
    return '今日 $dateStr · $statusText';
  }

  String get _todayStatusLabel {
    if (_depmNo.isEmpty) return '未選分校';
    if (_isLoadingToday) return '載入中';
    if (_todayItem == null) return '尚未打卡';
    return _todayItem!.displayStatusNm;
  }

  String get _todayClockInDisplay {
    if (_depmNo.isEmpty) return '--:--';
    if (_isLoadingToday) return '...';
    final raw = _todayItem?.clockInTime;
    return (raw != null && raw.isNotEmpty) ? raw : '--:--';
  }

  String get _todayClockOutDisplay {
    if (_depmNo.isEmpty) return '--:--';
    if (_isLoadingToday) return '...';
    final raw = _todayItem?.clockOutTime;
    return (raw != null && raw.isNotEmpty) ? raw : '--:--';
  }

  /// 本月有打卡紀錄天數
  int get _attendanceDays =>
      _monthItems.where((item) => item.records.isNotEmpty).length;

  /// 本月外出次數（type == 'W'）
  int get _outingCount => _monthItems.fold<int>(
    0,
        (sum, item) =>
    sum + item.records.where((r) => r.type.toUpperCase() == 'W').length,
  );

  /// 本月已下班天數（status == 'O'）
  int get _completedDays =>
      _monthItems.where((item) => item.status?.toUpperCase() == 'O').length;

  /// 本月累計時數（僅計算有上班 I 與下班 O 的日期，並扣除完整外出 W→B 區段）
  String get _totalHoursText {
    double totalHours = 0;
    for (final item in _monthItems) {
      final h = item.workHours;
      if (h != null) {
        totalHours += h;
      }
    }
    return totalHours == 0 ? '0' : totalHours.toStringAsFixed(1);
  }

  bool get _canGoNextMonth {
    final now = DateTime.now();
    return _selectedMonth.year < now.year ||
        (_selectedMonth.year == now.year && _selectedMonth.month < now.month);
  }

  void _changeMonth(int delta) {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + delta);
    final now = DateTime.now();
    if (next.year > now.year ||
        (next.year == now.year && next.month > now.month)) {
      return;
    }
    setState(() {
      _selectedMonth = next;
    });
    _fetchMonthAttendance();
  }

  // ==========================================
  // UI 建置（維持原本視覺風格）
  // ==========================================

  @override
  Widget build(BuildContext context) {
    final hasMultipleSchools = _schools.length > 1;

    return Scaffold(
      backgroundColor: _bgColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            if (hasMultipleSchools) _buildSchoolDropdown(),
            Expanded(
              child: RefreshIndicator(
                color: _primaryBlue,
                backgroundColor: Colors.white,
                onRefresh: _fetchAllAttendance,
                child: SingleChildScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: ClampingScrollPhysics(),
                  ),
                  padding: EdgeInsets.fromLTRB(
                    18.w,
                    hasMultipleSchools ? 4.h : 12.h,
                    18.w,
                    28.h,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildPunchCard(),
                      SizedBox(height: 22.h),
                      Row(
                        children: [
                          Text(
                            '本月統計',
                            style: TextStyle(
                              fontSize: 15.sp,
                              fontWeight: FontWeight.w800,
                              color: _titleColor,
                            ),
                          ),
                          const Spacer(),
                          //_buildMonthSwitcher(),
                        ],
                      ),
                      SizedBox(height: 10.h),
                      _buildMonthlyStatsRow(),
                      SizedBox(height: 22.h),
                      Row(
                        children: [
                          Text(
                            '出勤明細',
                            style: TextStyle(
                              fontSize: 15.sp,
                              fontWeight: FontWeight.w800,
                              color: _titleColor,
                            ),
                          ),
                          const Spacer(),
                          if (!_isLoadingMonth && _errorMsg == null)
                            Text(
                              '共 ${_monthItems.length} 筆',
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: _subTextColor,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                        ],
                      ),
                      SizedBox(height: 10.h),
                      _buildAttendanceListCard(),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 頂部導覽列：返回鍵、標題、右側 QR Code 按鈕
  Widget _buildTopBar() {
    return Padding(
      padding: EdgeInsets.fromLTRB(18.w, 12.h, 18.w, 10.h),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 38.w,
              height: 38.w,
              decoration: BoxDecoration(
                color: _darkNavy,
                borderRadius: BorderRadius.circular(12.r),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.chevron_left_rounded,
                color: Colors.white,
                size: 24.sp,
              ),
            ),
          ),
          SizedBox(width: 12.w),
          Text(
            '上下班打卡',
            style: TextStyle(
              fontSize: 18.sp,
              fontWeight: FontWeight.w800,
              color: _titleColor,
            ),
          ),
          const Spacer(),
          GestureDetector(
            onTap: _showQrCodeDialog,
            child: Container(
              width: 38.w,
              height: 38.w,
              decoration: BoxDecoration(
                color: _primaryBlue,
                borderRadius: BorderRadius.circular(12.r),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x4D4B6BFD),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.qr_code_2_rounded,
                color: Colors.white,
                size: 21.sp,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 多分校下拉式選單（選完分校後立即刷新畫面）
  Widget _buildSchoolDropdown() {
    final String? selectedValue =
    _schools.any((s) => s.depmNo == _depmNo) ? _depmNo : null;

    return Padding(
      padding: EdgeInsets.fromLTRB(18.w, 0, 18.w, 8.h),
      child: Container(
        width: double.infinity,
        height: 46.h,
        padding: EdgeInsets.symmetric(horizontal: 14.w),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: _borderColor),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A1E293B),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Icon(
              Icons.apartment_rounded,
              size: 18.sp,
              color: _isPunching ? const Color(0xFFCBD5E1) : _primaryBlue,
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: selectedValue,
                  isExpanded: true,
                  menuMaxHeight: 280.h,
                  dropdownColor: Colors.white,
                  borderRadius: BorderRadius.circular(14.r),
                  elevation: 4,
                  icon: Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 22.sp,
                    color: _isPunching
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF64748B),
                  ),
                  hint: Text(
                    '請選擇任職分校',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w500,
                      color: _subTextColor,
                    ),
                  ),
                  selectedItemBuilder: (context) {
                    return _schools.map((school) {
                      final label = school.depmNm.isNotEmpty
                          ? '${school.depmNm}（${school.depmNo}）'
                          : school.depmNo;
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5.sp,
                            fontWeight: FontWeight.w700,
                            color: _isPunching
                                ? const Color(0xFF94A3B8)
                                : _titleColor,
                          ),
                        ),
                      );
                    }).toList();
                  },
                  items: _schools.map((school) {
                    final isSelected = school.depmNo == _depmNo;
                    final label = school.depmNm.isNotEmpty
                        ? '${school.depmNm}（${school.depmNo}）'
                        : school.depmNo;
                    return DropdownMenuItem<String>(
                      value: school.depmNo,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5.sp,
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color:
                                isSelected ? _primaryBlue : _titleColor,
                              ),
                            ),
                          ),
                          if (isSelected) ...[
                            SizedBox(width: 8.w),
                            Icon(
                              Icons.check_rounded,
                              size: 18.sp,
                              color: _primaryBlue,
                            ),
                          ],
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: _isPunching ? null : _onSchoolChanged,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 深色打卡主卡片
  Widget _buildPunchCard() {
    final todayOutings = _todayItem?.outingSummaryText;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(18.w),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_cardTopColor, _cardBottomColor],
        ),
        borderRadius: BorderRadius.circular(22.r),
        boxShadow: const [
          BoxShadow(
            color: Color(0x221E293B),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _displayName,
                      style: TextStyle(
                        fontSize: 17.sp,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    SizedBox(height: 3.h),
                    Text(
                      _displaySubtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.sp,
                        color: const Color(0xFFB5BECE),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: 8.w),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 5.h),
                decoration: BoxDecoration(
                  color: const Color(0x26FFFFFF),
                  borderRadius: BorderRadius.circular(20.r),
                ),
                child: Text(
                  _todayBadgeLabel,
                  style: TextStyle(
                    fontSize: 11.sp,
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 16.h),
          Row(
            children: [
              Expanded(
                child: _buildTimeSlotCard(
                  label: '上班打卡',
                  time: _todayClockInDisplay,
                ),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: _buildTimeSlotCard(
                  label: '下班打卡',
                  time: _todayClockOutDisplay,
                ),
              ),
            ],
          ),
          if (todayOutings != null && todayOutings.isNotEmpty) ...[
            SizedBox(height: 10.h),
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
              decoration: BoxDecoration(
                color: const Color(0x14FFFFFF),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Text(
                todayOutings,
                style: TextStyle(
                  fontSize: 11.5.sp,
                  color: const Color(0xFFD5DCE8),
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
          SizedBox(height: 16.h),
          _buildPunchActionButtons(),
        ],
      ),
    );
  }

  /// 依目前該校當日狀態動態呈現 I / W / B / O 手動 GPS 打卡按鈕
  Widget _buildPunchActionButtons() {
    if (_depmNo.isEmpty) {
      return _buildSingleActionButton(
        label: _schools.length > 1 ? '選擇任職分校' : '尚未設定分校',
        icon: Icons.apartment_rounded,
        onPressed: _schools.length > 1 ? _showSchoolPicker : null,
      );
    }

    if (_isLoadingToday && !_isPunching) {
      return _buildSingleActionButton(
        label: '狀態載入中...',
        icon: Icons.access_time_rounded,
        onPressed: null,
        isLoading: true,
      );
    }

    final status = _todayItem?.status?.toUpperCase();
    switch (status) {
      case 'I': // 上班中：提供 外出 (W) 與 下班 (O)
      case 'B': // 已返回：提供 外出 (W) 與 下班 (O)
        return Row(
          children: [
            Expanded(
              child: _buildSingleActionButton(
                label: _isPunching && _punchingType == 'W'
                    ? '定位打卡中...'
                    : '外出打卡',
                icon: Icons.directions_walk_rounded,
                isSecondary: true,
                isLoading: _isPunching && _punchingType == 'W',
                onPressed: _isPunching ? null : () => _onPunchPressed('W'),
              ),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: _buildSingleActionButton(
                label: _isPunching && _punchingType == 'O'
                    ? '定位打卡中...'
                    : '下班打卡',
                icon: Icons.access_time_rounded,
                isLoading: _isPunching && _punchingType == 'O',
                onPressed: _isPunching ? null : () => _onPunchPressed('O'),
              ),
            ),
          ],
        );
      case 'W': // 外出中：僅允許 返回 (B)
        return _buildSingleActionButton(
          label:
          _isPunching && _punchingType == 'B' ? '定位打卡中...' : '返回打卡',
          icon: Icons.replay_rounded,
          isLoading: _isPunching && _punchingType == 'B',
          onPressed: _isPunching ? null : () => _onPunchPressed('B'),
        );
      case 'O': // 已下班：當日不得再打卡
        return _buildSingleActionButton(
          label: '今日已下班',
          icon: Icons.check_circle_outline_rounded,
          isDisabledStyle: true,
          onPressed: null,
        );
      default: // 尚未打卡：僅允許 上班 (I)
        return _buildSingleActionButton(
          label:
          _isPunching && _punchingType == 'I' ? '定位打卡中...' : '上班打卡',
          icon: Icons.access_time_rounded,
          isLoading: _isPunching && _punchingType == 'I',
          onPressed: _isPunching ? null : () => _onPunchPressed('I'),
        );
    }
  }

  Widget _buildSingleActionButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    bool isSecondary = false,
    bool isDisabledStyle = false,
    bool isLoading = false,
  }) {
    final bgColor = isDisabledStyle
        ? const Color(0x24FFFFFF)
        : (isSecondary ? const Color(0x26FFFFFF) : Colors.white);
    final fgColor = isDisabledStyle
        ? const Color(0xFFCBD5E1)
        : (isSecondary ? Colors.white : _titleColor);
    final iconColor = isDisabledStyle
        ? const Color(0xFFCBD5E1)
        : (isSecondary ? Colors.white : const Color(0xFF2D3648));

    return SizedBox(
      width: double.infinity,
      height: 46.h,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: bgColor,
          foregroundColor: fgColor,
          disabledBackgroundColor:
          bgColor.withValues(alpha: isDisabledStyle ? 0.24 : 0.72),
          disabledForegroundColor: fgColor,
          elevation: 0,
          shadowColor: Colors.transparent,
          padding: EdgeInsets.symmetric(horizontal: 10.w),
          side: isSecondary
              ? const BorderSide(color: Color(0x47FFFFFF), width: 1)
              : BorderSide.none,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14.r),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isLoading)
              SizedBox(
                width: 16.w,
                height: 16.w,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: iconColor,
                ),
              )
            else
              Icon(
                icon,
                size: 17.sp,
                color: iconColor,
              ),
            SizedBox(width: 7.w),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5.sp,
                  fontWeight: FontWeight.w700,
                  color: fgColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTimeSlotCard({
    required String label,
    required String time,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
      decoration: BoxDecoration(
        color: const Color(0x1CFFFFFF),
        borderRadius: BorderRadius.circular(14.r),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11.sp,
              color: const Color(0xFFB0B8C9),
              fontWeight: FontWeight.w500,
            ),
          ),
          SizedBox(height: 6.h),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              time,
              style: TextStyle(
                fontSize: 21.sp,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0.6,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 精簡月份切換器（對應 API month=yyyy-MM）
  Widget _buildMonthSwitcher() {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 3.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: _borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: () => _changeMonth(-1),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 2.h),
              child: Icon(
                Icons.chevron_left_rounded,
                size: 18.sp,
                color: _titleColor,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 4.w),
            child: Text(
              _formatMonthParam(_selectedMonth),
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w700,
                color: _titleColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          GestureDetector(
            onTap: _canGoNextMonth ? () => _changeMonth(1) : null,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 4.w, vertical: 2.h),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 18.sp,
                color: _canGoNextMonth ? _titleColor : const Color(0xFFCBD5E1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 本月統計四格卡片（數值皆由 API 回傳計算）
  Widget _buildMonthlyStatsRow() {
    return Row(
      children: [
        _buildStatCard(
          value: _isLoadingMonth || _depmNo.isEmpty ? '-' : '$_attendanceDays',
          label: '出勤 天',
          valueColor: const Color(0xFF10B981),
        ),
        SizedBox(width: 8.w),
        _buildStatCard(
          value: _isLoadingMonth || _depmNo.isEmpty ? '-' : '$_outingCount',
          label: '外出 次',
          valueColor: const Color(0xFFF59E0B),
        ),
        SizedBox(width: 8.w),
        _buildStatCard(
          value: _isLoadingMonth || _depmNo.isEmpty ? '-' : '$_completedDays',
          label: '已下班 天',
          valueColor: const Color(0xFF4F6BF6),
        ),
        SizedBox(width: 8.w),
        _buildStatCard(
          value: _isLoadingMonth || _depmNo.isEmpty ? '-' : _totalHoursText,
          label: '時數 hr',
          valueColor: _titleColor,
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required String value,
    required String label,
    required Color valueColor,
  }) {
    return Expanded(
      child: Container(
        padding: EdgeInsets.symmetric(vertical: 14.h, horizontal: 4.w),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.r),
          border: Border.all(color: _borderColor),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A1E293B),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 18.sp,
                  fontWeight: FontWeight.w800,
                  color: valueColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            SizedBox(height: 4.h),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.sp,
                color: _subTextColor,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 出勤明細列表卡片
  Widget _buildAttendanceListCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: _borderColor),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A1E293B),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: _buildListBody(),
    );
  }

  Widget _buildListBody() {
    if (_isLoadingMonth) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 36.h),
        child: const Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: _primaryBlue,
            ),
          ),
        ),
      );
    }

    if (_errorMsg != null) {
      final needsSchoolSelect = _depmNo.isEmpty && _schools.length > 1;
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 28.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _errorMsg!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.sp,
                color: const Color(0xFF64748B),
              ),
            ),
            SizedBox(height: 12.h),
            TextButton(
              onPressed: needsSchoolSelect
                  ? _showSchoolPicker
                  : _fetchAllAttendance,
              child: Text(
                needsSchoolSelect ? '選擇分校' : '重新載入',
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w700,
                  color: _primaryBlue,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_monthItems.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 36.h),
        child: Center(
          child: Text(
            '本月尚無出勤紀錄',
            style: TextStyle(
              fontSize: 13.sp,
              color: _subTextColor,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      );
    }

    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      itemCount: _monthItems.length,
      separatorBuilder: (_, __) => const Divider(
        height: 1,
        thickness: 1,
        color: Color(0xFFF1F5F9),
      ),
      itemBuilder: (context, index) => _buildRecordRow(_monthItems[index]),
    );
  }

  Widget _buildRecordRow(AttendanceDayItem item) {
    final startDisplay = _formatShortTime(item.clockInTime) ?? '-';
    final endDisplay = _formatShortTime(item.clockOutTime) ?? '-';
    final hoursText = item.workHoursText;
    final outingText = item.outingSummaryText;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _showDayRecordsDialog(item),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
        child: Row(
          children: [
            SizedBox(
              width: 48.w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text(
                    _formatMonthDay(item.date),
                    style: TextStyle(
                      fontSize: 13.5.sp,
                      fontWeight: FontWeight.w700,
                      color: _titleColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    _weekdayLabel(item.date),
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: _subTextColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: 12.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  RichText(
                    overflow: TextOverflow.ellipsis,
                    text: TextSpan(
                      style: TextStyle(
                        fontSize: 12.5.sp,
                        color: const Color(0xFF475569),
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      children: [
                        TextSpan(text: startDisplay),
                        const TextSpan(
                          text: '  →  ',
                          style: TextStyle(color: Color(0xFF94A3B8)),
                        ),
                        TextSpan(text: endDisplay),
                        if (hoursText != null) ...[
                          const TextSpan(
                            text: '   ·   ',
                            style: TextStyle(color: Color(0xFFCBD5E1)),
                          ),
                          TextSpan(
                            text: hoursText,
                            style: const TextStyle(color: Color(0xFF64748B)),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (outingText != null && outingText.isNotEmpty) ...[
                    SizedBox(height: 4.h),
                    Text(
                      outingText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: _subTextColor,
                        fontWeight: FontWeight.w500,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(width: 8.w),
            _buildStatusBadge(item.status, item.displayStatusNm),
          ],
        ),
      ),
    );
  }

  /// 依 API 回傳的 status 與 statusNm 呈現狀態標籤
  Widget _buildStatusBadge(String? status, String statusNm) {
    late final Color bgColor;
    late final Color textColor;

    switch (status?.toUpperCase()) {
      case 'O': // 已下班
        bgColor = const Color(0xFFE6F9F0);
        textColor = const Color(0xFF0EA86B);
        break;
      case 'I': // 上班中
        bgColor = const Color(0xFFEBF0FF);
        textColor = const Color(0xFF4F6BF6);
        break;
      case 'W': // 外出中
        bgColor = const Color(0xFFFFF4D9);
        textColor = const Color(0xFFE59400);
        break;
      case 'B': // 已返回
        bgColor = const Color(0xFFE0F2FE);
        textColor = const Color(0xFF0284C7);
        break;
      default: // null 尚未打卡
        bgColor = const Color(0xFFF1F5F9);
        textColor = const Color(0xFF64748B);
        break;
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: 11.w, vertical: 4.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12.r),
      ),
      child: Text(
        statusNm,
        style: TextStyle(
          fontSize: 11.sp,
          fontWeight: FontWeight.w700,
          color: textColor,
        ),
      ),
    );
  }

  // ==========================================
  // 簡潔白底彈窗
  // ==========================================

  Future<String?> _showConfirmPunchDialog({
    required String typeLabel,
    required String schoolDisplay,
  }) {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.r),
          ),
          title: Text(
            '確認$typeLabel',
            style: TextStyle(
              fontSize: 16.5.sp,
              fontWeight: FontWeight.w800,
              color: _titleColor,
            ),
          ),
          content: Text(
            '確定要於「$schoolDisplay」執行 GPS $typeLabel嗎？',
            style: TextStyle(
              fontSize: 13.5.sp,
              color: const Color(0xFF475569),
              height: 1.5,
            ),
          ),
          actions: [
            if (_schools.length > 1)
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop('switch'),
                child: Text(
                  '切換分校',
                  style: TextStyle(
                    fontSize: 13.5.sp,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF64748B),
                  ),
                ),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('cancel'),
              child: Text(
                '取消',
                style: TextStyle(
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF94A3B8),
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('confirm'),
              child: Text(
                '確認打卡',
                style: TextStyle(
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w800,
                  color: _primaryBlue,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showInfoDialog({
    required String title,
    required String message,
    bool isSuccess = false,
    bool isError = false,
  }) {
    final accentColor = isSuccess
        ? const Color(0xFF0EA86B)
        : (isError ? const Color(0xFFDC2626) : _primaryBlue);
    final iconData = isSuccess
        ? Icons.check_circle_rounded
        : (isError ? Icons.error_outline_rounded : Icons.info_outline_rounded);

    return showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.r),
          ),
          title: Row(
            children: [
              Icon(iconData, color: accentColor, size: 22.sp),
              SizedBox(width: 8.w),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w800,
                    color: _titleColor,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            message,
            style: TextStyle(
              fontSize: 13.5.sp,
              color: const Color(0xFF475569),
              height: 1.55,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(
                '確定',
                style: TextStyle(
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w700,
                  color: _primaryBlue,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<bool?> _showActionDialog({
    required String title,
    required String message,
    required String confirmText,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.r),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 16.sp,
              fontWeight: FontWeight.w800,
              color: _titleColor,
            ),
          ),
          content: Text(
            message,
            style: TextStyle(
              fontSize: 13.5.sp,
              color: const Color(0xFF475569),
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                '取消',
                style: TextStyle(
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF94A3B8),
                ),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(
                confirmText,
                style: TextStyle(
                  fontSize: 13.5.sp,
                  fontWeight: FontWeight.w800,
                  color: _primaryBlue,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// 點擊某日出勤列，檢視該日 API 回傳的完整逐筆打卡 records
  void _showDayRecordsDialog(AttendanceDayItem item) {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.r),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 16.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '${item.date}（${_weekdayLabel(item.date)}）',
                      style: TextStyle(
                        fontSize: 16.sp,
                        fontWeight: FontWeight.w800,
                        color: _titleColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    _buildStatusBadge(item.status, item.displayStatusNm),
                  ],
                ),
                SizedBox(height: 14.h),
                if (item.records.isEmpty)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 12.h),
                    child: Text(
                      '當日無打卡紀錄',
                      style: TextStyle(fontSize: 13.sp, color: _subTextColor),
                    ),
                  )
                else
                  ...item.records.map(
                        (rec) => Padding(
                      padding: EdgeInsets.only(bottom: 10.h),
                      child: Row(
                        children: [
                          Container(
                            width: 54.w,
                            padding: EdgeInsets.symmetric(vertical: 4.h),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF4F6FC),
                              borderRadius: BorderRadius.circular(8.r),
                            ),
                            child: Text(
                              rec.displayTypeNm,
                              style: TextStyle(
                                fontSize: 12.sp,
                                fontWeight: FontWeight.w700,
                                color: _titleColor,
                              ),
                            ),
                          ),
                          SizedBox(width: 12.w),
                          Text(
                            rec.time,
                            style: TextStyle(
                              fontSize: 14.sp,
                              fontWeight: FontWeight.w700,
                              color: _titleColor,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                          const Spacer(),
                          if (rec.attNo != null)
                            Text(
                              '#${rec.attNo}',
                              style: TextStyle(
                                fontSize: 11.sp,
                                color: _subTextColor,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                SizedBox(height: 6.h),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: Text(
                      '關閉',
                      style: TextStyle(
                        fontSize: 13.5.sp,
                        fontWeight: FontWeight.w700,
                        color: _primaryBlue,
                      ),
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

  /// 若擁有多分校任職，提供分校切換彈窗（與上方下拉選單共用 _onSchoolChanged）
  void _showSchoolPicker() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20.r),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(20.w, 18.h, 20.w, 12.h),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '選擇分校',
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w800,
                    color: _titleColor,
                  ),
                ),
                SizedBox(height: 12.h),
                ..._schools.map((school) {
                  final isSelected = school.depmNo == _depmNo;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      school.depmNm.isNotEmpty
                          ? '${school.depmNm}（${school.depmNo}）'
                          : school.depmNo,
                      style: TextStyle(
                        fontSize: 14.sp,
                        fontWeight:
                        isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? _primaryBlue : _titleColor,
                      ),
                    ),
                    trailing: isSelected
                        ? Icon(
                      Icons.check_rounded,
                      color: _primaryBlue,
                      size: 20.sp,
                    )
                        : null,
                    onTap: () {
                      Navigator.of(dialogContext).pop();
                      _onSchoolChanged(school.depmNo);
                    },
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 掃碼打卡彈窗（維持原樣）
  void _showQrCodeDialog() {
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: '關閉掃碼打卡',
      barrierColor: const Color(0x731E293B),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 28.w),
            child: Material(
              color: Colors.transparent,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: 340.w),
                child: Container(
                  width: double.infinity,
                  padding: EdgeInsets.fromLTRB(22.w, 18.h, 22.w, 24.h),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24.r),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x330F172A),
                        blurRadius: 24,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        right: 0,
                        child: GestureDetector(
                          onTap: () => Navigator.of(dialogContext).pop(),
                          child: Container(
                            width: 30.w,
                            height: 30.w,
                            decoration: const BoxDecoration(
                              color: Color(0xFFF1F5F9),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Icon(
                              Icons.close_rounded,
                              size: 17.sp,
                              color: const Color(0xFF475569),
                            ),
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(height: 12.h),
                          Text(
                            '掃碼打卡',
                            style: TextStyle(
                              fontSize: 18.sp,
                              fontWeight: FontWeight.w800,
                              color: _titleColor,
                            ),
                          ),
                          SizedBox(height: 6.h),
                          Text(
                            '$_displayName，請於時效內完成打卡',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5.sp,
                              color: const Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          SizedBox(height: 20.h),
                          Container(
                            width: 210.w,
                            height: 210.w,
                            padding: EdgeInsets.all(14.w),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18.r),
                              border: Border.all(
                                color: const Color(0xFFE8EDF5),
                                width: 1.2,
                              ),
                            ),
                            child: const CustomPaint(
                              painter: _MockQrCodePainter(),
                              size: Size.infinite,
                            ),
                          ),
                          SizedBox(height: 16.h),
                          Text(
                            '請使用打卡機或櫃台掃描此 QR Code 完成上／下班打卡。',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5.sp,
                              color: _subTextColor,
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: 5.5 * curved.value,
            sigmaY: 5.5 * curved.value,
          ),
          child: FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.94, end: 1.0).animate(curved),
              child: child,
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // 日期與格式工具函式
  // ==========================================

  String _formatDateParam(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatMonthParam(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    return '$y-$m';
  }

  String _formatMonthDay(String yyyyMmDd) {
    final parts = yyyyMmDd.split('-');
    if (parts.length == 3) {
      return '${parts[1].padLeft(2, '0')}-${parts[2].padLeft(2, '0')}';
    }
    return yyyyMmDd;
  }

  String _weekdayLabel(String yyyyMmDd) {
    final parsed = DateTime.tryParse(yyyyMmDd);
    if (parsed == null) return '';
    const labels = ['週一', '週二', '週三', '週四', '週五', '週六', '週日'];
    return labels[parsed.weekday - 1];
  }

  String? _formatShortTime(String? hhMmSs) {
    if (hhMmSs == null || hhMmSs.trim().isEmpty) return null;
    final parts = hhMmSs.trim().split(':');
    if (parts.length >= 2) {
      return '${parts[0].padLeft(2, '0')}:${parts[1].padLeft(2, '0')}';
    }
    return hhMmSs.trim();
  }

  String _formatMeters(num meters) {
    final intVal = meters.round();
    final digits = intVal.abs().toString();
    final formatted = digits.replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]},',
    );
    final sign = intVal < 0 ? '-' : '';
    return '$sign$formatted 公尺';
  }

  String _punchTypeToLabel(String type) {
    switch (type.toUpperCase()) {
      case 'I':
        return '上班打卡';
      case 'O':
        return '下班打卡';
      case 'W':
        return '外出打卡';
      case 'B':
        return '返回打卡';
      default:
        return '打卡';
    }
  }

  String _roleCodeToLabel(String code) {
    switch (code.toUpperCase()) {
      case 'A':
        return '管理者';
      case 'M':
        return '主管';
      case 'S':
        return '行政';
      case 'T':
      default:
        return '老師';
    }
  }
}

/// 內建純向量模擬 QR Code（不需額外安裝套件即可呈現清晰畫面）
class _MockQrCodePainter extends CustomPainter {
  const _MockQrCodePainter();

  static const int _gridSize = 25;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF1A2233)
      ..style = PaintingStyle.fill;

    final cellSize = size.width / _gridSize;

    _drawFinderPattern(canvas, paint, 0, 0, cellSize);
    _drawFinderPattern(canvas, paint, _gridSize - 7, 0, cellSize);
    _drawFinderPattern(canvas, paint, 0, _gridSize - 7, cellSize);
    _drawAlignmentPattern(canvas, paint, 16, 16, cellSize);

    for (int row = 0; row < _gridSize; row++) {
      for (int col = 0; col < _gridSize; col++) {
        if (_isReservedArea(row, col)) continue;

        if (row == 6 || col == 6) {
          if ((row + col) % 2 == 0) {
            _drawCell(canvas, paint, col, row, cellSize);
          }
          continue;
        }

        final hash = ((row * 37 + col * 17) ^ (row * col * 13 + 7)) % 11;
        if (hash < 6) {
          _drawCell(canvas, paint, col, row, cellSize);
        }
      }
    }
  }

  void _drawFinderPattern(
      Canvas canvas,
      Paint paint,
      int startCol,
      int startRow,
      double cellSize,
      ) {
    for (int r = 0; r < 7; r++) {
      for (int c = 0; c < 7; c++) {
        final isOuterBorder = r == 0 || r == 6 || c == 0 || c == 6;
        final isInnerSquare = r >= 2 && r <= 4 && c >= 2 && c <= 4;
        if (isOuterBorder || isInnerSquare) {
          _drawCell(canvas, paint, startCol + c, startRow + r, cellSize);
        }
      }
    }
  }

  void _drawAlignmentPattern(
      Canvas canvas,
      Paint paint,
      int startCol,
      int startRow,
      double cellSize,
      ) {
    for (int r = 0; r < 5; r++) {
      for (int c = 0; c < 5; c++) {
        final isOuter = r == 0 || r == 4 || c == 0 || c == 4;
        final isCenter = r == 2 && c == 2;
        if (isOuter || isCenter) {
          _drawCell(canvas, paint, startCol + c, startRow + r, cellSize);
        }
      }
    }
  }

  bool _isReservedArea(int row, int col) {
    if (row <= 7 && col <= 7) return true;
    if (row <= 7 && col >= _gridSize - 8) return true;
    if (row >= _gridSize - 8 && col <= 7) return true;
    if (row >= 16 && row <= 20 && col >= 16 && col <= 20) return true;
    return false;
  }

  void _drawCell(
      Canvas canvas,
      Paint paint,
      int col,
      int row,
      double cellSize,
      ) {
    canvas.drawRect(
      Rect.fromLTWH(
        col * cellSize,
        row * cellSize,
        cellSize + 0.3,
        cellSize + 0.3,
      ),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
