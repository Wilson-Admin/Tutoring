import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/CourseResponse.dart';
import '../資料結構/StudentListResponse.dart';
import '../資料結構/TeacherDailyResponse.dart';
import 'teacher_phrases_page.dart';

/// 編輯中的照片項目（支援既有 photoSr 與本次新增 localPath）
class _EditablePhoto {
  final int? photoSr;
  String photoNm;
  final String? photoLink;
  final String? localPath;

  _EditablePhoto({
    this.photoSr,
    required this.photoNm,
    this.photoLink,
    this.localPath,
  });
}

/// 編輯中的連結項目（支援既有 urlSr 與本次新增）
class _EditableUrl {
  final int? urlSr;
  String urlNm;
  String urlLink;

  _EditableUrl({
    this.urlSr,
    required this.urlNm,
    required this.urlLink,
  });
}

/// 項目卡片配色對照（對應 TeacherView 設計圖）
class _DailyCardTheme {
  final String emoji;
  final String subtitleEn;
  final Color headerColor;
  final Color borderColor;
  final Color fillColor;

  const _DailyCardTheme({
    required this.emoji,
    required this.subtitleEn,
    required this.headerColor,
    required this.borderColor,
    required this.fillColor,
  });
}

_DailyCardTheme _resolveTeacherCardTheme(String itemNo, String itemNm) {
  if (itemNm.contains('課堂表現') || itemNo == '0201') {
    return const _DailyCardTheme(
      emoji: '🌟',
      subtitleEn: 'Classroom performance',
      headerColor: Color(0xFFD6EAFF),
      borderColor: Color(0xFFBBD9FA),
      fillColor: Color(0xFFF6FAFF),
    );
  }
  if (itemNm.contains('平時成績') || itemNo == '0202') {
    return const _DailyCardTheme(
      emoji: '📝',
      subtitleEn: 'Regular grades',
      headerColor: Color(0xFFC3F0D8),
      borderColor: Color(0xFFA7E3C4),
      fillColor: Color(0xFFF3FCF7),
    );
  }
  if (itemNm.contains('作業繳交') || itemNo == '0203') {
    return const _DailyCardTheme(
      emoji: '📥',
      subtitleEn: 'Assignment Submission',
      headerColor: Color(0xFFE6EEF9),
      borderColor: Color(0xFFD3E1F4),
      fillColor: Color(0xFFF5F9FE),
    );
  }
  if (itemNm.contains('在家複習') || itemNo == '0204') {
    return const _DailyCardTheme(
      emoji: '🏠',
      subtitleEn: 'At-Home Review Time',
      headerColor: Color(0xFFD9F5C7),
      borderColor: Color(0xFFC4EAA9),
      fillColor: Color(0xFFF6FDF1),
    );
  }
  if (itemNm.contains('家庭作業') || itemNo == '0301') {
    return const _DailyCardTheme(
      emoji: '🏠',
      subtitleEn: 'Homework',
      headerColor: Color(0xFFE5E6FF),
      borderColor: Color(0xFFD3D5FA),
      fillColor: Color(0xFFF6F6FF),
    );
  }
  if (itemNm.contains('回家功課') || itemNo == '0302') {
    return const _DailyCardTheme(
      emoji: '🏠',
      subtitleEn: 'Homework Completion Status',
      headerColor: Color(0xFFC8F3EF),
      borderColor: Color(0xFFAEE6E0),
      fillColor: Color(0xFFF2FCFB),
    );
  }
  if (itemNm.contains('學校表現') ||
      itemNm.contains('在校表現') ||
      itemNo == '0401') {
    return const _DailyCardTheme(
      emoji: '😊',
      subtitleEn: "Today's School Behavior",
      headerColor: Color(0xFFFAC97E),
      borderColor: Color(0xFFF3B75E),
      fillColor: Color(0xFFFFF8ED),
    );
  }
  if (itemNm.contains('今日發回')) {
    return const _DailyCardTheme(
      emoji: '💌',
      subtitleEn: 'Sent Home Today',
      headerColor: Color(0xFFFCE2E0),
      borderColor: Color(0xFFF5CBC8),
      fillColor: Color(0xFFFFF7F6),
    );
  }
  if (itemNm.contains('國語進度') || itemNo == '0501') {
    return const _DailyCardTheme(
      emoji: '📖',
      subtitleEn: 'Mandarin progress',
      headerColor: Color(0xFFE3F0A8),
      borderColor: Color(0xFFD2E289),
      fillColor: Color(0xFFFAFDF0),
    );
  }
  if (itemNm.contains('數學進度') || itemNo == '0502') {
    return const _DailyCardTheme(
      emoji: '📐',
      subtitleEn: 'Math progress',
      headerColor: Color(0xFFE3F0A8),
      borderColor: Color(0xFFD2E289),
      fillColor: Color(0xFFFAFDF0),
    );
  }
  if (itemNm.contains('自然進度') || itemNo == '0503') {
    return const _DailyCardTheme(
      emoji: '🌿',
      subtitleEn: 'Natural progress',
      headerColor: Color(0xFFE3F0A8),
      borderColor: Color(0xFFD2E289),
      fillColor: Color(0xFFFAFDF0),
    );
  }
  if (itemNm.contains('社會進度') || itemNo == '0504') {
    return const _DailyCardTheme(
      emoji: '🌍',
      subtitleEn: 'Social progress',
      headerColor: Color(0xFFE3F0A8),
      borderColor: Color(0xFFD2E289),
      fillColor: Color(0xFFFAFDF0),
    );
  }
  if (itemNm.contains('其他科目') || itemNo == '0505') {
    return const _DailyCardTheme(
      emoji: '📚',
      subtitleEn: 'Progress in other subjects',
      headerColor: Color(0xFFE3F0A8),
      borderColor: Color(0xFFD2E289),
      fillColor: Color(0xFFFAFDF0),
    );
  }
  if (itemNm.contains('聯絡事項') || itemNo == '0601') {
    return const _DailyCardTheme(
      emoji: '💬',
      subtitleEn: 'Teacher Note',
      headerColor: Color(0xFFDFCBF3),
      borderColor: Color(0xFFCBB1E8),
      fillColor: Color(0xFFFAF5FF),
    );
  }

  return const _DailyCardTheme(
    emoji: '📖',
    subtitleEn: 'Schedule',
    headerColor: Color(0xFFC7E1FF),
    borderColor: Color(0xFFB3D4FA),
    fillColor: Color(0xFFF5FAFF),
  );
}

String _resolveFullImageUrl(String rawLink) {
  var normalized = rawLink.trim().replaceAll('\\', '/');
  if (normalized.isEmpty) return '';
  if (normalized.startsWith('http://') || normalized.startsWith('https://')) {
    return normalized;
  }

  // 將 ASP.NET 虛擬根路徑 '~/' 或 '~' 轉成以 '/' 開頭的路徑
  if (normalized.startsWith('~/')) {
    normalized = normalized.substring(1);
  } else if (normalized.startsWith('~')) {
    normalized = '/${normalized.substring(1)}';
  } else if (!normalized.startsWith('/')) {
    normalized = '/$normalized';
  }

  final base = AuthService.baseUrl.endsWith('/')
      ? AuthService.baseUrl.substring(0, AuthService.baseUrl.length - 1)
      : AuthService.baseUrl;

  return '$base$normalized';
}


// =========================================================================
// 主頁：老師／管理端聯絡簿（嵌入 TeacherHomePage index = 2）
// =========================================================================

class TeacherDailyPage extends StatefulWidget {
  final bool isActive;

  const TeacherDailyPage({
    super.key,
    this.isActive = false,
  });

  @override
  State<TeacherDailyPage> createState() => _TeacherDailyPageState();
}

class _TeacherDailyPageState extends State<TeacherDailyPage> {
  static const String _allCoursesKey = '__ALL__';

  DateTime _selectedDate = DateTime.now();

  bool _isLoading = true;
  bool _isLoadingStatuses = false;
  String? _errorMsg;

  List<StudentItem> _students = [];
  List<CourseDetailItem> _courses = [];
  List<DailyConfigItem> _configItems = [];

  /// key: csNo -> 當日聯絡簿狀態快取
  final Map<String, TeacherDailyStudentResponse> _studentDailyMap = {};

  /// 已勾選（批次填寫用）的學生 csNo 集合
  final Set<String> _selectedCsNos = <String>{};

  String _selectedCourseNo = _allCoursesKey;
  int _statusFilter = 0; // 0: 全部, 1: 今日未填寫, 2: 今日已完成
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  bool _isGridMenuOpen = false;
  bool _isCourseDropdownOpen = false;

  final List _avatarThemes = const [
  {'bg': Color(0xFFDBEAFE), 'text': Color(0xFF3B82F6)},
  {'bg': Color(0xFFF3E8FF), 'text': Color(0xFF9333EA)},
  {'bg': Color(0xFFDCFCE7), 'text': Color(0xFF16A34A)},
  {'bg': Color(0xFFFEF3C7), 'text': Color(0xFFD97706)},
  {'bg': Color(0xFFFFE4E6), 'text': Color(0xFFE11D48)},
  ];

  @override
  void initState() {
  super.initState();
  _fetchAllInitialData();
  }

  @override
  void didUpdateWidget(covariant TeacherDailyPage oldWidget) {
  super.didUpdateWidget(oldWidget);
  if (widget.isActive && !oldWidget.isActive) {
  _fetchAllInitialData(silent: _students.isNotEmpty);
  }
  }

  @override
  void dispose() {
  _searchController.dispose();
  super.dispose();
  }

  String _formatApiDate(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
  }

  String _formatHeaderDate(DateTime dt) {
  const weekdays = ['一', '二', '三', '四', '五', '六', '日'];
  final w = weekdays[(dt.weekday - 1).clamp(0, 6)];
  final dd = dt.day.toString().padLeft(2, '0');
  return '${dt.month}月${dd}日 ( 週$w )';
  }

  Future _loadAuthHeaders() async {
  final prefs = await SharedPreferences.getInstance();
  return {
  'userNo': prefs.getString('user_no') ?? '',
  'xApiKey':
  prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '',
  'roleCode': prefs.getString('role_code') ?? 'T',
  };
  }

