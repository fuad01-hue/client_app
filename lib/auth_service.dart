import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';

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

  /// Sinkronisasi akun Firebase ke backend Laravel (`/api/auth/firebase-sync`)
  static Future<String?> _syncToBackend(
    User user, {
    String role = 'klien',
    String? customName,
    String? phone,
    String? address,
    String? gender,
  }) async {
    try {
      String? fcmToken;
      try {
        fcmToken = await FirebaseMessaging.instance.getToken();
      } catch (_) {
        fcmToken = '';
      }

      final response = await http
          .post(
            Uri.parse('$baseUrl/auth/firebase-sync'),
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
          .timeout(const Duration(seconds: 5));

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        if (data['status'] == true) {
          final payload = data['data'] as Map<String, dynamic>?;
          final userMap = payload?['user'] as Map<String, dynamic>?;
          authToken = payload?['token']?.toString();
          currentRole = userMap?['role']?.toString() ??
              data['role']?.toString() ??
              role;
          return null; // berhasil
        }
        return data['message']?.toString() ?? 'Gagal sinkron ke database';
      }
      return 'Server error (HTTP ${response.statusCode})';
    } catch (e) {
      return 'Tidak dapat terhubung ke server Laravel: $e';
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
      return await _syncToBackend(cred.user!);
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
      return await _syncToBackend(cred.user!, role: role);
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'Login Google gagal';
    } catch (e) {
      return 'Terjadi kesalahan Google Sign-In: $e';
    }
  }

  /// Logout dari Firebase dan Google.
  static Future<void> logout() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }
}
