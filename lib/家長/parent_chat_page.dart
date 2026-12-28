import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil_plus/flutter_screenutil_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../API/auth_service.dart';
import '../資料結構/ChatListResponse.dart';
import 'ParentChatRoomPage.dart';

class ParentChatPage extends StatefulWidget {
  final ValueChanged<int>? onUnreadChanged;

  /// 外層若使用 IndexedStack，請傳入 `_currentIndex == 3`
  /// 避免尚未切到聊天分頁時就先建立 ParentChatRoomPage 觸發已讀 API
  final bool isActive;

  const ParentChatPage({
    super.key,
    this.onUnreadChanged,
    this.isActive = true,
  });

  @override
  State<ParentChatPage> createState() => _ParentChatPageState();
}

class _ParentChatPageState extends State<ParentChatPage> {
  bool _isLoading = true;
  List<ChatItem> _chats = [];
  Timer? _refreshTimer;
  bool _isNavigatingToRoom = false;

  // 頭像背景色調色盤
  final List<Color> _avatarColors = [
    const Color(0xFFF59E0B), // 暖橘
    const Color(0xFF7C69FF), // 靛紫
    const Color(0xFF00B7D4), // 湖水藍
    const Color(0xFF00B074), // 翠綠
    const Color(0xFFEC4899), // 粉紅
  ];