  /// 並行取得學生清單、可操作課程清單與九宮格設定，再批次載入當日填寫狀態
  Future<void> _fetchAllInitialData({bool silent = false}) async {
  if (!silent) {
  setState(() {
  _isLoading = true;
  _errorMsg = null;
  });
  }

  final auth = await _loadAuthHeaders();
  final dateStr = _formatApiDate(_selectedDate);

  final results = await Future.wait<Object>([
  AuthService.getStudents(
  userNo: auth['userNo']!,
  xApiKey: auth['xApiKey']!,
  roleCode: auth['roleCode']!,
  ),
  AuthService.getCourses(
  startDate: dateStr,
  endDate: dateStr,
  asOfDate: dateStr,
  userNo: auth['userNo']!,
  xApiKey: auth['xApiKey']!,
  roleCode: auth['roleCode']!,
  ),
  AuthService.getDailyConfig(
  userNo: auth['userNo']!,
  xApiKey: auth['xApiKey']!,
  roleCode: auth['roleCode']!,
  ),
  ]);

  if (!mounted) return;

  final studentRes = results[0] as StudentListResponse;
  final courseRes = results[1] as CourseListResponse;
  final configRes = results[2] as DailyConfigResponse;

  if (!studentRes.success) {
  setState(() {
  _isLoading = false;
  _errorMsg =
  studentRes.msg.isNotEmpty ? studentRes.msg : '無法取得學生清單，請稍後再試';
  });
  return;
  }

  final students = studentRes.data?.items ?? <StudentItem>[];
  final courses = courseRes.success && courseRes.data != null
  ? courseRes.data!.courses
      : <CourseDetailItem>[];
  final configItems = configRes.success
  ? configRes.allItems
      : _buildFallbackConfigItems();

  setState(() {
  _isLoading = false;
  _errorMsg = null;
  _students = students;
  _courses = courses;
  _configItems = configItems;

  if (_courses.length == 1) {
  _selectedCourseNo = _courses.first.courseNo;
  } else if (_selectedCourseNo != _allCoursesKey &&
  !_courses.any((c) => c.courseNo == _selectedCourseNo)) {
  _selectedCourseNo = _allCoursesKey;
  }

  _selectedCsNos
      .removeWhere((csNo) => !_students.any((s) => s.csNo == csNo));
  });

  await _refreshAllStudentsDailyStatus();
  }

  /// 依學生清單分批拉取當日聯絡簿填寫狀態
  Future<void> _refreshAllStudentsDailyStatus() async {
  if (_students.isEmpty) {
  setState(() => _studentDailyMap.clear());
  return;
  }

  setState(() => _isLoadingStatuses = true);

  final auth = await _loadAuthHeaders();
  final dateStr = _formatApiDate(_selectedDate);
  final Map<String, TeacherDailyStudentResponse> nextMap = {};

  const int chunkSize = 6;
  for (int i = 0; i < _students.length; i += chunkSize) {
  final chunk = _students.sublist(
  i,
  (i + chunkSize < _students.length) ? i + chunkSize : _students.length,
  );
  final chunkResults = await Future.wait(
  chunk.map(
  (s) => AuthService.getTeacherStudentDaily(
  csNo: s.csNo,
  date: dateStr,
  userNo: auth['userNo']!,
  xApiKey: auth['xApiKey']!,
  roleCode: auth['roleCode']!,
  ),
  ),
  );
  for (int j = 0; j < chunk.length; j++) {
  if (chunkResults[j].success) {
  nextMap[chunk[j].csNo] = chunkResults[j];
  }
  }
  }

  if (!mounted) return;
  setState(() {
  _studentDailyMap
  ..clear()
  ..addAll(nextMap);
  _isLoadingStatuses = false;
  });
  }

  /// 單筆更新某位學生的當日聯絡簿快取
  Future<void> _refreshSingleStudentDaily(String csNo) async {
  final auth = await _loadAuthHeaders();
  final res = await AuthService.getTeacherStudentDaily(
  csNo: csNo,
  date: _formatApiDate(_selectedDate),
  userNo: auth['userNo']!,
  xApiKey: auth['xApiKey']!,
  roleCode: auth['roleCode']!,
  );
  if (!mounted) return;
  if (res.success) {
  setState(() {
  _studentDailyMap[csNo] = res;
  });
  }
  }

  List<DailyConfigItem> _buildFallbackConfigItems() {
  return const [
  DailyConfigItem(
  itemNo: '0101',
  itemNm: '課程進度',
  style: 'T',
  showNote: true,
  showPhoto: true,
  showUrl: true,
  ),
  DailyConfigItem(
  itemNo: '0201',
  itemNm: '課堂表現',
  style: 'R',
  showNote: true,
  options: [
  DailyConfigOption(listSr: 1, listNm: '傑出'),
  DailyConfigOption(listSr: 2, listNm: '佳'),
  DailyConfigOption(listSr: 3, listNm: '待加強'),
  ],
  ),
  DailyConfigItem(
  itemNo: '0202',
  itemNm: '平時成績',
  style: 'R',
  showNote: true,
  options: [
  DailyConfigOption(listSr: 1, listNm: '優等'),
  DailyConfigOption(listSr: 2, listNm: '佳'),
  DailyConfigOption(listSr: 3, listNm: '需加強'),
  ],
  ),
  DailyConfigItem(
  itemNo: '0203',
  itemNm: '作業繳交',
  style: 'R',
  showNote: true,
  options: [
  DailyConfigOption(listSr: 1, listNm: '是'),
  DailyConfigOption(listSr: 2, listNm: '否'),
  ],
  ),
  DailyConfigItem(
  itemNo: '0204',
  itemNm: '在家複習時間',
  style: 'N',
  unit: '分鐘',
  showNote: true,
  ),
  DailyConfigItem(
  itemNo: '0301',
  itemNm: '家庭作業',
  style: 'T',
  showNote: true,
  showPhoto: true,
  showUrl: true,
  ),
  DailyConfigItem(
  itemNo: '0302',
  itemNm: '回家功課完成狀況',
  style: 'R',
  showNote: true,
  options: [
  DailyConfigOption(listSr: 1, listNm: '已完成'),
  DailyConfigOption(listSr: 2, listNm: '未完成'),
  DailyConfigOption(listSr: 3, listNm: '其他'),
  ],
  ),
  DailyConfigItem(
  itemNo: '0601',
  itemNm: '老師聯絡事項',
  style: 'T',
  showNote: true,
  showPhoto: true,
  showUrl: true,
  ),
  ];
  }

  List<StudentItem> get _baseFilteredStudents {
  final query = _searchQuery.trim().toLowerCase();
  return _students.where((s) {
  if (_selectedCourseNo != _allCoursesKey) {
  if (!s.courseNos.contains(_selectedCourseNo)) return false;
  }
  if (query.isNotEmpty) {
  if (!s.csNm.toLowerCase().contains(query) &&
  !s.csNo.toLowerCase().contains(query)) {
  return false;
  }
  }
  return true;
  }).toList();
  }

  bool _isStudentDone(StudentItem s) {
  final daily = _studentDailyMap[s.csNo];
  if (daily == null) return false;
  if (_selectedCourseNo != _allCoursesKey) {
  return daily.items.any((it) => it.courseNo == _selectedCourseNo);
  }
  return daily.exists && daily.items.isNotEmpty;
  }

  List<StudentItem> get _visibleStudents {
  final base = _baseFilteredStudents;
  if (_statusFilter == 1) {
  return base.where((s) => !_isStudentDone(s)).toList();
  }
  if (_statusFilter == 2) {
  return base.where(_isStudentDone).toList();
  }
  return base;
  }

  String _studentCourseSummary(StudentItem s) {
  if (s.courseNos.isEmpty) return s.csNo;
  final names = s.courseNos.map((no) {
  for (final c in _courses) {
  if (c.courseNo == no) return c.courseNm;
  }
  return no;
  }).toList();
  return names.join(' · ');
  }

  String get _selectedCourseLabel {
  if (_selectedCourseNo == _allCoursesKey) return '全部班級';
  for (final c in _courses) {
  if (c.courseNo == _selectedCourseNo) return c.courseNm;
  }
  return '全部班級';
  }

  Future<void> _pickDate() async {
  FocusScope.of(context).unfocus();
  setState(() {
  _isGridMenuOpen = false;
  _isCourseDropdownOpen = false;
  });

  final picked = await showDatePicker(
  context: context,
  initialDate: _selectedDate,
  firstDate: DateTime(2024, 1, 1),
  lastDate: DateTime(2030, 12, 31),
  builder: (context, child) {
  return Theme(
  data: Theme.of(context).copyWith(
  colorScheme: const ColorScheme.light(
  primary: Color(0xFF1B2B48),
  onPrimary: Colors.white,
  surface: Colors.white,
  onSurface: Color(0xFF1B2B48),
  ),
  ),
  child: child!,
  );
  },
  );

  if (picked != null && mounted) {
  setState(() => _selectedDate = picked);
  await _fetchAllInitialData();
  }
  }

  void _toggleSelectAll() {
  final visible = _visibleStudents;
  if (visible.isEmpty) return;
  final allSelected =
  visible.every((s) => _selectedCsNos.contains(s.csNo));
  setState(() {
  if (allSelected) {
  for (final s in visible) {
  _selectedCsNos.remove(s.csNo);
  }
  } else {
  for (final s in visible) {
  _selectedCsNos.add(s.csNo);
  }
  }
  });
  }

  /// 點擊九宮格某項目 → 開啟新增聯絡簿頁（Frame 58）
  Future<void> _onSelectGridItem(DailyConfigItem configItem) async {
  setState(() => _isGridMenuOpen = false);

  final selectedStudents =
  _students.where((s) => _selectedCsNos.contains(s.csNo)).toList();

  if (selectedStudents.isEmpty) {
  _showTipDialog('請先勾選至少一位要填寫聯絡簿的學生。');
  return;
  }

  String? initialCourseNo =
  _selectedCourseNo != _allCoursesKey ? _selectedCourseNo : null;
  if (initialCourseNo == null && _courses.length == 1) {
  initialCourseNo = _courses.first.courseNo;
  }

  final saved = await Navigator.push<bool>(
  context,
  MaterialPageRoute(
  builder: (context) => _TeacherDailyEditorPage(
  date: _selectedDate,
  configItem: configItem,
  targetStudents: selectedStudents,
  availableCourses: _courses,
  initialCourseNo: initialCourseNo,
  ),
  ),
  );

  if (saved == true && mounted) {
  await _refreshAllStudentsDailyStatus();
  }
  }

