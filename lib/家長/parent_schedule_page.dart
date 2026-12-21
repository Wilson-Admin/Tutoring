import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';

/// 單節課表項目資料結構（後續接 API 時可直接由此對應欄位）
class ScheduleLessonItem {
  final String periodLabel; // 例：第1節
  final String courseName; // 例：英語
  final String iconEmoji; // 例：🔤
  final int colorThemeIndex; // 對應卡片色系（0:白藍、1:淺橘、2:淺綠、3:淺黃）

  const ScheduleLessonItem({
    required this.periodLabel,
    required this.courseName,
    required this.iconEmoji,
    this.colorThemeIndex = 0,
  });
}

class ParentSchedulePage extends StatefulWidget {
  /// 預留傳入目前選中學生資訊，後續接 API 時可直接帶入 csNo
  final String? csNo;
  final String? csNm;

  const ParentSchedulePage({
    super.key,
    this.csNo,
    this.csNm,
  });

  @override
  State<ParentSchedulePage> createState() => _ParentSchedulePageState();
}

class _ParentSchedulePageState extends State<ParentSchedulePage> {
  static const List<String> _weekdayLabels = ['週一', '週二', '週三', '週四', '週五'];

  /// 卡片配色主題（依設計圖順序：白藍框、淺橘、淺綠、淺黃）
  static const List _cardThemes = [
  {
  'bg': Color(0xFFFFFFFF),
  'border': Color(0xFFE3ECFA),
  'text': Color(0xFF194373),
  'shadow': Color(0x144E73F8),
  },
  {
  'bg': Color(0xFFFFF0E5),
  'border': null,
  'text': Color(0xFF8A4513),
  'shadow': null,
  },
  {
  'bg': Color(0xFFEEFBF0),
  'border': null,
  'text': Color(0xFF1A7F44),
  'shadow': null,
  },
  {
  'bg': Color(0xFFFFF7E2),
  'border': null,
  'text': Color(0xFF8A4513),
  'shadow': null,
  },
  ];

  int _selectedDayIndex = 0; // 0 = 週一 ~ 4 = 週五
  bool _isLoading = false;

  /// key: 0~4 對應 週一~週五
  Map<int, List<ScheduleLessonItem>> _weeklySchedule = {};

  @override
  void initState() {
    super.initState();
    _fetchScheduleData();
  }

  /// 取得課表資料（API 先保留，目前先載入假資料）
  Future<void> _fetchScheduleData() async {
    setState(() => _isLoading = true);

    // TODO: 後續改為呼叫課表 API，例如帶入 widget.csNo
    // final prefs = await SharedPreferences.getInstance();
    // final userNo = prefs.getString('user_no') ?? '';
    // final xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
    // final roleCode = prefs.getString('role_code') ?? 'P';

    final mockData = _buildMockSchedule();

    if (!mounted) return;
    setState(() {
      _weeklySchedule = mockData;
      _isLoading = false;
    });
  }

