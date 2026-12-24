import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_config.dart';
import 'auth_service.dart';
import 'firebase_options.dart';

/// Model notifikasi gabungan (Firestore Chat + Backend Laravel).
class AppNotification {
  final String id;
  final String title;
  final String desc;
  final DateTime timestamp;
  final String category; // 'Booking', 'Pesan', 'Lainnya'
  final bool isUnread;
  final String? chatRoomId;
  final String? kostId;
  final String? kostName;
  final String? ownerId;

  const AppNotification({
    required this.id,
    required this.title,
    required this.desc,
    required this.timestamp,
    required this.category,
    required this.isUnread,
    this.chatRoomId,
    this.kostId,
    this.kostName,
    this.ownerId,
  });

  AppNotification copyWith({bool? isUnread}) {
    return AppNotification(
      id: id,
      title: title,
      desc: desc,
      timestamp: timestamp,
      category: category,
      isUnread: isUnread ?? this.isUnread,
      chatRoomId: chatRoomId,
      kostId: kostId,
      kostName: kostName,
      ownerId: ownerId,
    );
  }
}

/// Handler notifikasi saat aplikasi di background / tertutup.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint(
    'FCM Background Message: ${message.notification?.title ?? message.data}',
  );
}

/// Layanan Push Notification menggunakan Firebase Cloud Messaging (FCM).
class NotificationService {
  NotificationService._();

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;

  /// Key global untuk menampilkan banner notifikasi foreground dari mana saja.
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  static final ValueNotifier<List<AppNotification>> notificationsNotifier =
      ValueNotifier<List<AppNotification>>([]);
  static final ValueNotifier<int> unreadCountNotifier = ValueNotifier<int>(0);

  static StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _roomsSub;
  static final Map<String, StreamSubscription<QuerySnapshot<Map<String, dynamic>>>>
      _msgSubs = {};
  static final Map<String, AppNotification> _chatNotifs = {};
  static List<AppNotification> _backendNotifs = [];
  static Set<String> _readIds = {};
  static String? _listeningUid;