  /// 點擊學生檢視／管理其當日聯絡簿（Frame 59）
  Future<void> _openStudentDetail(StudentItem student) async {
  setState(() {
  _isGridMenuOpen = false;
  _isCourseDropdownOpen = false;
  });

  final changed = await Navigator.push<bool>(
  context,
  MaterialPageRoute(
  builder: (context) => _TeacherStudentDailyDetailPage(
  student: student,
  date: _selectedDate,
  initialDetail: _studentDailyMap[student.csNo],
  availableCourses: _courses,
  configItems: _configItems,
  initialCourseNo:
  _selectedCourseNo != _allCoursesKey ? _selectedCourseNo : null,
  ),
  ),
  );

  if (changed == true && mounted) {
  await _refreshSingleStudentDaily(student.csNo);
  }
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
  final baseList = _baseFilteredStudents;
  final doneCount = baseList.where(_isStudentDone).length;
  final undoneCount = baseList.length - doneCount;
  final visibleList = _visibleStudents;
  final bool isAllVisibleSelected = visibleList.isNotEmpty &&
  visibleList.every((s) => _selectedCsNos.contains(s.csNo));

  return GestureDetector(
  behavior: HitTestBehavior.translucent,
  onTap: () {
  FocusScope.of(context).unfocus();
  if (_isGridMenuOpen || _isCourseDropdownOpen) {
  setState(() {
  _isGridMenuOpen = false;
  _isCourseDropdownOpen = false;
  });
  }
  },
  child: Container(
  color: const Color(0xFFF9FAFC),
  child: Stack(
  children: [
  Column(
  children: [
  _buildTopBar(isAllVisibleSelected: isAllVisibleSelected),
  Padding(
  padding: EdgeInsets.symmetric(horizontal: 16.w),
  child: Column(
  children: [
  if (_courses.isNotEmpty) ...[
  _buildCourseDropdownTrigger(),
  SizedBox(height: 10.h),
  ],
  _buildSearchBox(),
  SizedBox(height: 12.h),
  _buildStatusTabs(
  allCount: baseList.length,
  undoneCount: undoneCount,
  doneCount: doneCount,
  ),
  SizedBox(height: 10.h),
  ],
  ),
  ),
  Expanded(
  child: _isLoading
  ? const Center(child: CircularProgressIndicator())
      : _errorMsg != null
  ? _buildErrorView()
      : RefreshIndicator(
  onRefresh: () => _fetchAllInitialData(),
  child: visibleList.isEmpty
  ? SingleChildScrollView(
  physics:
  const AlwaysScrollableScrollPhysics(),
  child: Padding(
  padding: EdgeInsets.only(top: 60.h),
  child: Center(
  child: Text(
  '目前無符合條件的學生',
  style: TextStyle(
  fontSize: 14.sp,
  color: const Color(0xFF94A3B8),
  ),
  ),
  ),
  ),
  )
      : ListView.separated(
  physics:
  const AlwaysScrollableScrollPhysics(),
  padding: EdgeInsets.fromLTRB(
  16.w,
  4.h,
  16.w,
  96.h,
  ),
  itemCount: visibleList.length,
  separatorBuilder: (_, __) =>
  SizedBox(height: 10.h),
  itemBuilder: (context, index) {
  return _buildStudentCard(
  visibleList[index],
  index,
  );
  },
  ),
  ),
  ),
  ],
  ),
  if (_isCourseDropdownOpen && _courses.isNotEmpty)
  Positioned(
  top: 108.h,
  left: 16.w,
  right: 16.w,
  child: _buildCourseDropdownPanel(),
  ),
  if (_isGridMenuOpen)
  Positioned(
  right: 16.w,
  bottom: 84.h,
  child: _buildNineGridPopup(),
  ),
  Positioned(
  right: 18.w,
  bottom: 20.h,
  child: GestureDetector(
  onTap: () {
  FocusScope.of(context).unfocus();
  if (!_isGridMenuOpen && _selectedCsNos.isEmpty) {
  _showTipDialog('請先點選要填寫聯絡簿的學生（或按右上角「全選」）。');
  return;
  }
  setState(() {
  _isCourseDropdownOpen = false;
  _isGridMenuOpen = !_isGridMenuOpen;
  });
  },
  child: Container(
  width: 48.w,
  height: 48.w,
  decoration: BoxDecoration(
  color: const Color(0xFF1B2B48),
  borderRadius: BorderRadius.circular(14.r),
  boxShadow: [
  BoxShadow(
  color: const Color(0xFF1B2B48).withOpacity(0.32),
  blurRadius: 12,
  offset: const Offset(0, 4),
  ),
  ],
  ),
  child: Icon(
  _isGridMenuOpen ? Icons.close_rounded : Icons.add_rounded,
  color: Colors.white,
  size: 26.sp,
  ),
  ),
  ),
  ),
  ],
  ),
  ),
  );
  }

