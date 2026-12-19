import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import 'firebase_options.dart';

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

  /// Inisialisasi FCM:
  /// - Meminta izin notifikasi
  /// - Mengambil & mencetak FCM Token ke console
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

      _messaging.onTokenRefresh.listen((newToken) {
        debugPrint('FCM TOKEN REFRESHED: $newToken');
      });

      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      FirebaseMessaging.onMessage.listen((RemoteMessage message) {
        debugPrint(
          'FCM Foreground Message: ${message.notification?.title} - '
          '${message.notification?.body}',
        );
      });
    } catch (e) {
      debugPrint('Gagal inisialisasi NotificationService: $e');
    }
  }
}
