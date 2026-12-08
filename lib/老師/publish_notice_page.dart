import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../共用函式/app_dialog.dart';
import '../資料結構/CreateNoticeResponse.dart';

class _TargetOption {
  final dynamic id;
  final String name;
  const _TargetOption(this.id, this.name);
}

class _DropdownOption {
  final String value;
  final String label;
  const _DropdownOption(this.value, this.label);
}

class PublishNoticePage extends StatefulWidget {
  const PublishNoticePage({super.key});

  @override
  State<PublishNoticePage> createState() => _PublishNoticePageState();
}

class _PublishNoticePageState extends State<PublishNoticePage> {
  String _roleCode = '';

  // 公告狀態：S 草稿, Y 啟用, N 停用
  String _status = 'S';

  // 顯示選項
  bool _pinTop = true;
  bool _popup = false;

  // 公告分類：S 校園公告, A 活動公告, M 系統維護
  String _noticeType = 'S';

  // 發布對象：A 全校家長, C 特定班級, I 指定課程, S 指定學生
  String _targetType = 'A';

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _detailController = TextEditingController();

  DateTime _startDate = DateUtils.dateOnly(DateTime.now());
  DateTime? _endDate;

  // 附件圖片列表
  final List<NoticeAttachmentItem> _imageAttachments = [];
  // 外部連結列表
  final List<String> _externalLinks = [];

  // 範例選項（後續可改由班級 / 課程 / 學生清單 API 帶入）
  final List<_TargetOption> _courseOptions = const [
    _TargetOption(1, 'ESL班'),
    _TargetOption(2, 'LM1'),
    _TargetOption(3, 'LM2'),
    _TargetOption(4, '國語'),
    _TargetOption(5, '數學'),
    _TargetOption(6, '作文'),
    _TargetOption(7, '才藝'),
  ];
  final List<_TargetOption> _classOptions = const [
    _TargetOption(3388, '美茵班'),
    _TargetOption(3389, '安親班'),
  ];
  final List<_TargetOption> _studentOptions = const [];