  Widget _buildTopBar({required bool isAllVisibleSelected}) {
  return Padding(
  padding: EdgeInsets.fromLTRB(16.w, 12.h, 16.w, 10.h),
  child: Row(
  children: [
  Text(
  '選擇學生',
  style: TextStyle(
  fontSize: 17.sp,
  fontWeight: FontWeight.w900,
  color: const Color(0xFF1B2B48),
  ),
  ),
  SizedBox(width: 10.w),
  GestureDetector(
  onTap: _pickDate,
  behavior: HitTestBehavior.opaque,
  child: Container(
  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 5.h),
  decoration: BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(10.r),
  border: Border.all(color: const Color(0xFFE5EAF2)),
  ),
  child: Row(
  mainAxisSize: MainAxisSize.min,
  children: [
  Text(
  _formatHeaderDate(_selectedDate),
  style: TextStyle(
  fontSize: 12.sp,
  fontWeight: FontWeight.w700,
  color: const Color(0xFF334155),
  ),
  ),
  SizedBox(width: 4.w),
  Icon(
  Icons.calendar_today_outlined,
  size: 13.sp,
  color: const Color(0xFF64748B),
  ),
  ],
  ),
  ),
  ),
  const Spacer(),
  GestureDetector(
  onTap: _toggleSelectAll,
  child: Container(
  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 6.h),
  decoration: BoxDecoration(
  gradient: LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: isAllVisibleSelected
  ? const [Color(0xFF1B2B48), Color(0xFF101D33)]
      : const [Color(0xFF7EB0E8), Color(0xFF2855A8)],
  ),
  borderRadius: BorderRadius.circular(16.r),
  ),
  child: Text(
  isAllVisibleSelected ? '取消全選' : '全選',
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

  Widget _buildCourseDropdownTrigger() {
  return GestureDetector(
  onTap: () {
  setState(() {
  _isGridMenuOpen = false;
  _isCourseDropdownOpen = !_isCourseDropdownOpen;
  });
  },
  child: Container(
  width: double.infinity,
  height: 40.h,
  padding: EdgeInsets.symmetric(horizontal: 14.w),
  decoration: BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(12.r),
  border: Border.all(color: const Color(0xFFE2E8F0)),
  ),
  child: Row(
  children: [
  Expanded(
  child: Text(
  _selectedCourseLabel,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
  fontSize: 13.sp,
  fontWeight: FontWeight.w600,
  color: const Color(0xFF1B2B48),
  ),
  ),
  ),
  Icon(
  _isCourseDropdownOpen
  ? Icons.keyboard_arrow_up_rounded
      : Icons.keyboard_arrow_down_rounded,
  size: 20.sp,
  color: const Color(0xFF64748B),
  ),
  ],
  ),
  ),
  );
  }

  Widget _buildCourseDropdownPanel() {
  final List options = [
  {'id': _allCoursesKey, 'label': '全部班級'},
  ..._courses.map((c) => {'id': c.courseNo, 'label': c.courseNm}),
  ];

  return Material(
  elevation: 8,
  borderRadius: BorderRadius.circular(12.r),
  color: Colors.white,
  child: ClipRRect(
  borderRadius: BorderRadius.circular(12.r),
  child: ConstrainedBox(
  constraints: BoxConstraints(maxHeight: 240.h),
  child: ListView.builder(
  shrinkWrap: true,
  padding: EdgeInsets.zero,
  itemCount: options.length,
  itemBuilder: (context, index) {
  final opt = options[index];
  final isSelected = _selectedCourseNo == opt['id'];
  return InkWell(
  onTap: () {
  setState(() {
  _selectedCourseNo = opt['id']!;
  _isCourseDropdownOpen = false;
  });
  },
  child: Container(
  width: double.infinity,
  padding:
  EdgeInsets.symmetric(horizontal: 14.w, vertical: 11.h),
  color: isSelected ? const Color(0xFF1B2B48) : Colors.white,
  child: Text(
  opt['label']!,
  style: TextStyle(
  fontSize: 13.sp,
  fontWeight:
  isSelected ? FontWeight.w700 : FontWeight.w500,
  color:
  isSelected ? Colors.white : const Color(0xFF1B2B48),
  ),
  ),
  ),
  );
  },
  ),
  ),
  ),
  );
  }

  Widget _buildSearchBox() {
    return Container(
      height: 40.h,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12.r),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (val) => setState(() => _searchQuery = val),
        textAlignVertical: TextAlignVertical.center,
        maxLines: 1,
        style: TextStyle(fontSize: 13.sp, color: const Color(0xFF1E1E1E)),
        decoration: InputDecoration(
          hintText: '搜尋學生姓名',
          hintStyle: TextStyle(fontSize: 13.sp, color: const Color(0xFF94A3B8)),
          isDense: true,
          contentPadding: EdgeInsets.zero,
          prefixIcon: Icon(
            Icons.search_rounded,
            size: 18.sp,
            color: const Color(0xFF94A3B8),
          ),
          prefixIconConstraints: BoxConstraints(
            minWidth: 38.w,
            minHeight: 40.h,
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              _searchController.clear();
              setState(() => _searchQuery = '');
            },
            child: Icon(
              Icons.close,
              size: 16.sp,
              color: const Color(0xFF94A3B8),
            ),
          )
              : null,
          suffixIconConstraints: BoxConstraints(
            minWidth: 36.w,
            minHeight: 40.h,
          ),
          border: InputBorder.none,
        ),
      ),
    );
  }


  Widget _buildStatusTabs({
  required int allCount,
  required int undoneCount,
  required int doneCount,
  }) {
  Widget buildTab(int idx, String label, int count) {
  final isSelected = _statusFilter == idx;
  return Expanded(
  child: GestureDetector(
  onTap: () => setState(() => _statusFilter = idx),
  child: Container(
  padding: EdgeInsets.symmetric(vertical: 7.h),
  decoration: BoxDecoration(
  color: isSelected ? const Color(0xFF1B2B48) : Colors.white,
  borderRadius: BorderRadius.circular(18.r),
  border: Border.all(
  color: isSelected
  ? const Color(0xFF1B2B48)
      : const Color(0xFFE2E8F0),
  ),
  ),
  child: Row(
  mainAxisAlignment: MainAxisAlignment.center,
  children: [
  Text(
  label,
  style: TextStyle(
  fontSize: 11.sp,
  fontWeight: FontWeight.w700,
  color: isSelected ? Colors.white : const Color(0xFF64748B),
  ),
  ),
  SizedBox(width: 4.w),
  Container(
  padding:
  EdgeInsets.symmetric(horizontal: 6.w, vertical: 1.h),
  decoration: BoxDecoration(
  color: isSelected
  ? Colors.white.withOpacity(0.2)
      : const Color(0xFFF1F5F9),
  borderRadius: BorderRadius.circular(10.r),
  ),
  child: Text(
  '$count',
  style: TextStyle(
  fontSize: 10.sp,
  fontWeight: FontWeight.w800,
  color:
  isSelected ? Colors.white : const Color(0xFF475569),
  ),
  ),
  ),
  ],
  ),
  ),
  ),
  );
  }

  return Row(
  children: [
  buildTab(0, '全部', allCount),
  SizedBox(width: 8.w),
  buildTab(1, '今日未填寫', undoneCount),
  SizedBox(width: 8.w),
  buildTab(2, '今日已完成', doneCount),
  ],
  );
  }

  Widget _buildStudentCard(StudentItem student, int index) {
  final isSelected = _selectedCsNos.contains(student.csNo);
  final isDone = _isStudentDone(student);
  final avatarTheme = _avatarThemes[index % _avatarThemes.length];
  final firstChar =
  student.csNm.isNotEmpty ? student.csNm.substring(0, 1) : '生';
  final daily = _studentDailyMap[student.csNo];
  final bool parentSigned = daily?.parentSigned == true;

  return GestureDetector(
  onTap: () {
  setState(() {
  if (isSelected) {
  _selectedCsNos.remove(student.csNo);
  } else {
  _selectedCsNos.add(student.csNo);
  }
  });
  },
  child: AnimatedContainer(
  duration: const Duration(milliseconds: 160),
  padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 12.h),
  decoration: BoxDecoration(
  color: isSelected ? const Color(0xFFE7F2FF) : Colors.white,
  borderRadius: BorderRadius.circular(16.r),
  border: Border.all(
  color: isSelected
  ? const Color(0xFF6BA8FA)
      : const Color(0xFFEDF1F7),
  width: isSelected ? 1.5 : 1,
  ),
  boxShadow: [
  BoxShadow(
  color: Colors.black.withOpacity(0.025),
  blurRadius: 8,
  offset: const Offset(0, 2),
  ),
  ],
  ),
  child: Row(
  children: [
  Stack(
  clipBehavior: Clip.none,
  children: [
  Container(
  width: 40.w,
  height: 40.w,
  decoration: BoxDecoration(
  color: isSelected
  ? const Color(0xFF5C9DF8)
      : avatarTheme['bg']!,
  shape: BoxShape.circle,
  ),
  alignment: Alignment.center,
  child: Text(
  firstChar,
  style: TextStyle(
  fontSize: 15.sp,
  fontWeight: FontWeight.w800,
  color: isSelected ? Colors.white : avatarTheme['text']!,
  ),
  ),
  ),
  if (isSelected)
  Positioned(
  right: -2,
  top: -2,
  child: Container(
  width: 16.w,
  height: 16.w,
  decoration: BoxDecoration(
  color: const Color(0xFF1B2B48),
  shape: BoxShape.circle,
  border: Border.all(color: Colors.white, width: 1.5),
  ),
  child: Icon(
  Icons.check,
  size: 10.sp,
  color: Colors.white,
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
  Row(
  children: [
  Flexible(
  child: Text(
  student.csNm,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
  fontSize: 15.sp,
  fontWeight: FontWeight.w800,
  color: const Color(0xFF1B2B48),
  ),
  ),
  ),
  if (parentSigned) ...[
  SizedBox(width: 6.w),
  Container(
  padding: EdgeInsets.symmetric(
  horizontal: 6.w,
  vertical: 1.h,
  ),
  decoration: BoxDecoration(
  color: const Color(0xFFE0F2FE),
  borderRadius: BorderRadius.circular(8.r),
  ),
  child: Text(
  '家長已簽',
  style: TextStyle(
  fontSize: 9.sp,
  fontWeight: FontWeight.w700,
  color: const Color(0xFF0284C7),
  ),
  ),
  ),
  ],
  ],
  ),
  SizedBox(height: 3.h),
  Text(
  _studentCourseSummary(student),
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: TextStyle(
  fontSize: 11.sp,
  color: const Color(0xFF8C96A5),
  ),
  ),
  ],
  ),
  ),
  SizedBox(width: 8.w),
  GestureDetector(
  onTap: () => _openStudentDetail(student),
  child: Container(
  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 6.h),
  decoration: BoxDecoration(
  color: _isLoadingStatuses && daily == null
  ? const Color(0xFFF1F5F9)
      : (isDone
  ? const Color(0xFFE3F7EE)
      : const Color(0xFFFFF4DC)),
  borderRadius: BorderRadius.circular(12.r),
  ),
  child: Row(
  mainAxisSize: MainAxisSize.min,
  children: [
  Icon(
  isDone
  ? Icons.check_circle_outline_rounded
      : Icons.access_time_rounded,
  size: 13.sp,
  color: isDone
  ? const Color(0xFF00A36C)
      : const Color(0xFFD9820B),
  ),
  SizedBox(width: 4.w),
  Text(
  isDone ? '已完成' : '未填寫',
  style: TextStyle(
  fontSize: 11.sp,
  fontWeight: FontWeight.w700,
  color: isDone
  ? const Color(0xFF00A36C)
      : const Color(0xFFD9820B),
  ),
  ),
  SizedBox(width: 2.w),
  Icon(
  Icons.chevron_right_rounded,
  size: 14.sp,
  color: isDone
  ? const Color(0xFF00A36C)
      : const Color(0xFFD9820B),
  ),
  ],
  ),
  ),
  ),
  ],
  ),
  ),
  );
  }

  Widget _buildNineGridPopup() {
  final items = _configItems;
  return Material(
  elevation: 14,
  borderRadius: BorderRadius.circular(18.r),
  color: const Color(0xFFF5F3F0),
  child: Container(
  width: 272.w,
  constraints: BoxConstraints(maxHeight: 340.h),
  padding: EdgeInsets.all(12.w),
  decoration: BoxDecoration(
  color: const Color(0xFFF5F3F0),
  borderRadius: BorderRadius.circular(18.r),
  border: Border.all(color: const Color(0xFFE5E0D8)),
  ),
  child: Column(
  mainAxisSize: MainAxisSize.min,
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
  Padding(
  padding: EdgeInsets.only(left: 4.w, bottom: 8.h),
  child: Text(
  '已選 ${_selectedCsNos.length} 位學生 · 選擇填寫項目',
  style: TextStyle(
  fontSize: 11.sp,
  fontWeight: FontWeight.w700,
  color: const Color(0xFF5A6577),
  ),
  ),
  ),
  Flexible(
  child: GridView.builder(
  shrinkWrap: true,
  itemCount: items.length,
  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 3,
  mainAxisSpacing: 8.w,
  crossAxisSpacing: 8.w,
  childAspectRatio: 0.96,
  ),
  itemBuilder: (context, index) {
  final cfg = items[index];
  final theme = _resolveTeacherCardTheme(cfg.itemNo, cfg.itemNm);
  return InkWell(
  onTap: () => _onSelectGridItem(cfg),
  borderRadius: BorderRadius.circular(12.r),
  child: Container(
  padding: EdgeInsets.symmetric(
  horizontal: 4.w,
  vertical: 8.h,
  ),
  decoration: BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(12.r),
  border: Border.all(color: const Color(0xFFE8E4DE)),
  boxShadow: [
  BoxShadow(
  color: Colors.black.withOpacity(0.03),
  blurRadius: 4,
  offset: const Offset(0, 2),
  ),
  ],
  ),
  child: Column(
  mainAxisAlignment: MainAxisAlignment.center,
  children: [
  Text(theme.emoji, style: TextStyle(fontSize: 22.sp)),
  SizedBox(height: 5.h),
  Text(
  cfg.itemNm,
  maxLines: 2,
  overflow: TextOverflow.ellipsis,
  textAlign: TextAlign.center,
  style: TextStyle(
  fontSize: 10.sp,
  fontWeight: FontWeight.w700,
  color: const Color(0xFF1F4A9A),
  height: 1.2,
  ),
  ),
  ],
  ),
  ),
  );
  },
  ),
  ),
  ],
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
  _errorMsg!,
  textAlign: TextAlign.center,
  style: TextStyle(fontSize: 14.sp, color: const Color(0xFF64748B)),
  ),
  SizedBox(height: 14.h),
  ElevatedButton(
  onPressed: _fetchAllInitialData,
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
// 子頁 1：新增 / 編輯聯絡簿項目頁（Frame 58）
// =========================================================================

class _TeacherDailyEditorPage extends StatefulWidget {
  final DateTime date;
  final DailyConfigItem configItem;
  final List<StudentItem> targetStudents;
  final List<CourseDetailItem> availableCourses;
  final String? initialCourseNo;

  /// 若不為 null 則為「編輯單一學生既有項目」模式（呼叫 PUT）
  final TeacherDailyItem? editingItem;

  const _TeacherDailyEditorPage({
    required this.date,
    required this.configItem,
    required this.targetStudents,
    required this.availableCourses,
    this.initialCourseNo,
    this.editingItem,
  });

  @override
  State<_TeacherDailyEditorPage> createState() =>
      _TeacherDailyEditorPageState();
}

class _TeacherDailyEditorPageState extends State<_TeacherDailyEditorPage> {
  final TextEditingController _textController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();

  List<CourseDetailItem> _selectableCourses = [];
  String? _noCourseReason;
  bool _isAutoSelectedCourse = false;

  String? _selectedCourseNo;
  String _selectedSingleOption = '';
  final Set<String> _selectedMultiOptions = <String>{};
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;

  final List<_EditablePhoto> _photos = [];
  final List<int> _deletePhotoSr = [];
  final List<_EditableUrl> _urls = [];

  bool _isSaving = false;

  bool get _isEditMode => widget.editingItem != null;

  @override
  void initState() {
    super.initState();
    _initFormValues();
  }

  /// 依勾選學生與可操作課程計算本次可填寫的課程清單與查無原因
  void _resolveSelectableCourses() {
    final dateStr = _formatApiDate(widget.date);

    // 依 courseNo 去重，避免 DropdownButton 出現重複 value 報錯
    final Map<String, CourseDetailItem> uniqueCourseMap = {};
    for (final c in widget.availableCourses) {
      if (c.courseNo.trim().isNotEmpty) {
        uniqueCourseMap.putIfAbsent(c.courseNo.trim(), () => c);
      }
    }
    final allCourses = uniqueCourseMap.values.toList();

    if (allCourses.isEmpty) {
      _selectableCourses = const [];
      _noCourseReason = '查無可填寫課程：$dateStr 當日查無您可操作的排定課程，請確認日期或課程排程。';
      _isAutoSelectedCourse = false;
      _selectedCourseNo = null;
      return;
    }

    final studentsWithCourses =
    widget.targetStudents.where((s) => s.courseNos.isNotEmpty).toList();

    List<CourseDetailItem> matchedCourses;
    if (studentsWithCourses.isEmpty) {
      // 學生資料未帶 courseNos 時，退回顯示全部可操作課程
      matchedCourses = allCourses;
      _noCourseReason = null;
    } else {
      Set<String> commonCourseNos =
      studentsWithCourses.first.courseNos.map((e) => e.trim()).toSet();
      for (int i = 1; i < studentsWithCourses.length; i++) {
        commonCourseNos = commonCourseNos.intersection(
          studentsWithCourses[i].courseNos.map((e) => e.trim()).toSet(),
        );
      }

      matchedCourses = allCourses
          .where((c) => commonCourseNos.contains(c.courseNo.trim()))
          .toList();

      if (matchedCourses.isEmpty) {
        if (studentsWithCourses.length > 1 && commonCourseNos.isEmpty) {
          _noCourseReason =
          '查無共同課程：本次勾選的 ${widget.targetStudents.length} 位學生分屬不同班級，沒有共同對應的課程，請先依班級篩選或分批填寫。';
        } else {
          _noCourseReason =
          '查無可填寫課程：勾選的學生於 $dateStr 當日無對應的排定課程，或該課程不在您的授課權限內。';
        }
      } else {
        _noCourseReason = null;
      }
    }

    _selectableCourses = matchedCourses;

    if (_selectableCourses.length == 1) {
      _selectedCourseNo = _selectableCourses.first.courseNo;
      _isAutoSelectedCourse = true;
    } else if (_selectableCourses.length > 1) {
      _isAutoSelectedCourse = false;
      if (widget.initialCourseNo != null &&
          _selectableCourses
              .any((c) => c.courseNo == widget.initialCourseNo)) {
        _selectedCourseNo = widget.initialCourseNo;
      } else {
        _selectedCourseNo = null;
      }
    } else {
      _isAutoSelectedCourse = false;
      _selectedCourseNo = null;
    }
  }

  void _initFormValues() {
    final edit = widget.editingItem;
    if (edit != null) {
      _selectedCourseNo = edit.courseNo;
      _textController.text = edit.dataText;
      _noteController.text = edit.itemNote;
      _selectedSingleOption = edit.dataText;
      for (final token in edit.dataText.split(RegExp(r'[,、，]'))) {
        final t = token.trim();
        if (t.isNotEmpty) _selectedMultiOptions.add(t);
      }
      for (final p in edit.photos) {
        _photos.add(
          _EditablePhoto(
            photoSr: p.photoSr,
            photoNm: p.photoNm,
            photoLink: p.photoLink,
          ),
        );
      }
      for (final u in edit.urls) {
        _urls.add(
          _EditableUrl(urlSr: u.urlSr, urlNm: u.urlNm, urlLink: u.urlLink),
        );
      }
    } else {
      _resolveSelectableCourses();
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  String _formatApiDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  String _formatTimeOfDay(TimeOfDay t) {
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  String _collectDataText() {
    final style = widget.configItem.style;
    switch (style) {
      case 'R':
      case 'L':
        return _selectedSingleOption.trim();
      case 'M':
      case 'C':
        return _selectedMultiOptions.join('、');
      case 'S':
        if (_startTime != null && _endTime != null) {
          return '${_formatTimeOfDay(_startTime!)}~${_formatTimeOfDay(_endTime!)}';
        }
        return _textController.text.trim();
      case 'N':
      case 'T':
      default:
        return _textController.text.trim();
    }
  }

  /// 長按話框或點擊「常用片語」按鈕，從 TeacherPhrasesPage 資料來源挑選插入
  Future<void> _showQuickPhrasesSheet(TextEditingController targetCtrl) async {
    FocusScope.of(context).unfocus();

    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => const _QuickPhrasesPickerSheet(),
    );

    if (picked != null && picked.isNotEmpty && mounted) {
      final current = targetCtrl.text.trim();
      targetCtrl.text = current.isEmpty ? picked : '$current\n$picked';
      targetCtrl.selection = TextSelection.collapsed(
        offset: targetCtrl.text.length,
      );
    }
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    final defaultName = '照片 ${_photos.length + 1}';
    setState(() {
      _photos.add(
        _EditablePhoto(
          photoSr: null,
          photoNm: defaultName,
          localPath: picked.path,
        ),
      );
    });
  }

  Future<void> _showAddOrEditUrlDialog({_EditableUrl? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.urlNm ?? '');
    final linkCtrl = TextEditingController(text: existing?.urlLink ?? '');

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14.r),
          ),
          title: Text(
            existing == null ? '新增連結' : '編輯連結',
            style: TextStyle(
              fontSize: 16.sp,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1B2B48),
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: '連結顯示名稱',
                  hintText: '例：課程複習教材',
                ),
              ),
              SizedBox(height: 10.h),
              TextField(
                controller: linkCtrl,
                decoration: const InputDecoration(
                  labelText: '網址 (URL)',
                  hintText: 'https://...',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('確定'),
            ),
          ],
        );
      },
    );

    if (ok == true && mounted) {
      final link = linkCtrl.text.trim();
      final name = nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : link;
      if (link.isEmpty) return;
      setState(() {
        if (existing != null) {
          existing.urlNm = name;
          existing.urlLink = link;
        } else {
          _urls.add(_EditableUrl(urlSr: null, urlNm: name, urlLink: link));
        }
      });
    }
  }

  Future<void> _onSubmit() async {
    if (_isSaving) return;
    FocusScope.of(context).unfocus();

    if (!_isEditMode &&
        (_selectedCourseNo == null || _selectedCourseNo!.trim().isEmpty)) {
      _showTip(_noCourseReason ?? '請先選擇本次要填寫的課程。');
      return;
    }

    final dataText = _collectDataText();
    if (dataText.isEmpty) {
      _showTip('請填寫或選擇「${widget.configItem.itemNm}」的內容。');
      return;
    }

    setState(() => _isSaving = true);

    final prefs = await SharedPreferences.getInstance();
    final userNo = prefs.getString('user_no') ?? '';
    final xApiKey =
        prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    final roleCode = prefs.getString('role_code') ?? 'T';
    final dateStr = _formatApiDate(widget.date);

    final List<String> newPhotoPaths = _photos
        .where((p) => p.photoSr == null && (p.localPath ?? '').isNotEmpty)
        .map((p) => p.localPath!)
        .toList();

    final DailyActionResponse res;
    if (_isEditMode) {
      final edit = widget.editingItem!;
      final payload = <String, dynamic>{
        'csNo': widget.targetStudents.first.csNo,
        'date': dateStr,
        'dailySr': edit.dailySr,
        'itemNo': widget.configItem.itemNo,
        'dataText': dataText,
        if (_noteController.text.trim().isNotEmpty)
          'itemNote': _noteController.text.trim(),
        'photos': _photos
            .map((p) => {'photoSr': p.photoSr, 'photoNm': p.photoNm})
            .toList(),
        'deletePhotoSr': _deletePhotoSr,
        'urls': _urls
            .map(
              (u) => {
            'urlSr': u.urlSr,
            'urlNm': u.urlNm,
            'urlLink': u.urlLink,
          },
        )
            .toList(),
      };

      res = await AuthService.updateDailyItem(
        data: payload,
        newPhotoFilePaths: newPhotoPaths,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );
    } else {
      final payload = <String, dynamic>{
        'date': dateStr,
        'courseNo': _selectedCourseNo!,
        'itemNo': widget.configItem.itemNo,
        'dataText': dataText,
        if (_noteController.text.trim().isNotEmpty)
          'itemNote': _noteController.text.trim(),
        'students':
        widget.targetStudents.map((s) => {'csNo': s.csNo}).toList(),
        'photos': _photos
            .map((p) => {'photoSr': null, 'photoNm': p.photoNm})
            .toList(),
        'urls': _urls
            .map((u) => {'urlNm': u.urlNm, 'urlLink': u.urlLink})
            .toList(),
      };

      res = await AuthService.createDailyItems(
        data: payload,
        photoFilePaths: newPhotoPaths,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );
    }

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.message.isNotEmpty
                ? res.message
                : (_isEditMode ? '聯絡簿更新成功' : '聯絡簿發佈成功'),
          ),
          backgroundColor: const Color(0xFF00A36C),
        ),
      );
      Navigator.pop(context, true);
    } else {
      _showTip(res.message.isNotEmpty ? res.message : '儲存失敗，請稍後再試。');
    }
  }

  void _showTip(String msg) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
        title: const Text('提示'),
        content: Text(msg),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('確定'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cfg = widget.configItem;
    final theme = _resolveTeacherCardTheme(cfg.itemNo, cfg.itemNm);
    final bool hasPhraseTarget = cfg.style == 'T' || cfg.showNote;
    final TextEditingController phraseTargetCtrl =
    cfg.style == 'T' ? _textController : _noteController;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F8FC),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF6F8FC),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Container(
              width: 34.w,
              height: 34.w,
              decoration: const BoxDecoration(
                color: Color(0xFF1B2B48),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chevron_left,
                color: Colors.white,
                size: 20.sp,
              ),
            ),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            _isEditMode ? '編輯聯絡簿項目' : '填寫聯絡簿',
            style: TextStyle(
              fontSize: 17.sp,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1B2B48),
            ),
          ),
        ),
        body: Stack(
          children: [
            SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16.w, 6.h, 16.w, 32.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildTargetStudentsBar(),
                  SizedBox(height: 12.h),

                  // 新增模式固定顯示「填寫課程」選擇區塊（不再隱藏）
                  if (!_isEditMode) ...[
                    _buildCoursePicker(),
                    SizedBox(height: 14.h),
                  ],

                  // 主填寫卡片（依 STYLE 呈現對應元件）
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18.r),
                      border: Border.all(color: theme.borderColor, width: 1.2),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(17.r),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: double.infinity,
                            color: theme.headerColor,
                            padding: EdgeInsets.symmetric(
                              horizontal: 14.w,
                              vertical: 10.h,
                            ),
                            child: Row(
                              children: [
                                Text(
                                  theme.emoji,
                                  style: TextStyle(fontSize: 16.sp),
                                ),
                                SizedBox(width: 6.w),
                                Text(
                                  cfg.itemNm,
                                  style: TextStyle(
                                    fontSize: 14.sp,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF1B2B48),
                                  ),
                                ),
                                SizedBox(width: 6.w),
                                Expanded(
                                  child: Text(
                                    theme.subtitleEn,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.sp,
                                      color: const Color(0xFF5A6577),
                                    ),
                                  ),
                                ),
                                if (hasPhraseTarget)
                                  GestureDetector(
                                    onTap: () =>
                                        _showQuickPhrasesSheet(phraseTargetCtrl),
                                    child: Container(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 8.w,
                                        vertical: 3.h,
                                      ),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.85),
                                        borderRadius:
                                        BorderRadius.circular(10.r),
                                      ),
                                      child: Text(
                                        '常用片語',
                                        style: TextStyle(
                                          fontSize: 10.sp,
                                          fontWeight: FontWeight.w700,
                                          color: const Color(0xFF5C59FD),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: EdgeInsets.all(14.w),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildDynamicInputByStyle(cfg, theme),

                                // 若允許備註 (showNote == Y) 且本身非純文字輸入
                                if (cfg.showNote && cfg.style != 'T') ...[
                                  SizedBox(height: 12.h),
                                  _LongPressFieldWrapper(
                                    onLongPress: () =>
                                        _showQuickPhrasesSheet(_noteController),
                                    child: TextField(
                                      controller: _noteController,
                                      maxLines: 2,
                                      style: TextStyle(fontSize: 13.sp),
                                      decoration: InputDecoration(
                                        hintText: '填寫其他留言…（長按可插入常用片語）',
                                        hintStyle: TextStyle(
                                          fontSize: 12.sp,
                                          color: const Color(0xFF94A3B8),
                                        ),
                                        filled: true,
                                        fillColor: theme.fillColor,
                                        contentPadding: EdgeInsets.all(12.w),
                                        border: OutlineInputBorder(
                                          borderRadius:
                                          BorderRadius.circular(12.r),
                                          borderSide: BorderSide(
                                            color: theme.borderColor,
                                          ),
                                        ),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius:
                                          BorderRadius.circular(12.r),
                                          borderSide: BorderSide(
                                            color: theme.borderColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],

                                // 照片與連結工具列
                                if (cfg.showPhoto || cfg.showUrl) ...[
                                  SizedBox(height: 12.h),
                                  Wrap(
                                    spacing: 8.w,
                                    runSpacing: 8.h,
                                    children: [
                                      if (cfg.showPhoto)
                                        _buildMediaButton(
                                          icon: Icons.photo_library_outlined,
                                          label: '+ 選擇照片',
                                          onTap: _pickPhoto,
                                        ),
                                      if (cfg.showUrl)
                                        _buildMediaButton(
                                          icon: Icons.link_rounded,
                                          label: '+ 貼上連結',
                                          onTap: () =>
                                              _showAddOrEditUrlDialog(),
                                        ),
                                    ],
                                  ),
                                ],

                                if (_photos.isNotEmpty) ...[
                                  SizedBox(height: 12.h),
                                  _buildEditablePhotosList(),
                                ],

                                if (_urls.isNotEmpty) ...[
                                  SizedBox(height: 12.h),
                                  _buildEditableUrlsList(),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  SizedBox(height: 24.h),

                  GestureDetector(
                    onTap: _onSubmit,
                    child: Container(
                      width: double.infinity,
                      height: 48.h,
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
                        borderRadius: BorderRadius.circular(24.r),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF1F4A9A).withOpacity(0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _isEditMode ? '儲存修改' : '發佈',
                        style: TextStyle(
                          fontSize: 16.sp,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 1,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_isSaving)
              Container(
                color: Colors.black.withOpacity(0.2),
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTargetStudentsBar() {
    final names = widget.targetStudents.map((s) => s.csNm).join('、');
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: const Color(0xFFE5EAF2)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.people_alt_outlined,
            size: 18.sp,
            color: const Color(0xFF3E7BFA),
          ),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              '對象（${widget.targetStudents.length} 人）：$names',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1B2B48),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 固定顯示的「填寫課程」選擇區塊（支援 1 門課自動預選與查無課程原因提示）
  Widget _buildCoursePicker() {
    final bool hasCourses = _selectableCourses.isNotEmpty;
    final String? validSelectedValue =
    _selectableCourses.any((c) => c.courseNo == _selectedCourseNo)
        ? _selectedCourseNo
        : null;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(14.w, 10.h, 14.w, 12.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(
          color: hasCourses ? const Color(0xFFE5EAF2) : const Color(0xFFF5C2C7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.menu_book_outlined,
                size: 16.sp,
                color: hasCourses
                    ? const Color(0xFF3E7BFA)
                    : const Color(0xFFDC3545),
              ),
              SizedBox(width: 6.w),
              Text(
                '填寫課程',
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1B2B48),
                ),
              ),
              Text(
                ' *',
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFE55353),
                ),
              ),
              const Spacer(),
              if (_isAutoSelectedCourse && hasCourses)
                Container(
                  padding:
                  EdgeInsets.symmetric(horizontal: 8.w, vertical: 2.h),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE3F7EE),
                    borderRadius: BorderRadius.circular(10.r),
                  ),
                  child: Text(
                    '已自動預選',
                    style: TextStyle(
                      fontSize: 10.sp,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF00A36C),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(height: 8.h),
          if (hasCourses)
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 12.w),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: validSelectedValue,
                  isExpanded: true,
                  hint: Text(
                    '請選擇填寫課程（必填）',
                    style: TextStyle(
                      fontSize: 13.sp,
                      color: const Color(0xFF94A3B8),
                    ),
                  ),
                  dropdownColor: Colors.white,
                  borderRadius: BorderRadius.circular(12.r),
                  items: _selectableCourses
                      .map(
                        (c) => DropdownMenuItem<String>(
                      value: c.courseNo,
                      child: Text(
                        c.courseNm.isNotEmpty ? c.courseNm : c.courseNo,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1B2B48),
                        ),
                      ),
                    ),
                  )
                      .toList(),
                  onChanged: (val) => setState(() {
                    _selectedCourseNo = val;
                    _isAutoSelectedCourse = false;
                  }),
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF5F5),
                borderRadius: BorderRadius.circular(10.r),
                border: Border.all(color: const Color(0xFFFAD2D2)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: EdgeInsets.only(top: 1.h),
                    child: Icon(
                      Icons.info_outline_rounded,
                      size: 16.sp,
                      color: const Color(0xFFD9534F),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Text(
                      _noCourseReason ?? '查無可填寫的課程，請確認日期或勾選學生的所屬班級。',
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFB42318),
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// 依 STYLE (T / R / L / N / M / C / S) 渲染對應元件
  Widget _buildDynamicInputByStyle(DailyConfigItem cfg, _DailyCardTheme theme) {
    switch (cfg.style) {
      case 'R':
        final options = cfg.options;
        if ((cfg.itemNo == '0201' ||
            cfg.itemNo == '0202' ||
            cfg.itemNo == '0401' ||
            cfg.itemNm.contains('表現') ||
            cfg.itemNm.contains('成績')) &&
            options.length == 3) {
          const emojis = ['🏆', '👍', '💪'];
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(options.length, (i) {
              final opt = options[i];
              final isSelected = _selectedSingleOption == opt.listNm;
              return GestureDetector(
                onTap: () => setState(() => _selectedSingleOption = opt.listNm),
                child: Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 52.w,
                      height: 52.w,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected
                            ? theme.headerColor
                            : const Color(0xFFF1F5F9),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF3E7BFA)
                              : const Color(0xFFE2E8F0),
                          width: isSelected ? 2.2 : 1,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        emojis[i],
                        style: TextStyle(fontSize: 22.sp),
                      ),
                    ),
                    SizedBox(height: 6.h),
                    Text(
                      opt.listNm,
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight:
                        isSelected ? FontWeight.w800 : FontWeight.w500,
                        color: isSelected
                            ? const Color(0xFF1B2B48)
                            : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              );
            }),
          );
        }

        return Wrap(
          spacing: 10.w,
          runSpacing: 10.h,
          children: options.map((opt) {
            final isSelected = _selectedSingleOption == opt.listNm;
            final bool isNegative =
                opt.listNm.contains('否') || opt.listNm.contains('未');
            return GestureDetector(
              onTap: () => setState(() => _selectedSingleOption = opt.listNm),
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 10.h),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isNegative
                      ? const Color(0xFFFF7A1A)
                      : const Color(0xFF1B2B48))
                      : const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(14.r),
                ),
                child: Text(
                  opt.listNm,
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : const Color(0xFF334155),
                  ),
                ),
              ),
            );
          }).toList(),
        );

      case 'L':
        return Container(
          padding: EdgeInsets.symmetric(horizontal: 12.w),
          decoration: BoxDecoration(
            color: theme.fillColor,
            borderRadius: BorderRadius.circular(12.r),
            border: Border.all(color: theme.borderColor),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: cfg.options.any((o) => o.listNm == _selectedSingleOption)
                  ? _selectedSingleOption
                  : null,
              isExpanded: true,
              hint: const Text('請選擇'),
              items: cfg.options
                  .map(
                    (o) => DropdownMenuItem<String>(
                  value: o.listNm,
                  child: Text(o.listNm),
                ),
              )
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _selectedSingleOption = v);
              },
            ),
          ),
        );

      case 'N':
        return Row(
          children: [
            Text(
              cfg.itemNm,
              style: TextStyle(
                fontSize: 14.sp,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1B2B48),
              ),
            ),
            SizedBox(width: 12.w),
            SizedBox(
              width: 100.w,
              child: TextField(
                controller: _textController,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: TextStyle(
                  fontSize: 15.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1B2B48),
                ),
                decoration: InputDecoration(
                  hintText: '0',
                  filled: true,
                  fillColor: theme.headerColor.withOpacity(0.55),
                  contentPadding: EdgeInsets.symmetric(vertical: 8.h),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12.r),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            if (cfg.unit != null) ...[
              SizedBox(width: 10.w),
              Text(
                cfg.unit!,
                style: TextStyle(
                  fontSize: 14.sp,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1B2B48),
                ),
              ),
            ],
          ],
        );

      case 'M':
      case 'C':
        return Wrap(
          spacing: 8.w,
          runSpacing: 8.h,
          children: cfg.options.map((opt) {
            final isSelected = _selectedMultiOptions.contains(opt.listNm);
            return GestureDetector(
              onTap: () {
                setState(() {
                  if (isSelected) {
                    _selectedMultiOptions.remove(opt.listNm);
                  } else {
                    _selectedMultiOptions.add(opt.listNm);
                  }
                });
              },
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 8.h),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF1B2B48)
                      : const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(12.r),
                ),
                child: Text(
                  isSelected ? '✅ ${opt.listNm}' : opt.listNm,
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : const Color(0xFF334155),
                  ),
                ),
              ),
            );
          }).toList(),
        );

      case 'S':
        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: _startTime ?? TimeOfDay.now(),
                  );
                  if (t != null) setState(() => _startTime = t);
                },
                icon: const Icon(Icons.schedule, size: 16),
                label: Text(
                  _startTime != null ? _formatTimeOfDay(_startTime!) : '開始時間',
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 8.w),
              child: const Text('～'),
            ),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () async {
                  final t = await showTimePicker(
                    context: context,
                    initialTime: _endTime ?? TimeOfDay.now(),
                  );
                  if (t != null) setState(() => _endTime = t);
                },
                icon: const Icon(Icons.schedule, size: 16),
                label: Text(
                  _endTime != null ? _formatTimeOfDay(_endTime!) : '結束時間',
                ),
              ),
            ),
          ],
        );

      case 'T':
      default:
        return _LongPressFieldWrapper(
          onLongPress: () => _showQuickPhrasesSheet(_textController),
          child: TextField(
            controller: _textController,
            maxLines: 4,
            minLines: 3,
            style: TextStyle(fontSize: 14.sp, color: const Color(0xFF1E1E1E)),
            decoration: InputDecoration(
              hintText: '填寫今日${cfg.itemNm}…（長按可插入常用片語）',
              hintStyle: TextStyle(
                fontSize: 13.sp,
                color: const Color(0xFF94A3B8),
              ),
              filled: true,
              fillColor: theme.fillColor,
              contentPadding: EdgeInsets.all(12.w),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12.r),
                borderSide: BorderSide(color: theme.borderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12.r),
                borderSide: BorderSide(color: theme.borderColor),
              ),
            ),
          ),
        );
    }
  }

  Widget _buildMediaButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 7.h),
        decoration: BoxDecoration(
          color: const Color(0xFFEEF5FF),
          borderRadius: BorderRadius.circular(10.r),
          border: Border.all(color: const Color(0xFFC5DCFD)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15.sp, color: const Color(0xFF2F5FB8)),
            SizedBox(width: 4.w),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.sp,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF2F5FB8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEditablePhotosList() {
    return SizedBox(
      height: 86.w,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _photos.length,
        separatorBuilder: (_, __) => SizedBox(width: 10.w),
        itemBuilder: (context, index) {
          final photo = _photos[index];
          return Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10.r),
                child: Container(
                  width: 80.w,
                  height: 80.w,
                  color: const Color(0xFFF1F5F9),
                  child: photo.localPath != null
                      ? Image.file(File(photo.localPath!), fit: BoxFit.cover)
                      : Image.network(
                    _resolveFullImageUrl(photo.photoLink ?? ''),
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                    const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
              Positioned(
                top: -6,
                right: -6,
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      if (photo.photoSr != null) {
                        _deletePhotoSr.add(photo.photoSr!);
                      }
                      _photos.removeAt(index);
                    });
                  },
                  child: Container(
                    width: 22.w,
                    height: 22.w,
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF4D4F),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.close, size: 13.sp, color: Colors.white),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildEditableUrlsList() {
    return Column(
      children: List.generate(_urls.length, (i) {
        final u = _urls[i];
        return Container(
          margin: EdgeInsets.only(bottom: 6.h),
          padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 8.h),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10.r),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Icon(
                Icons.link_rounded,
                size: 16.sp,
                color: const Color(0xFF3E7BFA),
              ),
              SizedBox(width: 6.w),
              Expanded(
                child: GestureDetector(
                  onTap: () => _showAddOrEditUrlDialog(existing: u),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        u.urlNm,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.sp,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF1B2B48),
                        ),
                      ),
                      Text(
                        u.urlLink,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.sp,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(
                  Icons.close,
                  size: 16.sp,
                  color: const Color(0xFF94A3B8),
                ),
                onPressed: () => setState(() => _urls.removeAt(i)),
              ),
            ],
          ),
        );
      }),
    );
  }
}