  /// 假資料（週一對應設計圖，週二～週五先提供範例課表方便測試切換）
  Map<int, List<ScheduleLessonItem>> _buildMockSchedule() {
    return {
      0: const [
        ScheduleLessonItem(
          periodLabel: '第1節',
          courseName: '英語',
          iconEmoji: '🔤',
          colorThemeIndex: 0,
        ),
        ScheduleLessonItem(
          periodLabel: '第2節',
          courseName: '數學',
          iconEmoji: '🔢',
          colorThemeIndex: 1,
        ),
        ScheduleLessonItem(
          periodLabel: '第3節',
          courseName: '課輔',
          iconEmoji: '📝',
          colorThemeIndex: 2,
        ),
        ScheduleLessonItem(
          periodLabel: '第4節',
          courseName: '暑期額外課程',
          iconEmoji: '🎨',
          colorThemeIndex: 3,
        ),
      ],
      1: const [
        ScheduleLessonItem(
          periodLabel: '第1節',
          courseName: '自然科學',
          iconEmoji: '🔬',
          colorThemeIndex: 0,
        ),
        ScheduleLessonItem(
          periodLabel: '第2節',
          courseName: '國語閱讀',
          iconEmoji: '📖',
          colorThemeIndex: 1,
        ),
        ScheduleLessonItem(
          periodLabel: '第3節',
          courseName: '課輔',
          iconEmoji: '📝',
          colorThemeIndex: 2,
        ),
      ],
      2: const [
        ScheduleLessonItem(
          periodLabel: '第1節',
          courseName: '英語會話',
          iconEmoji: '🔤',
          colorThemeIndex: 0,
        ),
        ScheduleLessonItem(
          periodLabel: '第2節',
          courseName: '數學邏輯',
          iconEmoji: '🔢',
          colorThemeIndex: 1,
        ),
        ScheduleLessonItem(
          periodLabel: '第3節',
          courseName: '課輔',
          iconEmoji: '📝',
          colorThemeIndex: 2,
        ),
        ScheduleLessonItem(
          periodLabel: '第4節',
          courseName: '美勞創作',
          iconEmoji: '🎨',
          colorThemeIndex: 3,
        ),
      ],
      3: const [
        ScheduleLessonItem(
          periodLabel: '第1節',
          courseName: '作文寫作',
          iconEmoji: '✍️',
          colorThemeIndex: 0,
        ),
        ScheduleLessonItem(
          periodLabel: '第2節',
          courseName: '數學',
          iconEmoji: '🔢',
          colorThemeIndex: 1,
        ),
        ScheduleLessonItem(
          periodLabel: '第3節',
          courseName: '課輔',
          iconEmoji: '📝',
          colorThemeIndex: 2,
        ),
      ],
      4: const [
        ScheduleLessonItem(
          periodLabel: '第1節',
          courseName: '英語',
          iconEmoji: '🔤',
          colorThemeIndex: 0,
        ),
        ScheduleLessonItem(
          periodLabel: '第2節',
          courseName: '益智桌遊',
          iconEmoji: '🧩',
          colorThemeIndex: 1,
        ),
        ScheduleLessonItem(
          periodLabel: '第3節',
          courseName: '課輔',
          iconEmoji: '📝',
          colorThemeIndex: 2,
        ),
        ScheduleLessonItem(
          periodLabel: '第4節',
          courseName: '暑期額外課程',
          iconEmoji: '🎨',
          colorThemeIndex: 3,
        ),
      ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final currentDayLabel = _weekdayLabels[_selectedDayIndex];
    final currentLessons = _weeklySchedule[_selectedDayIndex] ?? const [];

    return Scaffold(
      backgroundColor: const Color(0xFFFBFBFD),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                onRefresh: _fetchScheduleData,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: 16.w),
                  child: Column(
                    children: [
                      SizedBox(height: 18.h),
                      _buildWeekdayTabs(),
                      SizedBox(height: 22.h),
                      _buildSelectedDayHeader(currentDayLabel),
                      SizedBox(height: 18.h),
                      if (currentLessons.isEmpty)
                        _buildEmptyCard()
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: currentLessons.length,
                          separatorBuilder: (_, __) =>
                              SizedBox(height: 12.h),
                          itemBuilder: (context, index) {
                            return _buildLessonCard(
                              currentLessons[index],
                              index,
                            );
                          },
                        ),
                      SizedBox(height: 28.h),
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

  /// 頂部淺棕灰標題列（📅 本週課程表）
  Widget _buildTopBar() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 10.w, vertical: 12.h),
      decoration: const BoxDecoration(
        color: Color(0xFFEAE2DD),
        border: Border(
          bottom: BorderSide(color: Color(0xFFD6CBC4), width: 1),
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 6.w, vertical: 2.h),
              child: Icon(
                Icons.chevron_left,
                size: 24.sp,
                color: const Color(0xFF834513),
              ),
            ),
          ),
          SizedBox(width: 2.w),
          Text('📅', style: TextStyle(fontSize: 18.sp)),
          SizedBox(width: 8.w),
          Expanded(
            child: Text(
              widget.csNm != null && widget.csNm!.isNotEmpty
                  ? '本週課程表 · ${widget.csNm}'
                  : '本週課程表',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF834513),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// 週一～週五切換膠囊列
  Widget _buildWeekdayTabs() {
    return Row(
      children: List.generate(_weekdayLabels.length, (index) {
        final isSelected = _selectedDayIndex == index;

        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: index == _weekdayLabels.length - 1 ? 0 : 8.w,
            ),
            child: GestureDetector(
              onTap: () {
                if (_selectedDayIndex == index) return;
                setState(() => _selectedDayIndex = index);
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 36.h,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF834513)
                      : const Color(0xFFF3EFE8),
                  borderRadius: BorderRadius.circular(18.r),
                  boxShadow: isSelected
                      ? [
                    BoxShadow(
                      color: const Color(0xFF834513).withOpacity(0.24),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                      : null,
                ),
                child: Text(
                  _weekdayLabels[index],
                  style: TextStyle(
                    fontSize: 13.sp,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    color: isSelected
                        ? Colors.white
                        : const Color(0xFFA09A91),
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  /// 置中當日標題（例如：週一 課程表）
  Widget _buildSelectedDayHeader(String dayLabel) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          dayLabel,
          style: TextStyle(
            fontSize: 22.sp,
            fontWeight: FontWeight.w900,
            color: const Color(0xFF834513),
          ),
        ),
        SizedBox(width: 8.w),
        Text(
          '課程表',
          style: TextStyle(
            fontSize: 13.sp,
            fontWeight: FontWeight.w500,
            color: const Color(0xFFA5A5A5),
          ),
        ),
      ],
    );
  }

  /// 單節課程卡片
  Widget _buildLessonCard(ScheduleLessonItem item, int index) {
    final theme = _cardThemes[item.colorThemeIndex % _cardThemes.length];
    final bgColor = theme['bg']!;
    final borderColor = theme['border'];
    final titleColor = theme['text']!;
    final shadowColor = theme['shadow'];

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(horizontal: 18.w, vertical: 18.h),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(18.r),
        border: borderColor != null
            ? Border.all(color: borderColor, width: 1.2)
            : null,
        boxShadow: shadowColor != null
            ? [
          BoxShadow(
            color: shadowColor,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ]
            : null,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 54.w,
            child: Text(
              item.periodLabel,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.sp,
                fontWeight: FontWeight.w800,
                color: const Color(0xFF834513),
              ),
            ),
          ),
          Container(
            width: 1,
            height: 26.h,
            margin: EdgeInsets.symmetric(horizontal: 14.w),
            color: const Color(0xFFE3DDD5),
          ),
          Text(
            item.iconEmoji,
            style: TextStyle(fontSize: 22.sp),
          ),
          SizedBox(width: 10.w),
          Expanded(
            child: Text(
              item.courseName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16.sp,
                fontWeight: FontWeight.w800,
                color: titleColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyCard() {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(vertical: 40.h),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: Border.all(color: const Color(0xFFEDEAE5)),
      ),
      child: Center(
        child: Text(
          '本日無排定課程',
          style: TextStyle(
            fontSize: 14.sp,
            color: const Color(0xFF9E9E9E),
          ),
        ),
      ),
    );
  }
}
