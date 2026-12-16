import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import 'app_dialog.dart';

class FcmPromptDialog {
  /// 檢查 FCM 是否為空；無 FCM 值時依身分彈出對應風格的通知設定視窗
  static Future<void> checkAndShow({
    required BuildContext context,
    required bool isParent,
    String? defaultRoleCode,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final savedFcm = (prefs.getString('fcm_token') ?? '').trim();
    final bool hasFcm =
        savedFcm.isNotEmpty && savedFcm.toLowerCase() != 'null';

    // 有 FCM 值 (= true) 時無須詢問
    if (hasFcm) return;
    if (!context.mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (dialogContext) => _FcmPromptDialogWidget(
        isParent: isParent,
        initialEnabled: hasFcm,
        defaultRoleCode: defaultRoleCode ?? (isParent ? 'P' : 'T'),
      ),
    );
  }
}

class _FcmPromptDialogWidget extends StatefulWidget {
  final bool isParent;
  final bool initialEnabled;
  final String defaultRoleCode;

  const _FcmPromptDialogWidget({
    required this.isParent,
    required this.initialEnabled,
    required this.defaultRoleCode,
  });

  @override
  State<_FcmPromptDialogWidget> createState() => _FcmPromptDialogWidgetState();
}

class _FcmPromptDialogWidgetState extends State<_FcmPromptDialogWidget> {
  static const Color _brandBlue = Color(0xFF0055B8);
  static const Color _switchActiveBlue = Color(0xFF196CB5);
  static const Color _switchInactiveGray = Color(0xFFD5D9E0);

  late bool _isEnabled;
  bool _isUpdating = false;
  bool _isClosed = false;

  @override
  void initState() {
    super.initState();
    // 有 FCM 值 = true；無 FCM 值 = false
    _isEnabled = widget.initialEnabled;
  }

  void _closeDialog([bool result = false]) {
    if (_isClosed || !mounted) return;
    _isClosed = true;
    Navigator.of(context).pop(result);
  }

