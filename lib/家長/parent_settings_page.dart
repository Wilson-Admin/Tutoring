import 'dart:convert';
import 'dart:io';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tutoring/API/auth_service.dart';
import 'package:tutoring/main.dart';
import 'package:tutoring/登入/LoginPage.dart';

import '../共用函式/app_dialog.dart';
import '../共用函式/app_signature_page.dart';

class ParentSettingsPage extends StatefulWidget {
  const ParentSettingsPage({super.key});

  @override
  State<ParentSettingsPage> createState() => _ParentSettingsPageState();
}

class _ParentSettingsPageState extends State<ParentSettingsPage> {

  bool _isNotificationOn = false;
  bool _isUpdatingFcm = false;

  // ─── 純樣式常數與 UI 狀態 ───
  static const Color _primaryPurple = Color(0xFF6F62FF);
  static const Color _saveButtonPurple = Color(0xFF978DFF);
  static const Color _lightLavender = Color(0xFFE7E5FF);
  static const Color _softGrayBg = Color(0xFFF4F4F6);
  static const Color _dividerColor = Color(0xFFF0F0F2);

  final TextEditingController _nameController = TextEditingController();
  final FocusNode _nameFocusNode = FocusNode();
  bool _showPasswordFields = false;

  // ─── 原有狀態與邏輯變數 ───
  int _tabIndex = 0; // 0: 帳號相關, 1: 個人資訊

  final TextEditingController _accountController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _newPasswordController = TextEditingController();

  // 密碼可見性控制
  bool _obscurePassword = true;
  bool _obscureNewPassword = true;

  String _userNo = '';
  String _userNm = '';
  String _picLink = '';
  String _signLink = '';
  String _xApiKey = '';
  String _roleCode = 'P'; // 家長端預設為 'P'

  File? _localSelectedImage;
  Uint8List? _newSignatureBytes;
  bool _hasNewSignature = false;

  bool _isUploadingPhoto = false;
  bool _isSaving = false;
  bool _isTestingFcm = false;

