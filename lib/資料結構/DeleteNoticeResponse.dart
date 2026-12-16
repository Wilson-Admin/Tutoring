/// 刪除公告 API 回傳結構 (DELETE /api/tutoring/notices/{noticeNo})
class DeleteNoticeResponse {
  final bool success;
  final String msg;
  final dynamic data;

  DeleteNoticeResponse({
    required this.success,
    required this.msg,
    this.data,
  });

  factory DeleteNoticeResponse.fromJson(Map<String, dynamic> json) {
    return DeleteNoticeResponse(
      success: json['success'] == true,
      msg: json['msg']?.toString() ?? '',
      data: json['data'],
    );
  }
}

/// 刪除公告附件 API 回傳結構 (DELETE /api/tutoring/notices/{noticeNo}/files/{fileSr})
class DeleteNoticeFileResponse {
  final bool success;
  final String msg;
  final DeleteNoticeFileData? data;

  DeleteNoticeFileResponse({
    required this.success,
    required this.msg,
    this.data,
  });

  factory DeleteNoticeFileResponse.fromJson(Map<String, dynamic> json) {
    return DeleteNoticeFileResponse(
      success: json['success'] == true,
      msg: json['msg']?.toString() ?? '',
      data: json['data'] is Map<String, dynamic>
          ? DeleteNoticeFileData.fromJson(json['data'] as Map<String, dynamic>)
          : null,
    );
  }
}

class DeleteNoticeFileData {
  final String noticeNo;
  final int fileSr;

  DeleteNoticeFileData({
    required this.noticeNo,
    required this.fileSr,
  });

  factory DeleteNoticeFileData.fromJson(Map<String, dynamic> json) {
    return DeleteNoticeFileData(
      noticeNo: json['noticeNo']?.toString() ?? '',
      fileSr: json['fileSr'] is int
          ? json['fileSr'] as int
          : int.tryParse(json['fileSr']?.toString() ?? '') ?? 0,
    );
  }
}
