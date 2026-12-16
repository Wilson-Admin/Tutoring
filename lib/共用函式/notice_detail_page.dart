import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../API/auth_service.dart';
import '../資料結構/AdminNoticeDetailResponse.dart';
import '../資料結構/AdminNoticeListResponse.dart';
import '../資料結構/NoticeResponse.dart';
import 'image_download_util.dart';

class _DisplayNoticeFile {
  final String fileType;
  final String fileName;
  final String fileLink;

  const _DisplayNoticeFile({
    required this.fileType,
    required this.fileName,
    required this.fileLink,
  });
}

class NoticeDetailPage extends StatefulWidget {
  final NoticeItem? notice;
  final AdminNoticeItem? adminNotice;

  const NoticeDetailPage({
    super.key,
    this.notice,
    this.adminNotice,
  }) : assert(notice != null || adminNotice != null);

  @override
  State<NoticeDetailPage> createState() => _NoticeDetailPageState();
}

class _NoticeDetailPageState extends State<NoticeDetailPage> {
  final String baseUrl = AuthService.baseUrl;

  bool _isLoadingFiles = false;
  List<AdminNoticeFile> _adminFiles = [];

  @override
  void initState() {
    super.initState();
    // 管理端列表不含 files，進入詳情頁時補呼單筆公告 API 取得圖片與附件
    if (widget.notice == null && widget.adminNotice != null) {
      _fetchAdminNoticeFiles();
    }
  }