  final Set<dynamic> _selectedTargetIds = {};
  bool _isSubmitting = false;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadRoleCode();
  }

  Future<void> _loadRoleCode() async {
    final prefs = await SharedPreferences.getInstance();
    final role = (prefs.getString('role_code') ?? '').toUpperCase();
    if (!mounted) return;
    setState(() {
      _roleCode = role;
      if (_roleCode != 'A' && _noticeType == 'M') {
        _noticeType = 'S';
      }
    });
  }

  List<_DropdownOption> get _noticeTypeOptions => [
    const _DropdownOption('S', '校園公告'),
    const _DropdownOption('A', '活動公告'),
    if (_roleCode == 'A') const _DropdownOption('M', '系統維護'),
  ];

  @override
  void dispose() {
    _titleController.dispose();
    _detailController.dispose();
    super.dispose();
  }

  String _formatDateDisplay(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y/$m/$d';
  }

  String _formatDateApi(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _pickDate({required bool isStart}) async {
    FocusScope.of(context).unfocus();

    final startOnly = DateUtils.dateOnly(_startDate);
    final firstDate = isStart ? DateTime(2020) : startOnly;

    DateTime initial = isStart ? startOnly : DateUtils.dateOnly(_endDate ?? startOnly);
    if (initial.isBefore(firstDate)) {
      initial = firstDate;
    }

    final picked = await showDatePicker(
      context: context,
      locale: const Locale('zh', 'TW'),
      initialDate: initial,
      firstDate: firstDate,
      lastDate: DateTime(2035),
      helpText: isStart ? '選擇開始日期' : '選擇結束日期',
      cancelText: '取消',
      confirmText: '確定',
      fieldLabelText: '輸入日期',
      fieldHintText: '年/月/日',
      errorFormatText: '日期格式錯誤',
      errorInvalidText: '日期超出範圍',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF6366F1),
              onPrimary: Colors.white,
              surface: Colors.white,
              onSurface: Color(0xFF1E1E1E),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final pickedOnly = DateUtils.dateOnly(picked);
      setState(() {
        if (isStart) {
          _startDate = pickedOnly;
          if (_endDate != null && DateUtils.dateOnly(_endDate!).isBefore(_startDate)) {
            _endDate = _startDate;
          }
        } else {
          if (pickedOnly.isBefore(startOnly)) {
            AppDialog.show(message: '結束日期不可早於開始日期');
            return;
          }
          _endDate = pickedOnly;
        }
      });
    }
  }


  Future<void> _pickImage() async {
    FocusScope.of(context).unfocus();
    final XFile? picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;

    final fileName = picked.name.contains('.')
        ? picked.name.substring(0, picked.name.lastIndexOf('.'))
        : picked.name;

    setState(() {
      _imageAttachments.add(
        NoticeAttachmentItem(
          fileType: 'P',
          fileName: fileName,
          filePath: picked.path,
        ),
      );
    });
  }

  Future<void> _showAddLinkDialog() async {
    FocusScope.of(context).unfocus();
    final linkController = TextEditingController();

    final String? added = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16.r)),
          title: Text(
            '加入外部連結',
            style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold),
          ),
          content: TextField(
            controller: linkController,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              hintText: '請輸入 https://... 網址',
              hintStyle: TextStyle(fontSize: 13.sp, color: const Color(0xFFBDBDBD)),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10.r),
              ),
              contentPadding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 10.h),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消', style: TextStyle(color: Color(0xFF757575))),
            ),
            ElevatedButton(
              onPressed: () {
                final url = linkController.text.trim();
                if (url.isNotEmpty) {
                  Navigator.pop(ctx, url);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF6366F1),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10.r)),
              ),
              child: const Text('加入'),
            ),
          ],
        );
      },
    );

    if (added != null && added.isNotEmpty) {
      setState(() {
        _externalLinks.add(added);
      });
    }
  }

  Future<void> _submitNotice() async {
    FocusScope.of(context).unfocus();

    // 1. 公告標題防呆
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      AppDialog.show(message: '請輸入公告標題');
      return;
    }

    // 2. 公告內容防呆
    final rawDetail = _detailController.text.trim();
    if (rawDetail.isEmpty) {
      AppDialog.show(message: '請輸入公告內容');
      return;
    }

    // 3. 結束日期防呆：必填且不可早於開始日期
    if (_endDate == null) {
      AppDialog.show(message: '請選擇結束日期');
      return;
    }
    if (DateUtils.dateOnly(_endDate!).isBefore(DateUtils.dateOnly(_startDate))) {
      AppDialog.show(message: '結束日期不可早於開始日期');
      return;
    }

    // 4. 發布對象防呆
    if (_targetType != 'A' && _selectedTargetIds.isEmpty) {
      AppDialog.show(message: '請至少選擇一個發布對象');
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'M';

      String detail = rawDetail;
      if (_externalLinks.isNotEmpty) {
        final linksText = _externalLinks.map((e) => '延伸閱讀：$e').join('\n');
        detail = '$detail\n\n$linksText';
      }

      final Map<String, dynamic> noticeData = {
        'noticeType': _noticeType,
        'title': title,
        'detail': detail,
        'targetType': _targetType,
        'startDate': _formatDateApi(_startDate),
        'endDate': _formatDateApi(_endDate!),
        'status': _status,
        'pinTop': _pinTop ? 'Y' : 'N',
        'popup': _popup ? 'Y' : 'N',
        'classNos': _targetType == 'C' ? _selectedTargetIds.toList() : [],
        'courseNos': _targetType == 'I' ? _selectedTargetIds.toList() : [],
        'csNos': _targetType == 'S' ? _selectedTargetIds.toList() : [],
      };

      final CreateNoticeResponse res = await AuthService.createNotice(
        noticeData: noticeData,
        attachments: _imageAttachments,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      if (res.success) {
        final msg = res.msg.isNotEmpty
            ? res.msg
            : (_status == 'S' ? '草稿儲存成功。' : '公告新增成功。');
        await AppDialog.show(message: msg);
        if (mounted) {
          Navigator.pop(context, true);
        }
      } else {
        AppDialog.show(
          title: '發布失敗',
          message: res.msg.isNotEmpty ? res.msg : '新增公告失敗，請稍後再試。',
        );
      }
    } catch (e) {
      if (mounted) {
        AppDialog.show(title: '連線異常', message: '發生異常：$e');
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  List<_TargetOption> get _currentTargetOptions {
    switch (_targetType) {
      case 'C':
        return _classOptions;
      case 'I':
        return _courseOptions;
      case 'S':
        return _studentOptions;
      default:
        return [];
    }
  }

  String get _targetSectionTitle {
    switch (_targetType) {
      case 'C':
        return '選擇班級';
      case 'I':
        return '選擇課程';
      case 'S':
        return '選擇學生';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => FocusScope.of(context).unfocus(),
        child: SafeArea(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 14.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 頂部返回鍵與標題
                Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 40.w,
                        height: 40.w,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12.r),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.chevron_left,
                          color: const Color(0xFF1E1E1E),
                          size: 24.sp,
                        ),
                      ),
                    ),
                    SizedBox(width: 14.w),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '通知中心',
                          style: TextStyle(
                            fontSize: 12.sp,
                            color: const Color(0xFF8C98A9),
                          ),
                        ),
                        Text(
                          '發布公告',
                          style: TextStyle(
                            fontSize: 22.sp,
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFF1E1E1E),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                SizedBox(height: 18.h),

                // 紫色說明 Banner
                Container(
                  width: double.infinity,
                  padding: EdgeInsets.all(16.w),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF6B63F6), Color(0xFF5B52E8)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(18.r),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF6366F1).withValues(alpha: 0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42.w,
                        height: 42.w,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(12.r),
                        ),
                        child: Icon(
                          Icons.send_outlined,
                          color: Colors.white,
                          size: 20.sp,
                        ),
                      ),
                      SizedBox(width: 14.w),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '新增一則公告',
                              style: TextStyle(
                                fontSize: 16.sp,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            SizedBox(height: 3.h),
                            Text(
                              '公告發布後，所有選定對象都會收到通知。',
                              style: TextStyle(
                                fontSize: 12.sp,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: 20.h),

                // 公告狀態
                _buildLabel('公告狀態'),
                SizedBox(height: 8.h),
                Container(
                  padding: EdgeInsets.all(4.w),
                  decoration: BoxDecoration(
                    color: const Color(0xFFECEEF5),
                    borderRadius: BorderRadius.circular(14.r),
                  ),
                  child: Row(
                    children: [
                      _buildStatusTab('草稿', 'S'),
                      _buildStatusTab('啟用', 'Y'),
                      _buildStatusTab('停用', 'N'),
                    ],
                  ),
                ),
                SizedBox(height: 20.h),

                // 顯示選項
                _buildLabel('顯示選項'),
                SizedBox(height: 8.h),
                Row(
                  children: [
                    Expanded(
                      child: _buildOptionCard(
                        title: '置頂',
                        subtitle: '固定顯示於列表最上方',
                        selected: _pinTop,
                        onTap: () => setState(() => _pinTop = !_pinTop),
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: _buildOptionCard(
                        title: '彈出',
                        subtitle: '登入時主動顯示公告',
                        selected: _popup,
                        onTap: () => setState(() => _popup = !_popup),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 20.h),

                // 公告分類
                _buildLabel('公告分類'),
                SizedBox(height: 8.h),
                _buildStringDropdown(
                  value: _noticeType,
                  options: _noticeTypeOptions,
                  onChanged: (val) {
                    if (val != null) setState(() => _noticeType = val);
                  },
                ),
                SizedBox(height: 20.h),

                // 公告標題
                _buildLabel('公告標題'),
                SizedBox(height: 8.h),
                _buildTextFieldContainer(
                  child: TextField(
                    controller: _titleController,
                    style: TextStyle(fontSize: 14.sp, color: const Color(0xFF1E1E1E)),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: '請輸入公告標題',
                      hintStyle: TextStyle(fontSize: 14.sp, color: const Color(0xFFBDBDBD)),
                    ),
                  ),
                ),
                SizedBox(height: 20.h),

                // 公告內容
                _buildLabel('公告內容'),
                SizedBox(height: 8.h),
                _buildTextFieldContainer(
                  height: 140.h,
                  child: TextField(
                    controller: _detailController,
                    maxLines: null,
                    style: TextStyle(fontSize: 14.sp, color: const Color(0xFF1E1E1E)),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: '請輸入公告內容...',
                      hintStyle: TextStyle(fontSize: 14.sp, color: const Color(0xFFBDBDBD)),
                    ),
                  ),
                ),
                SizedBox(height: 20.h),

                // 內容附件
                _buildLabel('內容附件'),
                SizedBox(height: 8.h),
                Row(
                  children: [
                    Expanded(
                      child: _buildAttachmentActionCard(
                        icon: Icons.image_outlined,
                        title: '上傳圖片',
                        subtitle: 'JPG、PNG 格式',
                        onTap: _pickImage,
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: _buildAttachmentActionCard(
                        icon: Icons.link,
                        title: '外部連結',
                        subtitle: '加入延伸閱讀網址',
                        onTap: _showAddLinkDialog,
                      ),
                    ),
                  ],
                ),

                // 已選擇的圖片預覽
                if (_imageAttachments.isNotEmpty) ...[
                  SizedBox(height: 10.h),
                  Wrap(
                    spacing: 8.w,
                    runSpacing: 8.h,
                    children: _imageAttachments.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final item = entry.value;
                      return Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10.r),
                            child: Image.file(
                              File(item.filePath),
                              width: 68.w,
                              height: 68.w,
                              fit: BoxFit.cover,
                            ),
                          ),
                          Positioned(
                            top: 2,
                            right: 2,
                            child: GestureDetector(
                              onTap: () {
                                setState(() => _imageAttachments.removeAt(idx));
                              },
                              child: Container(
                                padding: const EdgeInsets.all(2),
                                decoration: const BoxDecoration(
                                  color: Colors.black54,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(Icons.close, size: 14.sp, color: Colors.white),
                              ),
                            ),
                          ),
                        ],
                      );
                    }).toList(),
                  ),
                ],

                // 已加入的外部連結
                if (_externalLinks.isNotEmpty) ...[
                  SizedBox(height: 8.h),
                  ..._externalLinks.asMap().entries.map((entry) {
                    return Container(
                      margin: EdgeInsets.only(top: 6.h),
                      padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 8.h),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10.r),
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.link, size: 16.sp, color: const Color(0xFF6366F1)),
                          SizedBox(width: 8.w),
                          Expanded(
                            child: Text(
                              entry.value,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.sp, color: const Color(0xFF374151)),
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              setState(() => _externalLinks.removeAt(entry.key));
                            },
                            child: Icon(Icons.close, size: 16.sp, color: const Color(0xFF9E9E9E)),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
                SizedBox(height: 20.h),

                // 公告期間
                _buildLabel('公告期間'),
                SizedBox(height: 8.h),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '開始日期',
                            style: TextStyle(fontSize: 11.sp, color: const Color(0xFF8C98A9)),
                          ),
                          SizedBox(height: 6.h),
                          _buildDateBox(
                            text: _formatDateDisplay(_startDate),
                            isPlaceholder: false,
                            onTap: () => _pickDate(isStart: true),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '結束日期',
                            style: TextStyle(fontSize: 11.sp, color: const Color(0xFF8C98A9)),
                          ),
                          SizedBox(height: 6.h),
                          _buildDateBox(
                            text: _endDate != null ? _formatDateDisplay(_endDate!) : 'yyyy/月/dd',
                            isPlaceholder: _endDate == null,
                            onTap: () => _pickDate(isStart: false),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 20.h),

                // 發布對象
                _buildLabel('發布對象'),
                SizedBox(height: 8.h),
                _buildStringDropdown(
                  value: _targetType,
                  options: const [
                    _DropdownOption('A', '全校家長'),
                    _DropdownOption('C', '特定班級'),
                    _DropdownOption('I', '指定課程'),
                    _DropdownOption('S', '指定學生'),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() {
                        _targetType = val;
                        _selectedTargetIds.clear();
                      });
                    }
                  },
                ),

                // 條件式複選區（非全校時顯示）
                if (_targetType != 'A') ...[
                  SizedBox(height: 14.h),
                  Container(
                    width: double.infinity,
                    padding: EdgeInsets.all(16.w),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16.r),
                      border: Border.all(color: const Color(0xFFE6E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _targetSectionTitle,
                          style: TextStyle(
                            fontSize: 13.sp,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1E1E1E),
                          ),
                        ),
                        SizedBox(height: 4.h),
                        Text(
                          '可複選，請選擇公告要發送的對象',
                          style: TextStyle(fontSize: 11.sp, color: const Color(0xFF9E9E9E)),
                        ),
                        SizedBox(height: 12.h),
                        if (_currentTargetOptions.isEmpty)
                          Text(
                            '尚無可選資料',
                            style: TextStyle(fontSize: 12.sp, color: const Color(0xFF9E9E9E)),
                          )
                        else
                          Wrap(
                            spacing: 10.w,
                            runSpacing: 10.h,
                            children: _currentTargetOptions.map((opt) {
                              final isSelected = _selectedTargetIds.contains(opt.id);
                              return GestureDetector(
                                onTap: () {
                                  setState(() {
                                    isSelected
                                        ? _selectedTargetIds.remove(opt.id)
                                        : _selectedTargetIds.add(opt.id);
                                  });
                                },
                                child: Container(
                                  width: (MediaQuery.of(context).size.width - 92.w) / 3,
                                  padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 10.h),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFFF3F2FF)
                                        : const Color(0xFFF9FAFC),
                                    borderRadius: BorderRadius.circular(10.r),
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color(0xFF6366F1)
                                          : const Color(0xFFE5E7EB),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        isSelected
                                            ? Icons.check_box
                                            : Icons.check_box_outline_blank,
                                        size: 16.sp,
                                        color: isSelected
                                            ? const Color(0xFF6366F1)
                                            : const Color(0xFFD1D5DB),
                                      ),
                                      SizedBox(width: 6.w),
                                      Expanded(
                                        child: Text(
                                          opt.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12.sp,
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                            color: isSelected
                                                ? const Color(0xFF6366F1)
                                                : const Color(0xFF4B5563),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                      ],
                    ),
                  ),
                ],
                SizedBox(height: 28.h),

                // 底部按鈕列：取消 / 確認發布
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 48.h,
                        child: OutlinedButton(
                          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: Color(0xFFE5E7EB)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                          ),
                          child: Text(
                            '取消',
                            style: TextStyle(
                              fontSize: 15.sp,
                              fontWeight: FontWeight.bold,
                              color: const Color(0xFF4B5563),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: 12.w),
                    Expanded(
                      flex: 3,
                      child: SizedBox(
                        height: 48.h,
                        child: ElevatedButton.icon(
                          onPressed: _isSubmitting ? null : _submitNotice,
                          icon: _isSubmitting
                              ? SizedBox(
                            width: 18.sp,
                            height: 18.sp,
                            child: const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                              : Icon(Icons.send_outlined, size: 18.sp, color: Colors.white),
                          label: Text(
                            _isSubmitting ? '發布中...' : '確認發布',
                            style: TextStyle(
                              fontSize: 15.sp,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF6366F1),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14.r),
                            ),
                            elevation: 2,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 24.h),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 14.sp,
        fontWeight: FontWeight.bold,
        color: const Color(0xFF1E1E1E),
      ),
    );
  }

  Widget _buildStatusTab(String label, String value) {
    final bool selected = _status == value;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _status = value),
        child: Container(
          height: 38.h,
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10.r),
            boxShadow: selected
                ? [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 6.w,
                height: 6.w,
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFF6366F1) : const Color(0xFFB0B7C3),
                  shape: BoxShape.circle,
                ),
              ),
              SizedBox(width: 6.w),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.sp,
                  fontWeight: FontWeight.bold,
                  color: selected ? const Color(0xFF6366F1) : const Color(0xFF757575),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionCard({
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.all(14.w),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFF3F2FF) : Colors.white,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(
            color: selected ? const Color(0xFF6366F1) : const Color(0xFFE6E8F0),
            width: selected ? 1.2 : 1.0,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              selected ? Icons.check_box : Icons.check_box_outline_blank,
              size: 20.sp,
              color: selected ? const Color(0xFF6366F1) : const Color(0xFFD1D5DB),
            ),
            SizedBox(width: 8.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.bold,
                      color: selected ? const Color(0xFF6366F1) : const Color(0xFF1E1E1E),
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 10.sp, color: const Color(0xFF8C98A9)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStringDropdown({
    required String value,
    required List<_DropdownOption> options,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: const Color(0xFFE6E8F0)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: Colors.white,
          icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF4B5563)),
          style: TextStyle(fontSize: 14.sp, color: const Color(0xFF1E1E1E)),
          items: options
              .map(
                (opt) => DropdownMenuItem<String>(
              value: opt.value,
              child: Text(opt.label),
            ),
          )
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildTextFieldContainer({required Widget child, double? height}) {
    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 14.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14.r),
        border: Border.all(color: const Color(0xFFE6E8F0)),
      ),
      child: child,
    );
  }

  Widget _buildAttachmentActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 14.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14.r),
          border: Border.all(color: const Color(0xFFDCDFE6)),
        ),
        child: Row(
          children: [
            Container(
              width: 34.w,
              height: 34.w,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F2FF),
                borderRadius: BorderRadius.circular(10.r),
              ),
              child: Icon(icon, size: 18.sp, color: const Color(0xFF6366F1)),
            ),
            SizedBox(width: 10.w),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.sp,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1E1E1E),
                    ),
                  ),
                  SizedBox(height: 2.h),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 10.sp, color: const Color(0xFF9E9E9E)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateBox({
    required String text,
    required bool isPlaceholder,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12.r),
          border: Border.all(color: const Color(0xFFE6E8F0)),
        ),
        child: Row(
          children: [
            Icon(Icons.calendar_today_outlined, size: 16.sp, color: const Color(0xFF6366F1)),
            SizedBox(width: 8.w),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 13.sp,
                  color: isPlaceholder ? const Color(0xFFBDBDBD) : const Color(0xFF1E1E1E),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