  /// 當開關由 FALSE -> TRUE 時，取得系統權限與 Token 並寫入 FCM API
  Future<void> _handleSwitchTap() async {
    if (_isUpdating) return;

    // 僅在 FALSE -> TRUE 時觸發寫入 FCM API
    if (_isEnabled) return;

    setState(() {
      _isEnabled = true;
      _isUpdating = true;
    });

    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );

      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        if (mounted) {
          setState(() {
            _isEnabled = false;
            _isUpdating = false;
          });
          AppDialog.show(
            title: '提示',
            message: '尚未允許系統通知權限，請至手機設定開啟通知。',
          );
        }
        return;
      }

      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken == null || fcmToken.isEmpty) {
        if (mounted) {
          setState(() {
            _isEnabled = false;
            _isUpdating = false;
          });
          AppDialog.show(
            title: '提示',
            message: '目前無法取得通知憑證，請稍後再試。',
          );
        }
        return;
      }

      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? widget.defaultRoleCode;

      final res = await AuthService.updateFcmToken(
        fcmToken: fcmToken,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      if (res['success'] == true) {
        await prefs.setString('fcm_token', fcmToken);
        await prefs.setBool('enable_instant_notification', true);

        setState(() {
          _isEnabled = true;
          _isUpdating = false;
        });

        // 讓使用者看到開關切換為開啟狀態後自動關閉
        await Future.delayed(const Duration(milliseconds: 500));
        _closeDialog(true);
      } else {
        setState(() {
          _isEnabled = false;
          _isUpdating = false;
        });
        final msg = res['msg']?.toString() ?? '';
        final isAuthExpired =
            msg.contains('X-API-Key') || msg.contains('已過期');
        if (!isAuthExpired) {
          AppDialog.show(
            title: '開啟通知失敗',
            message: msg.isEmpty ? '更新通知設定失敗，請稍後再試。' : msg,
          );
        }
      }
    } catch (e) {
      debugPrint('[FCM] 開啟通知發生異常: $e');
      if (mounted) {
        setState(() {
          _isEnabled = false;
          _isUpdating = false;
        });
        AppDialog.show(
          title: '異常',
          message: '開啟通知發生異常，請稍後再試。',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: EdgeInsets.symmetric(
        horizontal: widget.isParent ? 20.w : 34.w,
      ),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18.r),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(
              width: double.infinity,
              child: Padding(
                padding: widget.isParent
                    ? EdgeInsets.symmetric(horizontal: 22.w, vertical: 26.h)
                    : EdgeInsets.symmetric(horizontal: 24.w, vertical: 26.h),
                child: widget.isParent
                    ? _buildParentContent()
                    : _buildTeacherContent(),
              ),
            ),
            // 右上角關閉按鈕
            Positioned(
              top: 10.h,
              right: 10.w,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _isUpdating ? null : () => _closeDialog(false),
                child: Padding(
                  padding: EdgeInsets.all(6.w),
                  child: Icon(
                    Icons.close,
                    size: 22.sp,
                    color: const Color(0xFF757575),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 家長端樣式（左圖）
  Widget _buildParentContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildMegaphoneIcon(),
        SizedBox(height: 10.h),
        Text(
          '是否要開啟通知?',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18.sp,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF1E1E1E),
          ),
        ),
        SizedBox(height: 16.h),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                '即時掌握孩子的學習資訊\n不錯過重要的班級公告、老師訊息\n與出缺席通知!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5.sp,
                  height: 1.5,
                  color: const Color(0xFF555555),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            SizedBox(width: 14.w),
            _buildToggleSwitch(),
          ],
        ),
      ],
    );
  }

  /// 老師端樣式（右圖）
  Widget _buildTeacherContent() {
    const items = [
      '家長留言與訊息',
      '學生出缺勤異動',
      '班級公告重要通知',
      '課程及行政相關提醒',
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _buildMegaphoneIcon(),
        SizedBox(height: 10.h),
        Text(
          '開啟通知提醒',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 18.sp,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF1E1E1E),
          ),
        ),
        SizedBox(height: 6.h),
        Text(
          '即時接收重要資訊，不錯過重要通知。',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.sp,
            color: const Color(0xFF666666),
          ),
        ),
        SizedBox(height: 16.h),
        Center(
          child: IntrinsicWidth(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: items.map((text) {
                return Padding(
                  padding: EdgeInsets.only(bottom: 7.h),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 5.w,
                        height: 5.w,
                        decoration: const BoxDecoration(
                          color: _brandBlue,
                          shape: BoxShape.circle,
                        ),
                      ),
                      SizedBox(width: 8.w),
                      Text(
                        text,
                        style: TextStyle(
                          fontSize: 12.5.sp,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF2E2E2E),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        SizedBox(height: 18.h),
        Center(child: _buildToggleSwitch()),
      ],
    );
  }

  /// 藍色大聲公圖示
  Widget _buildMegaphoneIcon() {
    return Transform.rotate(
      angle: -0.18,
      child: Icon(
        Icons.campaign_rounded,
        size: 54.sp,
        color: _brandBlue,
      ),
    );
  }

  /// 自訂膠囊開關（TRUE 藍底白圓球靠右 / FALSE 灰底白圓球靠左）
  Widget _buildToggleSwitch() {
    return GestureDetector(
      onTap: _handleSwitchTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        width: 58.w,
        height: 32.h,
        padding: EdgeInsets.all(2.5.w),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16.r),
          color: _isEnabled ? _switchActiveBlue : _switchInactiveGray,
          border: Border.all(
            color: _isEnabled ? _switchActiveBlue : const Color(0xFFC5CAD3),
            width: 1.2,
          ),
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeInOut,
          alignment: _isEnabled ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 25.w,
            height: 25.w,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: _isUpdating
                ? Padding(
              padding: EdgeInsets.all(5.w),
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: _switchActiveBlue,
              ),
            )
                : null,
          ),
        ),
      ),
    );
  }
}