  /// Mulai mendengarkan notifikasi real-time (Firestore chat + backend Laravel).
  static Future<void> startListening() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      stopListening();
      return;
    }

    if (_listeningUid == user.uid && _roomsSub != null) {
      return;
    }

    stopListening();
    _listeningUid = user.uid;

    await _loadReadIds(user.uid);
    _listenChatRooms(user.uid);
    unawaited(refreshBackendNotifications());
  }

  /// Hentikan listener Firestore (misalnya saat logout).
  static void stopListening() {
    _roomsSub?.cancel();
    _roomsSub = null;
    for (final sub in _msgSubs.values) {
      sub.cancel();
    }
    _msgSubs.clear();
    _chatNotifs.clear();
    _backendNotifs = [];
    _listeningUid = null;
    notificationsNotifier.value = [];
    unreadCountNotifier.value = 0;
  }

  static Future<void> _loadReadIds(String uid) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList('read_notif_ids_$uid') ?? [];
      _readIds = saved.toSet();
    } catch (_) {
      _readIds = {};
    }
  }

  static Future<void> _saveReadIds() async {
    final uid = _listeningUid;
    if (uid == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList('read_notif_ids_$uid', _readIds.toList());
    } catch (_) {
      // Abaikan jika gagal simpan lokal
    }
  }

  static void _listenChatRooms(String uid) {
    _roomsSub = FirebaseFirestore.instance
        .collection('chats')
        .where('participants', arrayContains: uid)
        .snapshots()
        .listen((roomSnapshot) {
      final activeRoomIds = <String>{};

      for (final roomDoc in roomSnapshot.docs) {
        final roomId = roomDoc.id;
        activeRoomIds.add(roomId);
        final roomData = roomDoc.data();
        final kostId = (roomData['kostId'] ?? '').toString();
        final kostName = (roomData['kostName'] ?? 'Kost').toString();
        final participants = (roomData['participants'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            [];
        final ownerId = participants.firstWhere(
          (id) => id != uid,
          orElse: () => '',
        );

        _msgSubs[roomId]?.cancel();
        _msgSubs[roomId] = roomDoc.reference
            .collection('messages')
            .orderBy('timestamp', descending: true)
            .limit(1)
            .snapshots()
            .listen((msgSnapshot) {
          if (msgSnapshot.docs.isEmpty) return;
          final msgDoc = msgSnapshot.docs.first;
          final msg = msgDoc.data();
          final senderId = (msg['senderId'] ?? '').toString();

          // Abaikan pesan dari diri sendiri
          if (senderId == uid) {
            _chatNotifs.remove(roomId);
            _emitCombined();
            return;
          }

          final senderName = (msg['senderName'] ?? kostName).toString();
          final text = (msg['text'] ?? 'Pesan baru').toString();
          final ts = msg['timestamp'];
          final dateTime = ts is Timestamp
              ? ts.toDate().toLocal()
              : DateTime.now();

          final notifId = 'chat_${roomId}_${msgDoc.id}';
          _chatNotifs[roomId] = AppNotification(
            id: notifId,
            title: '$senderName mengirim pesan',
            desc: '"$text"',
            timestamp: dateTime,
            category: 'Pesan',
            isUnread: !_readIds.contains(notifId),
            chatRoomId: roomId,
            kostId: kostId,
            kostName: kostName,
            ownerId: ownerId.isEmpty ? null : ownerId,
          );
          _emitCombined();
        }, onError: (e) {
          debugPrint('[NotificationService] msg stream error ($roomId): $e');
        });
      }

      // Bersihkan listener room yang sudah tidak ada
      final removed =
          _msgSubs.keys.where((id) => !activeRoomIds.contains(id)).toList();
      for (final id in removed) {
        _msgSubs[id]?.cancel();
        _msgSubs.remove(id);
        _chatNotifs.remove(id);
      }
      _emitCombined();
    }, onError: (e) {
      debugPrint('[NotificationService] chat rooms stream error: $e');
    });
  }

  /// Ambil notifikasi Booking/Pembayaran/Info dari backend Laravel.
  /// Aman jika endpoint belum tersedia (tidak crash / tidak mengosongkan notif chat).
  static Future<void> refreshBackendNotifications() async {
    try {
      final headers = <String, String>{
        'Accept': 'application/json',
        if (AuthService.authToken != null &&
            AuthService.authToken!.isNotEmpty)
          'Authorization': 'Bearer ${AuthService.authToken}',
      };

      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/notifications'),
            headers: headers,
          )
          .timeout(ApiConfig.timeout);

      if (response.statusCode != 200) {
        debugPrint(
          '[NotificationService] backend /notifications HTTP ${response.statusCode}',
        );
        return;
      }

      final decoded = jsonDecode(response.body);
      final List rawList =
          decoded is List ? decoded : (decoded['data'] as List? ?? []);

      final parsed = <AppNotification>[];
      for (final raw in rawList) {
        if (raw is! Map) continue;
        final map = Map<String, dynamic>.from(raw);
        final id = 'api_${map['id'] ?? map['title'] ?? parsed.length}';
        final title = (map['title'] ?? 'Informasi').toString();
        final desc = (map['message'] ?? map['desc'] ?? map['body'] ?? '')
            .toString();
        final rawCat = (map['category'] ?? map['type'] ?? 'Lainnya')
            .toString()
            .toLowerCase();
        String category = 'Lainnya';
        if (rawCat.contains('book') ||
            rawCat.contains('bayar') ||
            rawCat.contains('pay')) {
          category = 'Booking';
        } else if (rawCat.contains('pesan') || rawCat.contains('chat')) {
          category = 'Pesan';
        }

        final createdAtStr = map['created_at']?.toString();
        final dt = (createdAtStr != null && createdAtStr.isNotEmpty)
            ? (DateTime.tryParse(createdAtStr)?.toLocal() ?? DateTime.now())
            : DateTime.now();

        final serverUnread = map['is_read'] == false ||
            map['is_read'] == 0 ||
            map['read_at'] == null;

        parsed.add(
          AppNotification(
            id: id,
            title: title,
            desc: desc,
            timestamp: dt,
            category: category,
            isUnread: serverUnread && !_readIds.contains(id),
          ),
        );
      }

      _backendNotifs = parsed;
      _emitCombined();
    } catch (e) {
      debugPrint('[NotificationService] backend /notifications skipped: $e');
    }
  }

  static void _emitCombined() {
    final combined = <AppNotification>[
      ..._chatNotifs.values.map(
        (n) => n.copyWith(isUnread: !_readIds.contains(n.id)),
      ),
      ..._backendNotifs.map(
        (n) => n.copyWith(isUnread: n.isUnread && !_readIds.contains(n.id)),
      ),
    ];

    combined.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    notificationsNotifier.value = combined;
    unreadCountNotifier.value = combined.where((n) => n.isUnread).length;
  }

  /// Tandai satu notifikasi sebagai sudah dibaca.
  static Future<void> markAsRead(String id) async {
    if (_readIds.add(id)) {
      _emitCombined();
      await _saveReadIds();
    }
  }

  /// Tandai semua notifikasi (atau hanya kategori aktif) sebagai sudah dibaca.
  static Future<void> markAllAsRead({String category = 'Semua'}) async {
    bool changed = false;
    for (final n in notificationsNotifier.value) {
      if (category == 'Semua' || n.category == category) {
        if (_readIds.add(n.id)) {
          changed = true;
        }
      }
    }
    if (changed) {
      _emitCombined();
      await _saveReadIds();
    }
  }

  /// Format waktu relatif singkat dalam Bahasa Indonesia.
  static String formatRelativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit yang lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam yang lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari yang lalu';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  /// Kelompok periode ('Hari ini' atau 'Minggu ini').
  static String periodLabel(DateTime dt) {
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return 'Hari ini';
    }
    return 'Minggu ini';
  }

  /// Kirim token FCM ke backend Laravel (`POST /api/auth/fcm-token`) dengan Bearer token.
  static Future<void> syncFcmTokenToBackend({String? token}) async {
    try {
      if (AuthService.authToken == null || AuthService.authToken!.isEmpty) {
        await AuthService.restoreSession();
      }
      final bearerToken = AuthService.authToken;
      if (bearerToken == null || bearerToken.isEmpty) {
        return;
      }

      final fcmToken = token ?? await _messaging.getToken();
      if (fcmToken == null || fcmToken.isEmpty) {
        return;
      }

      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/auth/fcm-token'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              'Authorization': 'Bearer $bearerToken',
            },
            body: jsonEncode({'fcm_token': fcmToken}),
          )
          .timeout(ApiConfig.timeout);

      debugPrint(
        '[NotificationService] POST /auth/fcm-token HTTP ${response.statusCode}',
      );
    } catch (e) {
      debugPrint('[NotificationService] Gagal kirim FCM token ke backend: $e');
    }
  }

  /// Menampilkan banner notifikasi saat aplikasi berada di foreground.
  static void _showForegroundBanner(RemoteMessage message) {
    final title = message.notification?.title ??
        message.data['title']?.toString() ??
        'Notifikasi Baru';
    final body = message.notification?.body ??
        message.data['body']?.toString() ??
        message.data['message']?.toString() ??
        '';

    final messenger = scaffoldMessengerKey.currentState;
    if (messenger == null) return;

    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: Colors.white,
        elevation: 8,
        duration: const Duration(seconds: 4),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0x26157CFD)),
        ),
        content: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(
                Icons.notifications_active,
                color: Color(0xFF157CFD),
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.black87,
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                    ),
                  ),
                  if (body.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.black54,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Inisialisasi FCM:
  /// - Meminta izin notifikasi
  /// - Mengambil & mencetak FCM Token ke console
  /// - Mengirim FCM Token ke backend Laravel jika user sudah login
  /// - Menangani notifikasi foreground & background
  static Future<void> init() async {
    try {
      final settings = await _messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      debugPrint('FCM Permission status: ${settings.authorizationStatus}');

      final token = await _messaging.getToken();
      debugPrint('FCM TOKEN: $token');

      if (token != null && token.isNotEmpty) {
        unawaited(syncFcmTokenToBackend(token: token));
      }

      _messaging.onTokenRefresh.listen((newToken) {
        debugPrint('FCM TOKEN REFRESHED: $newToken');
        unawaited(syncFcmTokenToBackend(token: newToken));
      });

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint(
          'FCM Foreground Message: ${message.notification?.title} - '
          '${message.notification?.body}',
        );
        _showForegroundBanner(message);
        unawaited(refreshBackendNotifications());
      });
    } catch (e) {
      debugPrint('Gagal inisialisasi NotificationService: $e');
    }
  }
}