  // 學生列表動態資料
  List _students = [];
  Map<String, String> _schoolMap = {};
  Map<String, Map<String, dynamic>> _courseMap = {};
  bool _isLoadingStudents = false;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadParentInfo();
  }

  // ==================== 推播開關切換 ====================
  Future<void> _toggleNotification(bool targetValue) async {
    if (_isUpdatingFcm) return;

    final previousValue = _isNotificationOn;
    setState(() {
      _isNotificationOn = targetValue;
      _isUpdatingFcm = true;
    });

    try {
      final prefs = await SharedPreferences.getInstance();

      if (targetValue) {
        // FALSE -> TRUE：請求權限、取得 Token 並呼叫寫入 FCM API
        final settings = await FirebaseMessaging.instance.requestPermission(
          alert: true,
          badge: true,
          sound: true,
        );

        if (settings.authorizationStatus == AuthorizationStatus.denied) {
          if (mounted) {
            setState(() => _isNotificationOn = previousValue);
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
            setState(() => _isNotificationOn = previousValue);
            AppDialog.show(
              title: '提示',
              message: '目前無法取得通知憑證，請稍後再試。',
            );
          }
          return;
        }

        final res = await AuthService.updateFcmToken(
          fcmToken: fcmToken,
          userNo: _userNo,
          xApiKey: _xApiKey,
          roleCode: _roleCode,
        );

        if (!mounted) return;

        if (res['success'] == true) {
          await prefs.setString('fcm_token', fcmToken);
          await prefs.setBool('enable_instant_notification', true);
        } else {
          setState(() => _isNotificationOn = previousValue);
          final msg = res['msg']?.toString() ?? '';
          final isAuthExpired = msg.contains('X-API-Key') || msg.contains('已過期');
          if (!isAuthExpired) {
            AppDialog.show(
              title: '開啟通知失敗',
              message: msg.isEmpty ? '更新通知設定失敗，請稍後再試。' : msg,
            );
          }
        }
      } else {
        // TRUE -> FALSE：呼叫移除 FCM API
        final res = await AuthService.deleteFcmToken(
          userNo: _userNo,
          xApiKey: _xApiKey,
          roleCode: _roleCode,
        );

        if (!mounted) return;

        if (res['success'] == true) {
          await prefs.setString('fcm_token', '');
          await prefs.setBool('enable_instant_notification', false);
        } else {
          setState(() => _isNotificationOn = previousValue);
          final msg = res['msg']?.toString() ?? '';
          final isAuthExpired = msg.contains('X-API-Key') || msg.contains('已過期');
          if (!isAuthExpired) {
            AppDialog.show(
              title: '關閉通知失敗',
              message: msg.isEmpty ? '關閉通知失敗，請稍後再試。' : msg,
            );
          }
        }
      }
    } catch (e) {
      debugPrint('[FCM] 切換推播開關異常: $e');
      if (mounted) {
        setState(() => _isNotificationOn = previousValue);
        AppDialog.show(
          title: '異常',
          message: '更新通知設定發生異常，請稍後再試。',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUpdatingFcm = false);
      }
    }
  }

  Future<void> _loadParentInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final rawFcm = (prefs.getString('fcm_token') ?? '').trim();
    final hasFcm = rawFcm.isNotEmpty && rawFcm.toLowerCase() != 'null';

    setState(() {
      _userNo = prefs.getString('user_no') ?? prefs.getString('saved_user_phone') ?? '';
      _userNm = prefs.getString('user_nm') ?? prefs.getString('userNm') ?? '';
      _picLink = prefs.getString('picLink') ?? '';
      _signLink = prefs.getString('signLink') ?? prefs.getString('sign_link') ?? '';
      _xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      _roleCode = prefs.getString('role_code') ?? 'P';
      _isNotificationOn = hasFcm;

      _accountController.text = _userNo;
      _nameController.text = _userNm;
    });

    // 取得家長所屬學生清單
    _fetchStudents();
  }

  /// 取得學生列表 API (GET /api/tutoring/students)
  Future<void> _fetchStudents() async {
    if (_userNo.isEmpty) return;

    setState(() {
      _isLoadingStudents = true;
    });

    try {
      final url = '${AuthService.baseUrl}/api/tutoring/students';
      final response = await http
          .get(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${AuthService.commonToken}',
          'X-API-Key': _xApiKey,
          'X-User-No': _userNo,
          'X-Role-Code': _roleCode,
        },
      )
          .timeout(const Duration(seconds: 15));

      final dynamic decoded = jsonDecode(utf8.decode(response.bodyBytes));

      if (decoded is Map<String, dynamic> && decoded['success'] == true) {
        final data = decoded['data'];
        if (data is Map<String, dynamic>) {
          final items = (data['items'] as List<dynamic>?)?.cast() ?? [];
          final schools = (data['schools'] as List<dynamic>?)?.cast() ?? [];
          final courses = (data['courses'] as List<dynamic>?)?.cast() ?? [];

          final schoolMap = <String, String>{};
          for (final s in schools) {
            schoolMap['${s['depmNo']}'] = '${s['depmNm']}';
          }

          final courseMap = <String, Map<String, dynamic>>{};
          for (final c in courses) {
            courseMap['${c['courseNo']}'] = c;
          }

          if (mounted) {
            setState(() {
              _students = items;
              _schoolMap = schoolMap;
              _courseMap = courseMap;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('[Students] 取得學生列表發生異常: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingStudents = false;
        });
      }
    }
  }

  String _formatImageUrl(String rawLink) {
    if (rawLink.isEmpty) return '';
    if (rawLink.startsWith('http://') || rawLink.startsWith('https://')) {
      return rawLink;
    }
    if (rawLink.startsWith('~/')) {
      return '${AuthService.baseUrl}/${rawLink.substring(2)}';
    }
    if (rawLink.startsWith('/')) {
      return '${AuthService.baseUrl}$rawLink';
    }
    return '${AuthService.baseUrl}/$rawLink';
  }

  // ==================== 大頭照相關 ====================
  Future<void> _showImagePickerModal() async {
    if (_isUploadingPhoto) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20.r)),
      ),
      builder: (BuildContext ctx) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera, color: Color(0xFF6C63FF)),
                title: const Text('拍照'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadPhoto(ImageSource.camera);
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library, color: Color(0xFF00B074)),
                title: const Text('從相簿選取'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickAndUploadPhoto(ImageSource.gallery);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickAndUploadPhoto(ImageSource source) async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );

      if (pickedFile == null) return;

      setState(() {
        _localSelectedImage = File(pickedFile.path);
        _isUploadingPhoto = true;
      });

      final res = await AuthService.uploadPhoto(
        filePath: pickedFile.path,
        userNo: _userNo,
        xApiKey: _xApiKey,
        roleCode: _roleCode,
      );

      if (!mounted) return;

      if (res['success'] == true) {
        final data = res['data'];
        final newPicLink = (data is Map ? data['picLink'] : null)?.toString() ?? '';

        final prefs = await SharedPreferences.getInstance();
        if (newPicLink.isNotEmpty) {
          await prefs.setString('picLink', newPicLink);
        }

        setState(() {
          if (newPicLink.isNotEmpty) {
            _picLink = newPicLink;
          }
          _localSelectedImage = null;
        });

        AppDialog.show(
          title: '上傳成功',
          message: res['msg']?.toString() ?? '照片更新成功。',
        );
      } else {
        setState(() {
          _localSelectedImage = null;
        });

        final msg = res['msg']?.toString() ?? '';
        final isAuthExpired = msg.contains('X-API-Key') || msg.contains('已過期');
        if (!isAuthExpired) {
          AppDialog.show(
            title: '上傳失敗',
            message: msg.isEmpty ? '上傳失敗，請稍後再試。' : msg,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _localSelectedImage = null;
        });
        AppDialog.show(
          title: '上傳異常',
          message: '選取或上傳照片異常: $e',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
        });
      }
    }
  }

  Future<void> _deletePhoto() async {
    if (_isUploadingPhoto) return;

    final confirm = await AppDialog.showConfirm(
      context: context,
      title: '刪除大頭照',
      message: '確定要刪除大頭照嗎？',
      confirmText: '確定',
      cancelText: '取消',
    );

    if (!confirm || !mounted) return;

    setState(() {
      _isUploadingPhoto = true;
    });

    try {
      final res = await AuthService.deletePhoto(
        userNo: _userNo,
        xApiKey: _xApiKey,
        roleCode: _roleCode,
      );

      if (!mounted) return;

      if (res['success'] == true) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.remove('picLink');

        setState(() {
          _picLink = '';
          _localSelectedImage = null;
        });

        AppDialog.show(
          title: '提示',
          message: res['msg']?.toString() ?? '照片刪除成功。',
        );
      } else {
        final msg = res['msg']?.toString() ?? '';
        final isAuthExpired = msg.contains('X-API-Key') || msg.contains('已過期');
        if (!isAuthExpired) {
          AppDialog.show(
            title: '刪除失敗',
            message: msg.isEmpty ? '刪除失敗，請稍後再試。' : msg,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        AppDialog.show(
          title: '異常',
          message: '刪除大頭照發生異常: $e',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
        });
      }
    }
  }

  // ==================== 簽名跳轉 ====================
  Future<void> _openSignaturePage() async {
    final Uint8List? signatureResult = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const AppSignaturePage(title: '家長簽名'),
      ),
    );

    if (signatureResult != null && signatureResult.isNotEmpty) {
      setState(() {
        _newSignatureBytes = signatureResult;
        _hasNewSignature = true;
      });
    }
  }

  // ==================== 測試推播 ====================
  Future<void> _handleTestFcm() async {
    if (_isTestingFcm) return;

    setState(() {
      _isTestingFcm = true;
    });

    try {
      String? token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) {
        final prefs = await SharedPreferences.getInstance();
        token = prefs.getString('fcm_token');
      }

      if (token == null || token.isEmpty) {
        AppDialog.show(
          title: '提示',
          message: '尚未取得本機 FCM Token，請確認通知權限或稍後再試。',
        );
        return;
      }

      await Clipboard.setData(ClipboardData(text: token));

      final res = await AuthService.sendGoogleFcmNotification(
        fcmToken: token,
        title: '補習班測試通知',
        body: '這是一則直接呼叫 Google FCM HTTP v1 API 發送的推播！',
      );

      if (!mounted) return;

      if (res['success'] == true) {
        AppDialog.show(
          title: '推播已送出',
          message: '已成功向 Google FCM 伺服器提交請求！請將 App 切換至後台或查看頂部狀態列。',
        );
      } else {
        AppDialog.show(
          title: '發送失敗',
          message: 'Google 回傳錯誤：${res['msg']}',
        );
      }
    } catch (e) {
      if (mounted) {
        AppDialog.show(
          title: '異常',
          message: '測試過程發生錯誤：$e',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isTestingFcm = false;
        });
      }
    }
  }

  // ==================== 儲存設定 ====================
  // ==================== 儲存設定 ====================
  Future<void> _handleSaveSettings() async {
    if (_isSaving) return;
    FocusManager.instance.primaryFocus?.unfocus();

    final account = _accountController.text.trim();
    final updatedName = _nameController.text.trim();
    final oldPassword = _passwordController.text.trim();
    final newPassword = _newPasswordController.text.trim();

    // 先檢查使用者名稱是否為空
    if (updatedName.isEmpty) {
      AppDialog.show(
        title: '請輸入名稱',
        message: '使用者名稱不可為空。',
      );
      return;
    }

    final alphaNumericRegex = RegExp(r'^[a-zA-Z0-9]+$');

    if (account.isNotEmpty && !alphaNumericRegex.hasMatch(account)) {
      AppDialog.show(
        title: '格式錯誤',
        message: '帳號(行動電話)僅接受英文字母及數字。',
      );
      return;
    }

    final bool hasNameChange = updatedName != _userNm;
    final bool hadNewSignature = _hasNewSignature && _newSignatureBytes != null;
    final bool hasPasswordChange = oldPassword.isNotEmpty || newPassword.isNotEmpty;

    if (hasPasswordChange) {
      if (oldPassword.isEmpty) {
        AppDialog.show(
          title: '請輸入密碼',
          message: '變更密碼時，請輸入目前密碼。',
        );
        return;
      }

      if (newPassword.isEmpty) {
        AppDialog.show(
          title: '請輸入新密碼',
          message: '請輸入欲變更的新密碼。',
        );
        return;
      }

      if (!alphaNumericRegex.hasMatch(oldPassword) || !alphaNumericRegex.hasMatch(newPassword)) {
        AppDialog.show(
          title: '格式錯誤',
          message: '密碼僅接受英文字母及數字。',
        );
        return;
      }

      if (newPassword == oldPassword) {
        AppDialog.show(
          title: '提示',
          message: '新密碼不可與目前密碼相同。',
        );
        return;
      }
    }

    setState(() {
      _isSaving = true;
    });

    try {
      String? nameSuccessMsg;

      // 1. 確定使用者名稱真的有修改才呼叫變更名稱 API
      if (hasNameChange) {
        final nameRes = await AuthService.updateUserName(
          userNm: updatedName,
          userNo: _userNo,
          xApiKey: _xApiKey,
          roleCode: _roleCode,
        );

        if (!mounted) return;

        if (nameRes['success'] == true) {
          final data = nameRes['data'];
          final returnedName = (data is Map ? data['userNm'] : null)?.toString().trim() ?? '';
          final finalName = returnedName.isNotEmpty ? returnedName : updatedName;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('user_nm', finalName);
          await prefs.setString('userNm', finalName);

          // 通知其他已開啟頁面即時刷新名稱
          AuthService.userNameNotifier.value = finalName;

          setState(() {
            _userNm = finalName;
            _nameController.text = finalName;
          });

          nameSuccessMsg = nameRes['msg']?.toString();
        } else {
          final msg = nameRes['msg']?.toString() ?? '';
          final isAuthExpired = msg.contains('X-API-Key') || msg.contains('已過期');
          if (!isAuthExpired) {
            AppDialog.show(
              title: '名稱變更失敗',
              message: msg.isEmpty ? '使用者名稱變更失敗，請稍後再試。' : msg,
            );
          }
          return;
        }
      }

      // 2. 若有手寫新簽名，呼叫上傳簽名
      if (hadNewSignature) {
        final signRes = await AuthService.uploadSignature(
          imageBytes: _newSignatureBytes!,
          userNo: _userNo,
          xApiKey: _xApiKey,
          roleCode: _roleCode,
        );

        if (!mounted) return;

        if (signRes['success'] == true) {
          final data = signRes['data'];
          final uploadedSignLink = (data is Map ? data['picLink'] : null)?.toString() ?? '';
          if (uploadedSignLink.isNotEmpty) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('signLink', uploadedSignLink);
            setState(() {
              _signLink = uploadedSignLink;
              _hasNewSignature = false;
            });
          }
        } else {
          final msg = signRes['msg']?.toString() ?? '簽名更新失敗';
          final isAuthExpired = msg.contains('X-API-Key') || msg.contains('已過期');
          if (!isAuthExpired) {
            AppDialog.show(title: '簽名儲存失敗', message: msg);
          }
          return;
        }
      }

      // 3. 僅在推播開關為開啟狀態時同步更新 FCM Token
      if (_isNotificationOn) {
        String? fcmToken;
        try {
          fcmToken = await FirebaseMessaging.instance.getToken();
        } catch (e) {
          debugPrint('[FCM] 取得 Token 失敗: $e');
        }

        if (fcmToken != null && fcmToken.isNotEmpty) {
          final fcmRes = await AuthService.updateFcmToken(
            fcmToken: fcmToken,
            userNo: _userNo,
            xApiKey: _xApiKey,
            roleCode: _roleCode,
          );

          if (fcmRes['success'] == true) {
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString('fcm_token', fcmToken);
          }
        }
      }


      if (!mounted) return;

      // 4. 處理密碼變更
      if (hasPasswordChange) {
        final res = await AuthService.changePassword(
          userNo: _userNo,
          oldPassword: oldPassword,
          newPassword: newPassword,
          confirmPassword: newPassword,
          xApiKey: _xApiKey,
          roleCode: _roleCode,
        );

        if (!mounted) return;

        if (res['success'] == true) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.remove('token');
          await prefs.remove('user_token');
          await prefs.setBool('is_logged_in', false);
          await prefs.remove('is_logged_in');
          await prefs.remove('xApiKey');
          await prefs.remove('x_api_key');

          await AppDialog.show(
            title: '密碼變更成功',
            message: res['msg']?.toString() ?? '密碼變更成功，請使用新密碼重新登入。',
          );

          if (!mounted) return;

          Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
            MaterialPageRoute(builder: (context) => const LoginPage()),
                (route) => false,
          );
          RestartWidget.restartApp(context);
          return;
        } else {
          final msg = res['msg']?.toString() ?? '';
          final isAuthExpired = msg.contains('X-API-Key') || msg.contains('已過期');
          if (!isAuthExpired) {
            AppDialog.show(
              title: '變更失敗',
              message: msg.isEmpty ? '密碼變更失敗，請確認目前密碼是否正確。' : msg,
            );
          }
          return;
        }
      }

      final successMessage = (hasNameChange && !hadNewSignature && (nameSuccessMsg?.isNotEmpty ?? false))
          ? nameSuccessMsg!
          : '設定已成功儲存';

      AppDialog.show(
        title: '提示',
        message: successMessage,
      );
    } catch (e) {
      if (mounted) {
        AppDialog.show(
          title: '異常',
          message: '儲存設定連線異常: $e',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  // ==================== 登出處理 ====================
  Future<void> _handleLogout() async {
    final shouldLogout = await AppDialog.showConfirm(
      context: context,
      title: '確定登出？',
      message: '登出後將返回登入畫面，已儲存的登入資訊將妥善保留。',
      confirmText: '確定',
      cancelText: '取消',
    );

    if (shouldLogout && mounted) {
      // 1. 呼叫後端 API 移除 FCM Token
      try {
        await AuthService.deleteFcmToken(
          userNo: _userNo,
          xApiKey: _xApiKey,
          roleCode: _roleCode,
        );
      } catch (e) {
        debugPrint('[FCM] 登出移除 FCM 異常: $e');
      }

      AuthService.userNameNotifier.value = '';

      final prefs = await SharedPreferences.getInstance();

      final isRemembered = prefs.getBool('saved_remember_me') ?? false;
      final savedPhone = prefs.getString('saved_user_phone');
      final savedPassword = prefs.getString('saved_user_password');

      // 2. 清除登入狀態與 Token
      await prefs.remove('token');
      await prefs.remove('user_token');
      await prefs.remove('xApiKey');
      await prefs.remove('x_api_key');
      await prefs.remove('fcm_token');
      await prefs.setBool('is_logged_in', false);
      await prefs.remove('is_logged_in');

      // 3. 保留「記住我」帳密
      if (isRemembered && savedPhone != null) {
        await prefs.setBool('saved_remember_me', true);
        await prefs.setString('saved_user_phone', savedPhone);
        if (savedPassword != null) {
          await prefs.setString('saved_user_password', savedPassword);
        }
      }

      if (!mounted) return;

      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (context) => const LoginPage()),
            (route) => false,
      );

      RestartWidget.restartApp(context);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nameFocusNode.dispose();
    _accountController.dispose();
    _passwordController.dispose();
    _newPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        title: Text(
          '設定',
          style: TextStyle(
            color: Colors.black,
            fontSize: 18.sp,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusManager.instance.primaryFocus?.unfocus(),
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight,
                    minWidth: constraints.maxWidth,
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _buildTabButton(
                                title: '帳號相關',
                                index: 0,
                                activeColor: _primaryPurple,
                                activeTextColor: Colors.white,
                                inactiveColor: _lightLavender,
                                inactiveTextColor: _primaryPurple,
                              ),
                            ),
                            SizedBox(width: 10.w),
                            Expanded(
                              child: _buildTabButton(
                                title: '個人資訊',
                                index: 1,
                                activeColor: const Color(0xFF00B074),
                                activeTextColor: Colors.white,
                                inactiveColor: const Color(0xFFD2F7E6),
                                inactiveTextColor: const Color(0xFF1BB383),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 24.h),
                        _tabIndex == 0 ? _buildAccountTab() : _buildProfileTab(),
                      ],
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

  Widget _buildTabButton({
    required String title,
    required int index,
    required Color activeColor,
    required Color activeTextColor,
    required Color inactiveColor,
    required Color inactiveTextColor,
  }) {
    final isSelected = _tabIndex == index;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14.r),
        onTap: () {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() {
            _tabIndex = index;
          });
          if (index == 1 && _students.isEmpty) {
            _fetchStudents();
          }
        },
        child: Ink(
          height: 46.h,
          decoration: BoxDecoration(
            color: isSelected ? activeColor : inactiveColor,
            borderRadius: BorderRadius.circular(14.r),
          ),
          child: Center(
            child: Text(
              title,
              style: TextStyle(
                color: isSelected ? activeTextColor : inactiveTextColor,
                fontSize: 15.sp,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ==================== 1. 帳號相關 ====================
  Widget _buildAccountTab() {
    final formattedUrl = _formatImageUrl(_picLink);
    final formattedSignUrl = _formatImageUrl(_signLink);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ─── 置中大頭照（維持原 onTap 更換、onLongPress 刪除） ───
        Center(
          child: GestureDetector(
            onTap: _showImagePickerModal,
            onLongPress: _deletePhoto,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 118.w,
                  height: 118.w,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(color: Colors.white, width: 3.5.w),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.14),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: Container(
                      color: const Color(0xFFE3E0FA),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (_localSelectedImage != null)
                            Image.file(
                              _localSelectedImage!,
                              fit: BoxFit.cover,
                            )
                          else if (formattedUrl.isNotEmpty)
                            Image.network(
                              formattedUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(
                                Icons.add,
                                size: 46.sp,
                                color: Colors.white,
                              ),
                            )
                          else
                            Icon(
                              Icons.add,
                              size: 46.sp,
                              color: Colors.white,
                            ),
                          if (_isUploadingPhoto)
                            Container(
                              color: Colors.black.withOpacity(0.4),
                              child: Center(
                                child: SizedBox(
                                  width: 24.w,
                                  height: 24.w,
                                  child: const CircularProgressIndicator(
                                    strokeWidth: 2.5,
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
                Positioned(
                  right: 2.w,
                  bottom: 2.w,
                  child: Container(
                    width: 32.w,
                    height: 32.w,
                    decoration: const BoxDecoration(
                      color: _primaryPurple,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.camera_alt_outlined,
                      size: 18.sp,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: 26.h),

        // ─── 帳號 ───
        _buildSectionHeader('帳號'),
        SizedBox(height: 12.h),
        _buildPillTextField(
          controller: _accountController,
          backgroundColor: _softGrayBg,
          textColor: const Color(0xFF757575),
          readOnly: true, // 新增
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
          ],
        ),

        _buildSectionDivider(),

        // ─── 名稱 ───
        _buildSectionHeader('名稱'),
        SizedBox(height: 12.h),
        _buildPillTextField(
          controller: _nameController,
          focusNode: _nameFocusNode,
          backgroundColor: _lightLavender,
          textColor: const Color(0xFF333333),
          trailing: GestureDetector(
            onTap: () => _nameFocusNode.requestFocus(),
            child: Icon(
              Icons.edit_outlined,
              color: _primaryPurple,
              size: 22.sp,
            ),
          ),
        ),
        SizedBox(height: 18.h),

        // ─── 修改密碼按鈕（點擊展開原密碼與新密碼欄位） ───
        GestureDetector(
          onTap: () {
            FocusManager.instance.primaryFocus?.unfocus();
            setState(() {
              _showPasswordFields = !_showPasswordFields;
            });
          },
          child: Container(
            height: 50.h,
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(25.r),
              border: Border.all(color: _primaryPurple, width: 1.0),
            ),
            alignment: Alignment.center,
            child: Text(
              '修改密碼',
              style: TextStyle(
                color: _primaryPurple,
                fontSize: 16.sp,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
        AnimatedCrossFade(
          duration: const Duration(milliseconds: 200),
          crossFadeState: _showPasswordFields
              ? CrossFadeState.showSecond
              : CrossFadeState.showFirst,
          firstChild: const SizedBox.shrink(),
          secondChild: Padding(
            padding: EdgeInsets.only(top: 14.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildInputField(
                  controller: _passwordController,
                  hintText: '請輸入目前密碼',
                  isPassword: true,
                  obscureText: _obscurePassword,
                  onToggleVisibility: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                ),
                SizedBox(height: 12.h),
                _buildInputField(
                  controller: _newPasswordController,
                  hintText: '請輸入新密碼',
                  isPassword: true,
                  obscureText: _obscureNewPassword,
                  onToggleVisibility: () {
                    setState(() {
                      _obscureNewPassword = !_obscureNewPassword;
                    });
                  },
                ),
              ],
            ),
          ),
        ),

        _buildSectionDivider(),

        // ─── 預設簽名區塊 ───
        _buildSectionHeader('預設簽名'),
        SizedBox(height: 12.h),
        Container(
          height: 145.h,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18.r),
            border: Border.all(color: const Color(0xFFBDBDBD), width: 1.0),
          ),
          clipBehavior: Clip.antiAlias,
          child: _newSignatureBytes != null
              ? Image.memory(
            _newSignatureBytes!,
            fit: BoxFit.contain,
          )
              : (formattedSignUrl.isNotEmpty
              ? Image.network(
            formattedSignUrl,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Center(
              child: Text(
                '尚未設定簽名',
                style: TextStyle(color: Color(0xFFBDBDBD)),
              ),
            ),
          )
              : const Center(
            child: Text(
              '尚未設定簽名',
              style: TextStyle(color: Color(0xFFBDBDBD)),
            ),
          )),
        ),
        SizedBox(height: 10.h),
        Align(
          alignment: Alignment.centerLeft,
          child: GestureDetector(
            onTap: _openSignaturePage,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: 22.w, vertical: 7.h),
              decoration: BoxDecoration(
                color: _primaryPurple,
                borderRadius: BorderRadius.circular(18.r),
              ),
              child: Text(
                '修改簽名',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 13.sp,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),

        _buildSectionDivider(),

        // ─── 即時掌握孩子的訊息通知（純樣式開關列） ───
        Container(
          height: 54.h,
          padding: EdgeInsets.symmetric(horizontal: 20.w),
          decoration: BoxDecoration(
            color: _softGrayBg,
            borderRadius: BorderRadius.circular(27.r),
          ),
          child: Row(
            children: [
              Icon(
                Icons.campaign_rounded,
                color: _primaryPurple,
                size: 28.sp,
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10.w),
                  child: Text(
                    '即時掌握孩子的訊息通知',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14.sp,
                      color: const Color(0xFF555555),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
              _buildCustomSwitch(
                value: _isNotificationOn,
                isLoading: _isUpdatingFcm,
                onChanged: _toggleNotification,
              ),
            ],
          ),
        ),
        SizedBox(height: 30.h),

        // ─── 儲存設定按鈕 ───
        ElevatedButton(
          onPressed: _isSaving ? null : _handleSaveSettings,
          style: ElevatedButton.styleFrom(
            backgroundColor: _saveButtonPurple,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26.r),
            ),
            padding: EdgeInsets.symmetric(vertical: 14.h),
          ),
          child: _isSaving
              ? SizedBox(
            width: 24.w,
            height: 24.w,
            child: const CircularProgressIndicator(
              strokeWidth: 2.5,
              color: Colors.white,
            ),
          )
              : Text(
            '儲存',
            style: TextStyle(
              fontSize: 17.sp,
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SizedBox(height: 16.h),

        // ─── 登出按鈕 ───
        Center(
          child: TextButton(
            onPressed: _handleLogout,
            child: Text(
              '登出',
              style: TextStyle(
                fontSize: 17.sp,
                color: Colors.black,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ),
        SizedBox(height: 12.h),

        // ─── 測試推播按鈕（保留原有按鈕與事件） ───
        OutlinedButton.icon(
          onPressed: _isTestingFcm ? null : _handleTestFcm,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: _primaryPurple, width: 1.2),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25.r),
            ),
            padding: EdgeInsets.symmetric(vertical: 13.h),
          ),
          icon: _isTestingFcm
              ? SizedBox(
            width: 18.w,
            height: 18.w,
            child: const CircularProgressIndicator(
              strokeWidth: 2,
              color: _primaryPurple,
            ),
          )
              : Icon(
            Icons.send_rounded,
            color: _primaryPurple,
            size: 20.sp,
          ),
          label: Text(
            _isTestingFcm ? '發送推播中…' : '發送 Google 官方測試推播',
            style: TextStyle(
              fontSize: 15.sp,
              color: _primaryPurple,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SizedBox(height: 24.h),
      ],
    );
  }

  Widget _buildSectionDivider() {
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 18.h),
      child: const Divider(
        height: 1,
        thickness: 1,
        color: _dividerColor,
      ),
    );
  }

  Widget _buildPillTextField({
    required TextEditingController controller,
    required Color backgroundColor,
    required Color textColor,
    FocusNode? focusNode,
    Widget? trailing,
    List<TextInputFormatter>? inputFormatters,
    bool readOnly = false, // 新增
  }) {
    return Container(
      height: 50.h,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(25.r),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: trailing != null ? 44.w : 20.w),
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              textAlign: TextAlign.center,
              readOnly: readOnly, // 新增
              enabled: !readOnly, // 新增
              textAlignVertical: TextAlignVertical.center,
              inputFormatters: inputFormatters,
              style: TextStyle(
                fontSize: 16.sp,
                color: textColor,
                fontWeight: FontWeight.w500,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                disabledBorder: InputBorder.none, // 新增
              ),
            ),
          ),
          if (trailing != null)
            Positioned(
              right: 18.w,
              child: trailing,
            ),
        ],
      ),
    );
  }

  Widget _buildCustomSwitch({
    required bool value,
    required ValueChanged<bool> onChanged,
    bool isLoading = false,
  }) {
    return GestureDetector(
      onTap: isLoading ? null : () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 54.w,
        height: 28.h,
        padding: EdgeInsets.all(3.w),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14.r),
          color: value ? const Color(0xFF8378FF) : const Color(0xFFD0D0D5),
          boxShadow: [
            BoxShadow(
              color: (value ? const Color(0xFF8378FF) : Colors.black).withOpacity(0.18),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 200),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 22.w,
            height: 22.w,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
            child: isLoading
                ? Padding(
              padding: EdgeInsets.all(4.w),
              child: const CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFF8378FF),
              ),
            )
                : null,
          ),
        ),
      ),
    );
  }

  // ==================== 2. 個人資訊（動態顯示學生列表） ====================
  Widget _buildProfileTab() {
    if (_isLoadingStudents) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 40.h),
        child: const Center(
          child: CircularProgressIndicator(color: Color(0xFF00B074)),
        ),
      );
    }

    if (_students.isEmpty) {
      return Padding(
        padding: EdgeInsets.symmetric(vertical: 40.h),
        child: Center(
          child: Text(
            '尚未綁定學生資料',
            style: TextStyle(fontSize: 15.sp, color: const Color(0xFF9E9E9E)),
          ),
        ),
      );
    }

    return Column(
      children: [
        ..._students.map((student) {
          final studentName = student['csNm']?.toString() ?? '';
          final classNm = student['classNm']?.toString() ?? '';
          final depmNo = student['depmNo']?.toString() ?? '';
          final schoolNm = _schoolMap[depmNo] ?? '';
          final schoolInfo = schoolNm.isNotEmpty ? '$schoolNm $classNm' : classNm;
          final picLink = student['studentPicLink']?.toString() ?? '';
          final courseNos = (student['courseNos'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
              [];

          final studentCourses = courseNos
              .map((no) => _courseMap[no])
              .whereType()
              .toList();

          return Padding(
            padding: EdgeInsets.only(bottom: 16.h),
            child: _buildStudentCardItem(
              studentName: studentName,
              schoolInfo: schoolInfo,
              picLink: picLink,
              courses: studentCourses,
            ),
          );
        }),
        SizedBox(height: 24.h),
      ],
    );
  }

  Widget _buildStudentCardItem({
    required String studentName,
    required String schoolInfo,
    required String picLink,
    required List courses,
  }) {
    final avatarUrl = _formatImageUrl(picLink);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFF757575), width: 1.0),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(18.w, 16.h, 18.w, 18.h),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 左側：學生頭像、姓名、校區班級與橫線
                Expanded(
                  flex: 11,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 60.w,
                        height: 60.w,
                        decoration: const BoxDecoration(
                          color: Color(0xFFD5D5D5),
                          shape: BoxShape.circle,
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: avatarUrl.isNotEmpty
                            ? Image.network(
                          avatarUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                            Icons.person,
                            size: 38.sp,
                            color: Colors.white,
                          ),
                        )
                            : Icon(
                          Icons.person,
                          size: 38.sp,
                          color: Colors.white,
                        ),
                      ),
                      SizedBox(height: 12.h),
                      Text(
                        studentName,
                        style: TextStyle(
                          fontSize: 22.sp,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF212121),
                        ),
                      ),
                      SizedBox(height: 4.h),
                      Text(
                        schoolInfo.trim().isEmpty ? '' : '| $schoolInfo',
                        style: TextStyle(
                          fontSize: 13.sp,
                          color: const Color(0xFF757575),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      SizedBox(height: 8.h),
                      Container(
                        height: 1.5.h,
                        width: 140.w,
                        color: const Color(0xFF90CAF9),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 10.w),
                // 右側：授課科目與教師清單
                Expanded(
                  flex: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: courses.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final course = entry.value;
                      final courseNm = course['courseNm']?.toString() ?? '';
                      final teacherNm = course['teacherNm']?.toString() ?? '';
                      final color = idx % 2 == 0
                          ? const Color(0xFF6BB8FF)
                          : const Color(0xFFE5B839);

                      return Padding(
                        padding: EdgeInsets.only(bottom: 8.h),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 12.w,
                              height: 12.w,
                              color: color,
                            ),
                            SizedBox(width: 8.w),
                            Expanded(
                              child: Text(
                                '$courseNm $teacherNm',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.sp,
                                  color: const Color(0xFF616161),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          // 卡片底部藍黃雙色斜角切線
          SizedBox(
            height: 6.h,
            width: double.infinity,
            child: CustomPaint(
              painter: _CardBottomBarPainter(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Center(
      child: Text(
        title,
        style: TextStyle(
          fontSize: 16.sp,
          fontWeight: FontWeight.w900,
          color: Colors.black,
        ),
      ),
    );
  }

  Widget _buildInputField({
    required TextEditingController controller,
    String? hintText,
    bool isPassword = false,
    bool obscureText = false,
    VoidCallback? onToggleVisibility,
  }) {
    return Container(
      height: 50.h,
      decoration: BoxDecoration(
        color: _softGrayBg,
        borderRadius: BorderRadius.circular(25.r),
      ),
      child: Center(
        child: TextField(
          controller: controller,
          obscureText: isPassword ? obscureText : false,
          textAlignVertical: TextAlignVertical.center,
          style: TextStyle(fontSize: 14.sp),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
          ],
          decoration: InputDecoration(
            isDense: true,
            hintText: hintText,
            hintStyle: TextStyle(
              fontSize: 14.sp,
              color: const Color(0xFF9E9E9E),
            ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: EdgeInsets.symmetric(horizontal: 20.w),
            suffixIcon: isPassword
                ? IconButton(
              icon: Icon(
                obscureText ? Icons.visibility_off : Icons.visibility,
                color: const Color(0xFF757575),
                size: 20.sp,
              ),
              splashRadius: 20.r,
              onPressed: onToggleVisibility,
            )
                : null,
          ),
        ),
      ),
    );
  }
}

class _CardBottomBarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const blueColor = Color(0xFF6BB8FF);
    const yellowColor = Color(0xFFE5B839);

    final bluePaint = Paint()..color = blueColor;
    final yellowPaint = Paint()..color = yellowColor;

    final splitX = size.width * 0.55;
    final slantWidth = size.height * 1.5;

    final bluePath = Path()
      ..moveTo(0, 0)
      ..lineTo(splitX + slantWidth, 0)
      ..lineTo(splitX, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(bluePath, bluePaint);

    final yellowPath = Path()
      ..moveTo(splitX + slantWidth + 2, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width, size.height)
      ..lineTo(splitX + 2, size.height)
      ..close();
    canvas.drawPath(yellowPath, yellowPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}