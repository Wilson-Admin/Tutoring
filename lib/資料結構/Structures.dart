class LoginResponse {
  final bool success;
  final String msg;
  final LoginData? data;

  LoginResponse({
    required this.success,
    required this.msg,
    this.data,
  });

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    return LoginResponse(
      success: json['success'] ?? false,
      msg: json['msg'] ?? '',
      data: json['data'] != null ? LoginData.fromJson(json['data']) : null,
    );
  }
}

class LoginData {
  static const List<String> _staffRolePriority = ['A', 'M', 'S', 'T'];

  final String userNo;
  final String userNm;
  final String picLink;
  final String signLink;
  final String fcm;
  final String xApiKey;
  final List<SchoolRole> schools;

  LoginData({
    required this.userNo,
    required this.userNm,
    required this.picLink,
    required this.signLink,
    required this.fcm,
    required this.xApiKey,
    required this.schools,
  });

  factory LoginData.fromJson(Map<String, dynamic> json) {
    return LoginData(
      userNo: (json['userNo'] ?? '').toString().trim(),
      userNm: (json['userNm'] ?? '').toString().trim(),
      picLink: (json['picLink'] ?? '').toString().trim(),
      signLink: (json['signLink'] ?? json['signLnk'] ?? '').toString().trim(),
      fcm: (json['fcm'] ?? '').toString().trim(),
      xApiKey: (json['xApiKey'] ?? '').toString().trim(),
      schools: (json['schools'] as List<dynamic>?)
          ?.whereType()
          .map((e) => SchoolRole.fromJson(Map<String, dynamic>.from(e)))
          .toList() ??
          [],
    );
  }

  /// 判斷是否包含家長身分 (P)
  bool get hasParentRole =>
      schools.any((s) => s.roleCode.toUpperCase() == 'P');

  /// 判斷是否包含教職/管理身分 (A: 管理員, M: 主管, T: 老師, S: 櫃台/行政)
  bool get hasTeacherRole {
    const staffRoles = {'A', 'M', 'T', 'S'};
    return schools.any((s) => staffRoles.contains(s.roleCode.toUpperCase()));
  }

  /// 判斷是否同時具備家長與教職多重角色
  bool get hasMultipleRoles => hasParentRole && hasTeacherRole;

  /// 取得可執行出勤打卡的分校清單（排除家長 P，依 depmNo 去重）
  List<SchoolRole> getAttendanceSchools({String? preferredRoleCode}) {
    final preferred = preferredRoleCode?.trim().toUpperCase();
    final Map<String, SchoolRole> byDepmNo = {};

    for (final s in schools) {
      final depmNo = s.depmNo.trim();
      final role = s.roleCode.trim().toUpperCase();
      if (depmNo.isEmpty || !_staffRolePriority.contains(role)) continue;

      final existing = byDepmNo[depmNo];
      if (existing == null) {
        byDepmNo[depmNo] = s;
      } else if (preferred != null && preferred.isNotEmpty) {
        if (role == preferred && existing.roleCode.toUpperCase() != preferred) {
          byDepmNo[depmNo] = s;
        }
      } else {
        final newRank = _staffRolePriority.indexOf(role);
        final oldRank =
        _staffRolePriority.indexOf(existing.roleCode.toUpperCase());
        if (newRank >= 0 && (oldRank < 0 || newRank < oldRank)) {
          byDepmNo[depmNo] = s;
        }
      }
    }

    return byDepmNo.values.toList();
  }

  /// 取得預設教職身分代碼（若有多重教職身分，優先序 A > M > S > T）
  String get primaryStaffRoleCode {
    final list = getAttendanceSchools();
    if (list.isEmpty) return 'T';
    return list.first.roleCode.toUpperCase();
  }
}

class SchoolRole {
  final String depmNo;
  final String depmNm;
  final String roleCode;

  SchoolRole({
    required this.depmNo,
    required this.depmNm,
    required this.roleCode,
  });

  factory SchoolRole.fromJson(Map<String, dynamic> json) {
    return SchoolRole(
      depmNo: (json['depmNo'] ?? '').toString().trim(),
      depmNm: (json['depmNm'] ?? '').toString().trim(),
      roleCode: (json['roleCode'] ?? '').toString().trim().toUpperCase(),
    );
  }
}