  Future<void> _fetchAdminNoticeFiles() async {
    final admin = widget.adminNotice;
    if (admin == null) return;

    setState(() => _isLoadingFiles = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey = prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = (prefs.getString('role_code') ?? 'M').toUpperCase();

      final res = await AuthService.getNoticeDetail(
        noticeNo: admin.noticeNo,
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      if (res.success && res.data != null) {
        setState(() {
          _adminFiles = res.data!.files;
        });
      }
    } catch (e) {
      debugPrint('[NoticeDetail] 讀取單筆公告附件失敗: $e');
    } finally {
      if (mounted) {
        setState(() => _isLoadingFiles = false);
      }
    }
  }

  /// 處理圖片與檔案的完整網址轉換邏輯，並進行 URL 編碼
  String _getFullUrl(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return '';
    String fullUrl = trimmed;

    if (trimmed.startsWith('~/')) {
      fullUrl = '$baseUrl/${trimmed.substring(2)}';
    } else if (trimmed.startsWith('/')) {
      fullUrl = '$baseUrl$trimmed';
    } else if (!trimmed.startsWith('http://') && !trimmed.startsWith('https://')) {
      fullUrl = '$baseUrl/$trimmed';
    }

    return Uri.encodeFull(fullUrl);
  }

  /// 核心發送網址的方法：區分外部下載(PDF/檔案)與內部網頁(一般URL)
  Future<void> _launchURL(BuildContext context, String urlString, {bool isExternal = false}) async {
    final fullUrlString = _getFullUrl(urlString);
    final Uri url = Uri.parse(fullUrlString);

    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(
          url,
          mode: isExternal ? LaunchMode.externalApplication : LaunchMode.inAppWebView,
        );
      } else {
        await launchUrl(
          url,
          mode: isExternal ? LaunchMode.externalApplication : LaunchMode.inAppWebView,
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('無法開啟該連結，請檢查網路或網址是否有效')),
        );
      }
    }
  }

  /// 針對「內文純文字」的網址，自動判別 URL 類型並執行對應行為
  void _handleTextUrlClick(BuildContext context, String urlString) {
    final fullUrlString = _getFullUrl(urlString);
    final lowerUrl = fullUrlString.toLowerCase();

    if (lowerUrl.endsWith('.png') ||
        lowerUrl.endsWith('.jpg') ||
        lowerUrl.endsWith('.jpeg') ||
        lowerUrl.endsWith('.gif') ||
        lowerUrl.endsWith('.webp')) {
      _showImageDialog(context, fullUrlString);
    } else if (lowerUrl.endsWith('.pdf')) {
      _launchURL(context, fullUrlString, isExternal: true);
    } else {
      _launchURL(context, fullUrlString, isExternal: false);
    }
  }

  /// 原生解析「內文純文字」網址並轉換為可點擊的 TextSpan
  List<InlineSpan> _buildTextSpans(BuildContext context, String text, TextStyle baseStyle) {
    final List<InlineSpan> spans = [];
    final RegExp urlRegex = RegExp(r'(https?:\/\/[^\s]+)', caseSensitive: false);
    final matches = urlRegex.allMatches(text);
    int lastMatchEnd = 0;

    for (var match in matches) {
      if (match.start > lastMatchEnd) {
        spans.add(TextSpan(text: text.substring(lastMatchEnd, match.start), style: baseStyle));
      }
      final String url = match.group(0)!;
      spans.add(
        TextSpan(
          text: url,
          style: baseStyle.copyWith(
            color: const Color(0xFF3872F6),
            decoration: TextDecoration.underline,
          ),
          recognizer: TapGestureRecognizer()..onTap = () => _handleTextUrlClick(context, url),
        ),
      );
      lastMatchEnd = match.end;
    }
    if (lastMatchEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastMatchEnd), style: baseStyle));
    }
    return spans;
  }

  /// 點擊圖片滿版放大查看，右下角提供下載按鈕
  void _showImageDialog(BuildContext context, String imageUrl) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: EdgeInsets.zero,
          child: Stack(
            children: [
              GestureDetector(
                onTap: () => Navigator.of(dialogContext).pop(),
                child: InteractiveViewer(
                  panEnabled: true,
                  minScale: 0.5,
                  maxScale: 4,
                  child: Image.network(
                    imageUrl,
                    fit: BoxFit.contain,
                    width: double.infinity,
                    height: double.infinity,
                  ),
                ),
              ),
              Positioned(
                bottom: 30.h,
                right: 20.w,
                child: FloatingActionButton(
                  backgroundColor: const Color(0xFF6366F1),
                  onPressed: () {
                    ImageDownloadUtil.saveImageToGallery(context, imageUrl);
                  },
                  child: const Icon(Icons.download, color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _formatDateString(String dateStr) {
    try {
      final DateTime dt = DateTime.parse(dateStr);
      return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
    } catch (e) {
      return dateStr;
    }
  }

  @override
  Widget build(BuildContext context) {
    final String title = widget.notice?.title ?? widget.adminNotice?.title ?? '';
    final String startDate = widget.notice?.startDate ?? widget.adminNotice?.startDate ?? '';
    final String detail = widget.notice?.detail ?? widget.adminNotice?.detail ?? '';

    final List<_DisplayNoticeFile> files = widget.notice != null
        ? widget.notice!.files
        .map((f) => _DisplayNoticeFile(
      fileType: f.fileType,
      fileName: f.fileName,
      fileLink: f.fileLink,
    ))
        .toList()
        : _adminFiles
        .map((f) => _DisplayNoticeFile(
      fileType: f.fileType,
      fileName: f.fileName,
      fileLink: f.fileLink,
    ))
        .toList();

    final imageFiles = files.where((f) => f.fileType == 'P' && f.fileLink.trim().isNotEmpty).toList();
    final documentFiles = files.where((f) => (f.fileType == 'D' || f.fileType == 'L') && f.fileLink.trim().isNotEmpty).toList();

    final TextStyle contentStyle = TextStyle(
      fontSize: 16.sp,
      color: const Color(0xFF333333),
      height: 1.8,
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 10.h),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 自訂返回按鈕
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  padding: EdgeInsets.only(bottom: 16.h, right: 16.w, top: 8.h),
                  child: Icon(Icons.arrow_back_ios, color: const Color(0xFF1E1E1E), size: 24.sp),
                ),
              ),

              // 標題區
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('📣', style: TextStyle(fontSize: 24.sp)),
                  SizedBox(width: 8.w),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 24.sp,
                        fontWeight: FontWeight.w900,
                        color: const Color(0xFF333333),
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: 16.h),
              Text(
                _formatDateString(startDate),
                style: TextStyle(fontSize: 16.sp, color: const Color(0xFF666666)),
              ),
              SizedBox(height: 24.h),

              // 內文 (文字內的網址採用正則解析)
              RichText(
                text: TextSpan(
                  children: _buildTextSpans(context, detail, contentStyle),
                ),
              ),
              SizedBox(height: 30.h),

              // 載入管理端附件中
              if (_isLoadingFiles)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 20.h),
                  child: const Center(child: CircularProgressIndicator()),
                ),

              // P (圖片) 區塊
              if (imageFiles.isNotEmpty) ...[
                ...imageFiles.map((img) {
                  final fullImageUrl = _getFullUrl(img.fileLink);
                  return Padding(
                    padding: EdgeInsets.only(bottom: 16.h),
                    child: GestureDetector(
                      onTap: () => _showImageDialog(context, fullImageUrl),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8.r),
                        child: Image.network(
                          fullImageUrl,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              height: 200.h,
                              color: const Color(0xFFF5F5F5),
                              child: const Center(child: CircularProgressIndicator()),
                            );
                          },
                          errorBuilder: (context, error, stackTrace) => Container(
                            height: 200.h,
                            color: const Color(0xFFF5F5F5),
                            child: const Center(child: Icon(Icons.broken_image, color: Colors.grey)),
                          ),
                        ),
                      ),
                    ),
                  );
                }),
                SizedBox(height: 20.h),
              ],

              // D (PDF) 與 L (外部連結) 區塊
              if (documentFiles.isNotEmpty) ...[
                Text(
                  '相關連結與附件',
                  style: TextStyle(fontSize: 16.sp, fontWeight: FontWeight.bold, color: const Color(0xFF333333)),
                ),
                SizedBox(height: 12.h),
                ...documentFiles.map((doc) {
                  final isLink = doc.fileType == 'L';
                  return Padding(
                    padding: EdgeInsets.only(bottom: 12.h),
                    child: InkWell(
                      onTap: () {
                        if (doc.fileType == 'D') {
                          _launchURL(context, doc.fileLink, isExternal: true);
                        } else if (doc.fileType == 'L') {
                          _launchURL(context, doc.fileLink, isExternal: false);
                        }
                      },
                      borderRadius: BorderRadius.circular(8.r),
                      child: Container(
                        padding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 14.h),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8F9FA),
                          borderRadius: BorderRadius.circular(8.r),
                          border: Border.all(color: const Color(0xFFEEEEEE)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isLink ? Icons.link : Icons.picture_as_pdf,
                              color: isLink ? const Color(0xFF3872F6) : const Color(0xFFFF4D4F),
                              size: 24.sp,
                            ),
                            SizedBox(width: 12.w),
                            Expanded(
                              child: Text(
                                doc.fileName,
                                style: TextStyle(
                                  fontSize: 15.sp,
                                  color: const Color(0xFF333333),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Icon(
                              isLink ? Icons.chevron_right : Icons.download,
                              color: const Color(0xFF9E9E9E),
                              size: 24.sp,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ],
              SizedBox(height: 40.h),
            ],
          ),
        ),
      ),
    );
  }
}
