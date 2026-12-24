import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'notification_service.dart';

/// Layanan autentikasi menggunakan Firebase Auth + sinkronisasi ke backend Laravel (ayokost-backend).
/// Tetap mengembalikan `null` jika berhasil, atau pesan error (String) jika gagal.
class AuthService {
  AuthService._();

  static final FirebaseAuth _auth = FirebaseAuth.instance;
  static final GoogleSignIn _googleSignIn = GoogleSignIn();

  // Emulator Android pakai 10.0.2.2 | HP Fisik pakai IP Wi-Fi laptop
  static const String baseUrl = ApiConfig.baseUrl;

  // Menyimpan role user dan Sanctum token yang sedang login
  static String currentRole = 'klien';
  static String? authToken;

  // Key SharedPreferences untuk sesi persisten
  static const String _keyAuthToken = 'auth_token';
  static const String _keyAuthRole = 'auth_role';
  static const String _keyIsLoggedIn = 'auth_is_logged_in';
  static const String _keyUserUid = 'auth_user_uid';
  static const String _keyUserName = 'auth_user_name';
  static const String _keyUserEmail = 'auth_user_email';

  /// Memuat token dan role tersimpan dari SharedPreferences ke memori.
  static Future<void> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    authToken = prefs.getString(_keyAuthToken);
    currentRole = prefs.getString(_keyAuthRole) ?? 'klien';
  }

  /// Mengecek apakah masih ada sesi login aktif di Firebase atau SharedPreferences.
  static Future<bool> hasActiveSession() async {
    await restoreSession();
    User? user = _auth.currentUser;
    if (user == null) {
      try {
        user = await _auth
            .authStateChanges()
            .first
            .timeout(const Duration(seconds: 3));
      } catch (_) {
        user = _auth.currentUser;
      }
    }
    final prefs = await SharedPreferences.getInstance();
    final hasLocalToken =
        (prefs.getString(_keyAuthToken)?.isNotEmpty ?? false) ||
            (prefs.getBool(_keyIsLoggedIn) ?? false);
    return user != null || hasLocalToken;
  }

  // Status sinkronisasi backend Laravel terakhir
  static bool isBackendSynced = false;
  static String? lastSyncWarning;

  /// Mencoba ulang sinkronisasi akun Firebase yang sedang login ke backend Laravel.
  /// Mengembalikan `null` jika berhasil, atau pesan error jika masih gagal.
  static Future<String?> retrySyncToBackend({String role = 'klien'}) async {
    final user = _auth.currentUser;
    if (user == null) return 'Pengguna belum login.';
    return _syncToBackend(user, role: role);
  }

  /// Sinkronisasi akun Firebase ke backend Laravel (`/api/auth/firebase-sync`)
  static Future<String?> _syncToBackend(
    User user, {
    String role = 'klien',
    String? customName,
    String? phone,
    String? address,
    String? gender,
  }) async {
    final sw = Stopwatch()..start();
    final url = Uri.parse('$baseUrl/auth/firebase-sync');
    try {
      String? fcmToken;
      try {
        fcmToken = await FirebaseMessaging.instance.getToken();
      } catch (_) {
        fcmToken = '';
      }

      debugPrint(
        '[AuthSync] POST $url (timeout: ${ApiConfig.timeout.inSeconds}s)',
      );

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'firebase_uid': user.uid,
              'name': customName ??
                  user.displayName ??
                  user.email?.split('@')[0] ??
                  'User',
              'email': user.email ?? '',
              'role': role,
              'fcm_token': fcmToken ?? '',
              if (phone != null) 'phone': phone,
              if (address != null) 'address': address,
              if (gender != null) 'gender': gender,
            }),
          )
          .timeout(ApiConfig.timeout);

      sw.stop();
      debugPrint(
        '[AuthSync] statusCode=${response.statusCode} duration=${sw.elapsedMilliseconds}ms',
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['status'] == true) {
          final payload = data['data'] as Map<String, dynamic>?;
          final userMap = payload?['user'] as Map<String, dynamic>?;
          authToken = payload?['token']?.toString();
          currentRole = userMap?['role']?.toString() ??
              data['role']?.toString() ??
              role;
          isBackendSynced = true;
          lastSyncWarning = null;

          // Simpan token API Laravel dan info user penting ke SharedPreferences
          final prefs = await SharedPreferences.getInstance();
          if (authToken != null && authToken!.isNotEmpty) {
            await prefs.setString(_keyAuthToken, authToken!);
          }
          await prefs.setString(_keyAuthRole, currentRole);
          await prefs.setBool(_keyIsLoggedIn, true);
          await prefs.setString(_keyUserUid, user.uid);
          await prefs.setString(
            _keyUserName,
            (customName ??
                    userMap?['name']?.toString() ??
                    user.displayName ??
                    user.email?.split('@')[0] ??
                    'User'),
          );
          await prefs.setString(_keyUserEmail, user.email ?? '');

          // Kirim FCM token ke endpoint /auth/fcm-token dengan Bearer token Laravel
          unawaited(
            NotificationService.syncFcmTokenToBackend(token: fcmToken),
          );

          return null; // berhasil
        }
        isBackendSynced = false;
        final msg = data['message']?.toString() ?? 'Gagal sinkron ke database';
        lastSyncWarning = msg;
        return msg;
      }
      isBackendSynced = false;
      final msg = 'Server error (HTTP ${response.statusCode})';
      lastSyncWarning = msg;
      return msg;
    } on TimeoutException catch (e) {
      sw.stop();
      debugPrint(
        '[AuthSync] TIMEOUT after ${sw.elapsedMilliseconds}ms: $e',
      );
      isBackendSynced = false;
      lastSyncWarning =
          'Sinkronisasi ke server timeout (${ApiConfig.timeout.inSeconds}d).';
      return lastSyncWarning;
    } catch (e) {
      sw.stop();
      debugPrint(
        '[AuthSync] ERROR after ${sw.elapsedMilliseconds}ms: $e',
      );
      isBackendSynced = false;
      lastSyncWarning = 'Tidak dapat terhubung ke server Laravel: $e';
      return lastSyncWarning;
    }
  }

  /// Login dengan Email & Password.
  /// Mengembalikan `null` jika berhasil, atau pesan error jika gagal.
  static Future<String?> login(String email, String password) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );
      await _syncToBackend(cred.user!);
      // Firebase Auth sudah berhasil; jika sync Laravel gagal/timeout,
      // simpan di lastSyncWarning agar UI bisa memberi opsi coba ulang
      // tanpa memblokir alur masuk total.
      return null;
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          return 'Akun tidak ditemukan';
        case 'wrong-password':
        case 'invalid-credential':
          return 'Email atau sandi salah';
        case 'invalid-email':
          return 'Format email tidak valid';
        default:
          return e.message ?? 'Login gagal';
      }
    } catch (e) {
      return 'Terjadi kesalahan: $e';
    }
  }

  /// Register dengan Nama, Email & Password (serta biodata opsional).
  /// Mengembalikan `null` jika berhasil, atau pesan error jika gagal.
  static Future<String?> register({
    required String name,
    required String email,
    required String password,
    String role = 'klien',
    String? phone,
    String? address,
    String? gender,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password.trim(),
      );
      final user = cred.user!;
      await user.updateDisplayName(name.trim());

      // Simpan biodata tambahan secara lokal per UID agar langsung sinkron
      final prefs = await SharedPreferences.getInstance();
      if (phone != null && phone.trim().isNotEmpty) {
        await prefs.setString('profile_phone_${user.uid}', phone.trim());
      }
      if (address != null && address.trim().isNotEmpty) {
        await prefs.setString('profile_address_${user.uid}', address.trim());
      }
      if (gender != null && gender.trim().isNotEmpty) {
        await prefs.setString('profile_gender_${user.uid}', gender.trim());
      }

      return await _syncToBackend(
        user,
        role: role,
        customName: name.trim(),
        phone: phone?.trim(),
        address: address?.trim(),
        gender: gender?.trim(),
      );
    } on FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'email-already-in-use':
          return 'Email sudah terdaftar';
        case 'weak-password':
          return 'Sandi terlalu lemah (minimal 6 karakter)';
        case 'invalid-email':
          return 'Format email tidak valid';
        default:
          return e.message ?? 'Pendaftaran gagal';
      }
    } catch (e) {
      return 'Terjadi kesalahan: $e';
    }
  }

  /// Alias `signInWithGoogle()` untuk login / daftar menggunakan Akun Google.
  static Future<String?> signInWithGoogle({String role = 'klien'}) {
    return loginWithGoogle(role: role);
  }

  /// Login / Daftar menggunakan Akun Google.
  /// Mengembalikan `null` jika berhasil, atau pesan error jika gagal/batal.
  static Future<String?> loginWithGoogle({String role = 'klien'}) async {
    try {
      final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
      if (googleUser == null) return 'Login Google dibatalkan';

      final GoogleSignInAuthentication googleAuth =
          await googleUser.authentication;
      final OAuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final cred = await _auth.signInWithCredential(credential);
      await _syncToBackend(cred.user!, role: role);
      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'Login Google gagal';
    } catch (e) {
      return 'Terjadi kesalahan Google Sign-In: $e';
    }
  }

  /// Logout bersih: backend Laravel, SharedPreferences, Google, dan Firebase.
  /// Hanya dipanggil secara eksplisit dari tombol Logout di halaman Profil.
  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    final token = authToken ?? prefs.getString(_keyAuthToken);

    // 1. Kirim POST /api/auth/logout ke Laravel jika token masih ada
    if (token != null && token.isNotEmpty) {
      try {
        await http
            .post(
              Uri.parse('$baseUrl/auth/logout'),
              headers: {
                'Accept': 'application/json',
                'Authorization': 'Bearer $token',
              },
            )
            .timeout(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('[AuthLogout] Gagal memanggil /api/auth/logout: $e');
      }
    }

    // 2. Hapus data sesi di SharedPreferences & memori
    await prefs.remove(_keyAuthToken);
    await prefs.remove(_keyAuthRole);
    await prefs.remove(_keyIsLoggedIn);
    await prefs.remove(_keyUserUid);
    await prefs.remove(_keyUserName);
    await prefs.remove(_keyUserEmail);
    authToken = null;
    currentRole = 'klien';
    isBackendSynced = false;
    lastSyncWarning = null;

    // 3. Sign out & disconnect Google agar user bisa pilih akun lagi
    try {
      await _googleSignIn.signOut();
      await _googleSignIn.disconnect();
    } catch (_) {}

    // 4. Sign out dari Firebase
    await _auth.signOut();
  }
}