// =========================================================================
// 工具元件：解決 TextField 攔截父層 onLongPress 問題（450ms 長按即觸發）
// =========================================================================

class _LongPressFieldWrapper extends StatefulWidget {
  final Widget child;
  final VoidCallback onLongPress;

  const _LongPressFieldWrapper({
    required this.child,
    required this.onLongPress,
  });

  @override
  State<_LongPressFieldWrapper> createState() => _LongPressFieldWrapperState();
}

class _LongPressFieldWrapperState extends State<_LongPressFieldWrapper> {
  Timer? _timer;
  Offset? _downPosition;

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
    _downPosition = null;
  }

  @override
  void dispose() {
    _cancelTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (event) {
        _cancelTimer();
        _downPosition = event.position;
        _timer = Timer(const Duration(milliseconds: 450), () {
          _cancelTimer();
          HapticFeedback.mediumImpact();
          widget.onLongPress();
        });
      },
      onPointerMove: (event) {
        if (_downPosition != null &&
            (event.position - _downPosition!).distance > 12) {
          _cancelTimer();
        }
      },
      onPointerUp: (_) => _cancelTimer(),
      onPointerCancel: (_) => _cancelTimer(),
      child: widget.child,
    );
  }
}

// =========================================================================
// 底部彈窗：從 TeacherPhrasesPage 載入常用片語並依分類挑選
// =========================================================================

