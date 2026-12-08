/// 上傳公告附件用的資料結構
class NoticeAttachmentItem {
  final String fileType; // 'P' 圖片, 'D' 文件
  final String fileName; // 顯示名稱
  final String filePath; // 本機檔案路徑

  NoticeAttachmentItem({
    required this.fileType,
    required this.fileName,
    required this.filePath,
  });
}

/// 新增公告 API 回傳結果
class CreateNoticeResponse {
  final bool success;
  final String msg;
  final CreateNoticeData? data;

  CreateNoticeResponse({
    required this.success,
    required this.msg,
    this.data,
  });

  factory CreateNoticeResponse.fromJson(Map<String, dynamic> json) {
    return CreateNoticeResponse(
      success: json['success'] ?? false,
      msg: json['msg']?.toString() ?? '',
      data: json['data'] != null
          ? CreateNoticeData.fromJson(json['data'])
          : null,
    );
  }
}

class CreateNoticeData {
  final String noticeNo;
  final String status; // 'Y' 啟用, 'S' 草稿, 'N' 停用
  final NoticeSendCounts? counts;
  final List<NoticeUploadedFile> files;

  CreateNoticeData({
    required this.noticeNo,
    required this.status,
    this.counts,
    required this.files,
  });

  factory CreateNoticeData.fromJson(Map<String, dynamic> json) {
    final list = json['files'] as List? ?? [];
    return CreateNoticeData(
      noticeNo: json['noticeNo']?.toString() ?? '',
      status: json['status']?.toString() ?? '',
      counts: json['counts'] != null
          ? NoticeSendCounts.fromJson(json['counts'])
          : null,
      files: list.map((e) => NoticeUploadedFile.fromJson(e)).toList(),
    );
  }
}

class NoticeSendCounts {
  final int sendCount;
  final int successCount;
  final int failCount;

  NoticeSendCounts({
    required this.sendCount,
    required this.successCount,
    required this.failCount,
  });

  factory NoticeSendCounts.fromJson(Map<String, dynamic> json) {
    return NoticeSendCounts(
      sendCount: json['sendCount'] ?? 0,
      successCount: json['successCount'] ?? 0,
      failCount: json['failCount'] ?? 0,
    );
  }
}

class NoticeUploadedFile {
  final int fileSr;
  final String fileType;
  final String fileName;
  final String fileLink;

  NoticeUploadedFile({
    required this.fileSr,
    required this.fileType,
    required this.fileName,
    required this.fileLink,
  });

  factory NoticeUploadedFile.fromJson(Map<String, dynamic> json) {
    return NoticeUploadedFile(
      fileSr: json['fileSr'] ?? 0,
      fileType: json['fileType']?.toString() ?? '',
      fileName: json['fileName']?.toString() ?? '',
      fileLink: json['fileLink']?.toString() ?? '',
    );
  }
}