  @override
  void initState() {
    super.initState();
    _fetchParentChats();
    AuthService.userNameNotifier.addListener(_onUserNameChanged);

    // 每 10 秒自動在背景刷新一次聊天列表
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
      _fetchParentChats(isAutoRefresh: true);
    });
  }

  @override
  void didUpdateWidget(covariant ParentChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 從其他分頁切換回聊天分頁時，順便刷新最新資料與未讀數
    if (!oldWidget.isActive && widget.isActive) {
      _fetchParentChats(isAutoRefresh: true);
    }
  }

  void _onUserNameChanged() {
    if (mounted) {
      _fetchParentChats(isAutoRefresh: true);
    }
  }

  @override
  void dispose() {
    AuthService.userNameNotifier.removeListener(_onUserNameChanged);
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchParentChats({bool isAutoRefresh = false}) async {
    if (_chats.isEmpty && !isAutoRefresh) {
      setState(() => _isLoading = true);
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final userNo = prefs.getString('user_no') ?? '';
      final xApiKey =
          prefs.getString('x_api_key') ?? prefs.getString('xApiKey') ?? '';
      final roleCode = prefs.getString('role_code') ?? 'P';

      final res = await AuthService.getChats(
        userNo: userNo,
        xApiKey: xApiKey,
        roleCode: roleCode,
      );

      if (!mounted) return;

      if (res.success && res.data != null) {
        setState(() {
          _chats = res.data!.chats;
        });
        widget.onUnreadChanged?.call(res.data!.unreadTotal);
      }
    } catch (e) {
      debugPrint('[ParentChat] 讀取家長聊天室失敗: $e');
    } finally {
      if (mounted && !isAutoRefresh) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _openChatRoom(ChatItem chat, Color avatarColor) async {
    if (_isNavigatingToRoom) return;
    _isNavigatingToRoom = true;

    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ParentChatRoomPage(
            chatId: chat.chatId,
            chatName: '${chat.studentNm} 群組',
            subTitle: chat.classNm,
            themeColor: avatarColor,
            studentPicLink: chat.studentPicLink,
            showBackButton: true,
          ),
        ),
      );

      if (!mounted) return;

      // 退出聊天室後，樂觀更新將未讀歸零
      if (chat.unreadCount > 0) {
        setState(() {
          chat.unreadCount = 0;
        });
        final int newTotalUnread =
        _chats.fold(0, (sum, item) => sum + item.unreadCount);
        widget.onUnreadChanged?.call(newTotalUnread);
      }

      // 立刻觸發一次背景 API 刷新更新外部最新訊息
      _fetchParentChats(isAutoRefresh: true);
    } finally {
      _isNavigatingToRoom = false;
    }
  }

  /// 將後端相對路徑（例如 ~/School/Images/Student/xxx.jpg）轉為完整圖片網址
  String? _resolveImageUrl(String? rawLink) {
    if (rawLink == null) return null;
    final trimmed = rawLink.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return Uri.encodeFull(trimmed);
    }
    final normalized =
    trimmed.startsWith('~') ? trimmed.substring(1) : trimmed;
    final path = normalized.startsWith('/') ? normalized : '/$normalized';
    return Uri.encodeFull('${AuthService.baseUrl}$path');
  }

  String _formatTime(String rawTime) {
    if (rawTime.isEmpty) return '';
    try {
      final dt = DateTime.parse(rawTime);
      final now = DateTime.now();
      if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
        final hh = dt.hour.toString().padLeft(2, '0');
        final mm = dt.minute.toString().padLeft(2, '0');
        return '$hh:$mm';
      }
      return '${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
    } catch (_) {
      if (rawTime.length >= 16) {
        return rawTime.substring(11, 16);
      }
      return rawTime;
    }
  }

  @override
  Widget build(BuildContext context) {
    // 初次載入中先顯示置中 loading，避免只有 1 位學生時短暫閃出列表頁
    if (_isLoading && _chats.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF7C69FF)),
      );
    }

    // 只有一位學生：直接顯示聊天室，不顯示列表與上方返回鍵
    if (_chats.length == 1) {
      if (!widget.isActive) {
        return const SizedBox.shrink();
      }
      final singleChat = _chats.first;
      return ParentChatRoomPage(
        key: ValueKey(singleChat.chatId),
        chatId: singleChat.chatId,
        chatName: '${singleChat.studentNm} 群組',
        subTitle: singleChat.classNm,
        themeColor: _avatarColors[0],
        studentPicLink: singleChat.studentPicLink,
        showBackButton: false,
        onMessagesRead: () {
          if (!mounted) return;
          if (singleChat.unreadCount > 0) {
            setState(() {
              singleChat.unreadCount = 0;
            });
            widget.onUnreadChanged?.call(0);
          }
        },
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => FocusScope.of(context).unfocus(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return RefreshIndicator(
            onRefresh: () => _fetchParentChats(isAutoRefresh: false),
            color: const Color(0xFF7C69FF),
            backgroundColor: Colors.white,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight,
                  minWidth: constraints.maxWidth,
                ),
                child: Padding(
                  padding:
                  EdgeInsets.symmetric(horizontal: 20.w, vertical: 12.h),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '聯絡互動',
                        style: TextStyle(
                          fontSize: 22.sp,
                          fontWeight: FontWeight.w900,
                          color: const Color(0xFF1E1E1E),
                        ),
                      ),
                      SizedBox(height: 20.h),

                      if (_chats.isEmpty)
                        Padding(
                          padding: EdgeInsets.symmetric(vertical: 40.h),
                          child: Center(
                            child: Text(
                              '目前無任何對話訊息',
                              style: TextStyle(
                                fontSize: 14.sp,
                                color: const Color(0xFF9E9E9E),
                              ),
                            ),
                          ),
                        )
                      else
                        ...List.generate(_chats.length, (index) {
                          final chat = _chats[index];
                          final avatarColor =
                          _avatarColors[index % _avatarColors.length];
                          final initialLetter = chat.studentNm.isNotEmpty
                              ? chat.studentNm.substring(0, 1)
                              : '學';

                          return Padding(
                            padding: EdgeInsets.only(bottom: 12.h),
                            child: GestureDetector(
                              onTap: () => _openChatRoom(chat, avatarColor),
                              child: _buildChatCard(
                                letter: initialLetter,
                                avatarBgColor: avatarColor,
                                studentPicLink: chat.studentPicLink,
                                title: '${chat.studentNm} 群組',
                                tag: chat.classNm.isNotEmpty
                                    ? chat.classNm
                                    : null,
                                message: chat.lastMessage.isNotEmpty
                                    ? chat.lastMessage
                                    : '尚無對話記錄',
                                time: _formatTime(chat.lastMessageAt),
                                badgeCount: chat.unreadCount,
                                isHighlight: chat.unreadCount > 0,
                                isMessageBold: chat.unreadCount > 0,
                              ),
                            ),
                          );
                        }),

                      SizedBox(height: 20.h),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// 學生頭像：有圖顯示圓框大頭照；無圖、載入中或失敗皆顯示圓框預設樣式
  Widget _buildAvatar({
    required String letter,
    required Color avatarBgColor,
    String? studentPicLink,
  }) {
    Widget buildDefaultAvatar() {
      return Container(
        width: 48.w,
        height: 48.w,
        decoration: BoxDecoration(
          color: avatarBgColor,
          shape: BoxShape.circle,
          border: Border.all(
            color: const Color(0xFFE5E7EB),
            width: 1.5,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          letter,
          style: TextStyle(
            fontSize: 20.sp,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
      );
    }

    final imageUrl = _resolveImageUrl(studentPicLink);
    if (imageUrl == null) {
      return buildDefaultAvatar();
    }

    return SizedBox(
      width: 48.w,
      height: 48.w,
      child: Image.network(
        imageUrl,
        width: 48.w,
        height: 48.w,
        fit: BoxFit.cover,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded || frame != null) {
            return Container(
              width: 48.w,
              height: 48.w,
              foregroundDecoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: const Color(0xFFE5E7EB),
                  width: 1.5,
                ),
              ),
              child: ClipOval(child: child),
            );
          }
          return buildDefaultAvatar();
        },
        errorBuilder: (context, error, stackTrace) {
          return buildDefaultAvatar();
        },
      ),
    );
  }

  Widget _buildChatCard({
    required String letter,
    required Color avatarBgColor,
    String? studentPicLink,
    required String title,
    required String message,
    required String time,
    String? tag,
    int badgeCount = 0,
    bool isHighlight = false,
    bool isMessageBold = false,
  }) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(14.w),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18.r),
        border: isHighlight
            ? Border.all(color: const Color(0xFFB5EDF7), width: 1.5)
            : null,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              _buildAvatar(
                letter: letter,
                avatarBgColor: avatarBgColor,
                studentPicLink: studentPicLink,
              ),
              if (badgeCount > 0)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    padding: EdgeInsets.all(3.r),
                    decoration: const BoxDecoration(
                      color: Color(0xFFFF4D4F),
                      shape: BoxShape.circle,
                    ),
                    constraints: BoxConstraints(
                      minWidth: 16.w,
                      minHeight: 16.w,
                    ),
                    child: Text(
                      badgeCount.toString(),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.sp,
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          SizedBox(width: 14.w),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 15.sp,
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF1E1E1E),
                      ),
                    ),
                    if (tag != null) ...[
                      SizedBox(width: 6.w),
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6.w,
                          vertical: 2.h,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2F8FC),
                          borderRadius: BorderRadius.circular(6.r),
                        ),
                        child: Text(
                          tag,
                          style: TextStyle(
                            fontSize: 10.sp,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF00B7D4),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                SizedBox(height: 6.h),
                Text(
                  message,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.sp,
                    fontWeight:
                    isMessageBold ? FontWeight.bold : FontWeight.w400,
                    color: isMessageBold
                        ? const Color(0xFF2C3E50)
                        : const Color(0xFF8B95A5),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(width: 10.w),
          Text(
            time,
            style: TextStyle(
              fontSize: 11.sp,
              color: const Color(0xFF9E9E9E),
            ),
          ),
        ],
      ),
    );
  }
}