class _QuickPhrasesPickerSheet extends StatefulWidget {
  const _QuickPhrasesPickerSheet();

  @override
  State<_QuickPhrasesPickerSheet> createState() =>
      _QuickPhrasesPickerSheetState();
}

class _QuickPhrasesPickerSheetState extends State<_QuickPhrasesPickerSheet> {
  List<String> get _tabs => TeacherPhrasesPage.categories;

  int _selectedTabIndex = 0;
  bool _isLoading = true;
  List _phrases = [];

  @override
  void initState() {
    super.initState();
    _loadPhrases();
  }

  Future<void> _loadPhrases() async {
    setState(() => _isLoading = true);
    final loaded = await TeacherPhrasesPage.loadSavedPhrases();
    if (!mounted) return;
    setState(() {
      _phrases = loaded;
      _isLoading = false;
    });
  }

  Future<void> _openManagePhrasesPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const TeacherPhrasesPage(),
      ),
    );
    if (!mounted) return;
    await _loadPhrases();
  }

  @override
  Widget build(BuildContext context) {
    final currentTab = _tabs[_selectedTabIndex];
    final filteredPhrases = currentTab == '全部'
        ? _phrases
        : _phrases.where((e) => e['category'] == currentTab).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: const Color(0xFFF7F9FC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24.r)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            SizedBox(height: 10.h),
            Container(
              width: 40.w,
              height: 4.h,
              decoration: BoxDecoration(
                color: const Color(0xFFD6DCE5),
                borderRadius: BorderRadius.circular(4.r),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(18.w, 12.h, 12.w, 8.h),
              child: Row(
                children: [
                  Text(
                    '常用片語',
                    style: TextStyle(
                      fontSize: 17.sp,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF1B2B48),
                    ),
                  ),
                  SizedBox(width: 8.w),
                  Text(
                    '點擊即可插入',
                    style: TextStyle(
                      fontSize: 11.sp,
                      color: const Color(0xFF8C96A5),
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: _openManagePhrasesPage,
                    icon: Icon(
                      Icons.edit_note_rounded,
                      size: 16.sp,
                      color: const Color(0xFF5C59FD),
                    ),
                    label: Text(
                      '管理片語',
                      style: TextStyle(
                        fontSize: 12.sp,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF5C59FD),
                      ),
                    ),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.symmetric(horizontal: 8.w),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20.sp,
                      color: const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),

            // 分類頁籤列（與 TeacherPhrasesPage 一致）
            SizedBox(
              height: 36.h,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: 16.w),
                itemCount: _tabs.length,
                separatorBuilder: (_, __) => SizedBox(width: 8.w),
                itemBuilder: (context, index) {
                  final isSelected = _selectedTabIndex == index;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedTabIndex = index),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      padding: EdgeInsets.symmetric(horizontal: 14.w),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? const Color(0xFF5C59FD)
                            : const Color(0xFFF1F0FE),
                        borderRadius: BorderRadius.circular(18.r),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _tabs[index],
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.bold,
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF6461FE),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            SizedBox(height: 12.h),

            // 片語清單
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : filteredPhrases.isEmpty
                  ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '此分類尚無常用片語',
                      style: TextStyle(
                        fontSize: 14.sp,
                        color: const Color(0xFF9E9E9E),
                      ),
                    ),
                    SizedBox(height: 10.h),
                    TextButton(
                      onPressed: _openManagePhrasesPage,
                      child: const Text('前往新增自訂片語'),
                    ),
                  ],
                ),
              )
                  : ListView.separated(
                physics: const BouncingScrollPhysics(),
                padding: EdgeInsets.fromLTRB(16.w, 2.h, 16.w, 20.h),
                itemCount: filteredPhrases.length,
                separatorBuilder: (_, __) => SizedBox(height: 10.h),
                itemBuilder: (context, idx) {
                  final phrase = filteredPhrases[idx]['phrase'] ?? '';
                  return InkWell(
                    onTap: () => Navigator.pop(context, phrase),
                    borderRadius: BorderRadius.circular(16.r),
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.symmetric(
                        horizontal: 16.w,
                        vertical: 13.h,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAEAFF),
                        borderRadius: BorderRadius.circular(16.r),
                        border: Border.all(
                          color: const Color(0xFF9A96FF),
                          width: 1.0,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              phrase,
                              style: TextStyle(
                                color: const Color(0xFF2E2E2E),
                                fontSize: 13.5.sp,
                                height: 1.4,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          SizedBox(width: 8.w),
                          Icon(
                            Icons.add_circle_outline_rounded,
                            size: 18.sp,
                            color: const Color(0xFF5C59FD),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =========================================================================
// 子頁 2：單一學生當日聯絡簿明細頁（Frame 59：檢視、點擊編輯、長按刪除）
// =========================================================================

class _TeacherStudentDailyDetailPage extends StatefulWidget {
  final StudentItem student;
  final DateTime date;
  final TeacherDailyStudentResponse? initialDetail;
  final List<CourseDetailItem> availableCourses;
  final List<DailyConfigItem> configItems;
  final String? initialCourseNo;

  const _TeacherStudentDailyDetailPage({
    required this.student,
    required this.date,
    this.initialDetail,
    required this.availableCourses,
    required this.configItems,
    this.initialCourseNo,
  });

  @override
  State<_TeacherStudentDailyDetailPage> createState() =>
      _TeacherStudentDailyDetailPageState();
}

class _TeacherStudentDailyDetailPageState
    extends State<_TeacherStudentDailyDetailPage> {
  TeacherDailyStudentResponse? _detail;
  bool _isLoading = false;
  bool _hasChanged = false;

  @override
  void initState() {
    super.initState();
    _detail = widget.initialDetail;
    _fetchDetail();
  }

  String _formatApiDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _fetchDetail() async {
    setState(() => _isLoading = true);
    final prefs = await SharedPreferences.getInstance();
    final res = await AuthService.getTeacherStudentDaily(
      csNo: widget.student.csNo,
      date: _formatApiDate(widget.date),
      userNo: prefs.getString('user_no') ?? '',
      xApiKey: prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '',
      roleCode: prefs.getString('role_code') ?? 'T',
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.success) _detail = res;
    });
  }

  DailyConfigItem _findConfigForItem(TeacherDailyItem item) {
    for (final c in widget.configItems) {
      if (c.itemNo == item.itemNo) return c;
    }
    return DailyConfigItem(
      itemNo: item.itemNo,
      itemNm: item.itemNm,
      style: 'T',
      showNote: true,
      showPhoto: true,
      showUrl: true,
    );
  }

  Future<void> _editItem(TeacherDailyItem item) async {
    if (_detail?.parentSigned == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('家長已完成簽名，無法再更改聯絡簿內容。')),
      );
      return;
    }

    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => _TeacherDailyEditorPage(
          date: widget.date,
          configItem: _findConfigForItem(item),
          targetStudents: [widget.student],
          availableCourses: widget.availableCourses,
          initialCourseNo: item.courseNo,
          editingItem: item,
        ),
      ),
    );

    if (saved == true && mounted) {
      _hasChanged = true;
      await _fetchDetail();
    }
  }

  Future<void> _confirmDeleteItem(TeacherDailyItem item) async {
    if (_detail?.parentSigned == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('家長已完成簽名，無法刪除聯絡簿項目。')),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14.r)),
        title: const Text('確定刪除?'),
        content: Text('確定要刪除「${item.courseNm} - ${item.itemNm}」嗎？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text(
              '刪除',
              style: TextStyle(color: Color(0xFFFF4D4F)),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final res = await AuthService.deleteDailyItem(
      csNo: widget.student.csNo,
      date: _formatApiDate(widget.date),
      dailySr: item.dailySr,
      userNo: prefs.getString('user_no') ?? '',
      xApiKey: prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '',
      roleCode: prefs.getString('role_code') ?? 'T',
    );

    if (!mounted) return;
    if (res.success) {
      _hasChanged = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已刪除該筆聯絡簿項目'),
          backgroundColor: Color(0xFF00A36C),
        ),
      );
      await _fetchDetail();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.message.isNotEmpty ? res.message : '刪除失敗'),
        ),
      );
    }
  }

  Future<void> _openAddItemPicker() async {
    if (_detail?.parentSigned == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('家長已完成簽名，無法再新增聯絡簿內容。')),
      );
      return;
    }

    final pickedCfg = await showModalBottomSheet<DailyConfigItem>(
      context: context,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.all(16.w),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '新增項目給 ${widget.student.csNm}',
                  style: TextStyle(
                    fontSize: 16.sp,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1B2B48),
                  ),
                ),
                SizedBox(height: 12.h),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    itemCount: widget.configItems.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 8.w,
                      crossAxisSpacing: 8.w,
                      childAspectRatio: 1.0,
                    ),
                    itemBuilder: (context, i) {
                      final cfg = widget.configItems[i];
                      final t = _resolveTeacherCardTheme(cfg.itemNo, cfg.itemNm);
                      return InkWell(
                        onTap: () => Navigator.pop(sheetContext, cfg),
                        borderRadius: BorderRadius.circular(12.r),
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(12.r),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(t.emoji, style: TextStyle(fontSize: 22.sp)),
                              SizedBox(height: 5.h),
                              Text(
                                cfg.itemNm,
                                maxLines: 2,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF1F4A9A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (pickedCfg == null || !mounted) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => _TeacherDailyEditorPage(
          date: widget.date,
          configItem: pickedCfg,
          targetStudents: [widget.student],
          availableCourses: widget.availableCourses,
          initialCourseNo: widget.initialCourseNo,
        ),
      ),
    );
    if (saved == true && mounted) {
      _hasChanged = true;
      await _fetchDetail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _detail?.items ?? const <TeacherDailyItem>[];
    final bool signed = _detail?.parentSigned == true;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _hasChanged);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF6F8FC),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF6F8FC),
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: Container(
              width: 34.w,
              height: 34.w,
              decoration: const BoxDecoration(
                color: Color(0xFF1B2B48),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chevron_left,
                color: Colors.white,
                size: 20.sp,
              ),
            ),
            onPressed: () => Navigator.pop(context, _hasChanged),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${widget.student.csNm} 的聯絡簿',
                style: TextStyle(
                  fontSize: 16.sp,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF1B2B48),
                ),
              ),
              Text(
                _formatApiDate(widget.date),
                style: TextStyle(
                  fontSize: 11.sp,
                  color: const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
        floatingActionButton: signed
            ? null
            : FloatingActionButton(
          backgroundColor: const Color(0xFF1B2B48),
          onPressed: _openAddItemPicker,
          child: const Icon(Icons.add, color: Colors.white),
        ),
        body: _isLoading && _detail == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
          onRefresh: _fetchDetail,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(16.w, 8.h, 16.w, 84.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (items.isNotEmpty && !signed)
                  Padding(
                    padding: EdgeInsets.only(bottom: 10.h),
                    child: Text(
                      '點擊卡片可編輯，長按卡片可刪除',
                      style: TextStyle(
                        fontSize: 11.sp,
                        color: const Color(0xFF8C96A5),
                      ),
                    ),
                  ),
                if (items.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.symmetric(vertical: 46.h),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16.r),
                    ),
                    child: Center(
                      child: Text(
                        '當日尚未填寫聯絡簿項目\n點擊右下角「+」開始新增',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14.sp,
                          color: const Color(0xFF94A3B8),
                          height: 1.5,
                        ),
                      ),
                    ),
                  )
                else
                  ...items.map((item) => _buildFilledItemCard(item)),
                SizedBox(height: 16.h),
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.symmetric(
                    horizontal: 16.w,
                    vertical: 14.h,
                  ),
                  decoration: BoxDecoration(
                    color: signed
                        ? const Color(0xFFE6F6EE)
                        : const Color(0xFF9BD0FA),
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Row(
                    children: [
                      Text('✍️', style: TextStyle(fontSize: 16.sp)),
                      SizedBox(width: 8.w),
                      Text(
                        '家長簽名',
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1B2B48),
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 12.w,
                          vertical: 4.h,
                        ),
                        decoration: BoxDecoration(
                          color: signed
                              ? const Color(0xFF00A36C)
                              : const Color(0xFF5FA3E8),
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        child: Text(
                          signed
                              ? '已簽署${_detail?.parentSignerNm != null ? ' (${_detail!.parentSignerNm})' : ''}'
                              : '待簽署',
                          style: TextStyle(
                            fontSize: 11.sp,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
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
      ),
    );
  }

  Widget _buildFilledItemCard(TeacherDailyItem item) {
    final theme = _resolveTeacherCardTheme(item.itemNo, item.itemNm);

    return Padding(
      padding: EdgeInsets.only(bottom: 12.h),
      child: GestureDetector(
        onTap: () => _editItem(item),
        onLongPress: () => _confirmDeleteItem(item),
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16.r),
            border: Border.all(color: theme.borderColor),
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
                  color: theme.headerColor,
                  padding: EdgeInsets.symmetric(
                    horizontal: 14.w,
                    vertical: 9.h,
                  ),
                  child: Row(
                    children: [
                      Text(theme.emoji, style: TextStyle(fontSize: 15.sp)),
                      SizedBox(width: 6.w),
                      Text(
                        item.itemNm,
                        style: TextStyle(
                          fontSize: 13.sp,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF1B2B48),
                        ),
                      ),
                      const Spacer(),
                      if (item.courseNm.isNotEmpty)
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 8.w,
                            vertical: 2.h,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.75),
                            borderRadius: BorderRadius.circular(8.r),
                          ),
                          child: Text(
                            item.courseNm,
                            style: TextStyle(
                              fontSize: 10.sp,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF1B2B48),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: EdgeInsets.all(14.w),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.dataText.isNotEmpty ? item.dataText : '（無內容）',
                        style: TextStyle(
                          fontSize: 14.sp,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1E293B),
                          height: 1.45,
                        ),
                      ),
                      if (item.itemNote.isNotEmpty) ...[
                        SizedBox(height: 6.h),
                        Text(
                          '備註：${item.itemNote}',
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                      ],
                      if (item.photos.isNotEmpty) ...[
                        SizedBox(height: 10.h),
                        SizedBox(
                          height: 68.w,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: item.photos.length,
                            separatorBuilder: (_, __) => SizedBox(width: 8.w),
                            itemBuilder: (context, idx) {
                              final p = item.photos[idx];
                              return ClipRRect(
                                borderRadius: BorderRadius.circular(8.r),
                                child: Image.network(
                                  _resolveFullImageUrl(p.photoLink),
                                  width: 68.w,
                                  height: 68.w,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Container(
                                    width: 68.w,
                                    height: 68.w,
                                    color: const Color(0xFFF1F5F9),
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                      if (item.urls.isNotEmpty) ...[
                        SizedBox(height: 8.h),
                        Wrap(
                          spacing: 6.w,
                          runSpacing: 6.h,
                          children: item.urls
                              .map(
                                (u) => Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 8.w,
                                vertical: 4.h,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFEEF4FF),
                                borderRadius: BorderRadius.circular(8.r),
                              ),
                              child: Text(
                                '🔗 ${u.urlNm.isNotEmpty ? u.urlNm : u.urlLink}',
                                style: TextStyle(
                                  fontSize: 11.sp,
                                  color: const Color(0xFF2F5FB8),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

