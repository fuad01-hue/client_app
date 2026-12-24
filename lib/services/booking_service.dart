import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';
import '../auth_service.dart';

class BookingModel {
  final String id;
  final String kostId;
  final String kostName;
  final String kostImage;
  final String kostAddress;
  final String checkInDate;
  final String duration;
  final int totalPrice;
  final String status; // 'Menunggu Bayar', 'Lunas', 'Selesai', 'Dibatalkan'
  final String? paymentDue;
  final String? paymentMethod;
  final String? invoiceNumber;
  final Map<String, dynamic>? rawKost;

  const BookingModel({
    required this.id,
    required this.kostId,
    required this.kostName,
    required this.kostImage,
    required this.kostAddress,
    required this.checkInDate,
    required this.duration,
    required this.totalPrice,
    required this.status,
    this.paymentDue,
    this.paymentMethod,
    this.invoiceNumber,
    this.rawKost,
  });

  BookingModel copyWith({
    String? status,
    String? paymentMethod,
    String? invoiceNumber,
  }) {
    return BookingModel(
      id: id,
      kostId: kostId,
      kostName: kostName,
      kostImage: kostImage,
      kostAddress: kostAddress,
      checkInDate: checkInDate,
      duration: duration,
      totalPrice: totalPrice,
      status: status ?? this.status,
      paymentDue: paymentDue,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      rawKost: rawKost,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'kost_id': kostId,
        'kost_name': kostName,
        'kost_image': kostImage,
        'kost_address': kostAddress,
        'check_in_date': checkInDate,
        'duration': duration,
        'total_price': totalPrice,
        'status': status,
        'payment_due': paymentDue,
        'payment_method': paymentMethod,
        'invoice_number': invoiceNumber,
        'kost': rawKost,
      };

  static String normalizeStatus(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.contains('lunas') || s.contains('paid') || s.contains('confirmed')) {
      return 'Lunas';
    }
    if (s.contains('selesai') || s.contains('completed') || s.contains('done')) {
      return 'Selesai';
    }
    if (s.contains('batal') || s.contains('cancel') || s.contains('expired')) {
      return 'Dibatalkan';
    }
    return 'Menunggu Bayar';
  }

  factory BookingModel.fromMap(Map<String, dynamic> map) {
    final kost = map['kost'] is Map
        ? Map<String, dynamic>.from(map['kost'] as Map)
        : null;
    final totalRaw = map['total_price'] ??
        map['total'] ??
        map['amount'] ??
        kost?['price_per_month'] ??
        0;
    final totalPrice = totalRaw is num
        ? totalRaw.round()
        : (int.tryParse(totalRaw.toString().replaceAll(RegExp(r'[^0-9]'), '')) ??
            0);

    return BookingModel(
      id: (map['id'] ?? '').toString(),
      kostId: (map['kost_id'] ?? kost?['id'] ?? '').toString(),
      kostName:
          (map['kost_name'] ?? kost?['name'] ?? 'Kos').toString(),
      kostImage: (map['kost_image'] ??
              kost?['image_url'] ??
              kost?['image'] ??
              '')
          .toString(),
      kostAddress: (map['kost_address'] ??
              kost?['address'] ??
              kost?['city'] ??
              kost?['location'] ??
              '')
          .toString(),
      checkInDate: (map['check_in_date'] ??
              map['tanggal_masuk'] ??
              map['start_date'] ??
              '')
          .toString(),
      duration: (map['duration'] ?? map['durasi'] ?? '1 Bulan').toString(),
      totalPrice: totalPrice,
      status: normalizeStatus((map['status'] ?? 'Menunggu Bayar').toString()),
      paymentDue: (map['payment_due'] ?? map['batas_bayar'])?.toString(),
      paymentMethod:
          (map['payment_method'] ?? map['metode_pembayaran'])?.toString(),
      invoiceNumber:
          (map['invoice_number'] ?? map['kode_booking'])?.toString(),
      rawKost: kost,
    );
  }
}

class BookingService {
  BookingService._();

  static const String _kCacheKey = 'local_bookings_cache_v1';

  static final ValueNotifier<List<BookingModel>> bookingsNotifier =
      ValueNotifier<List<BookingModel>>(const []);

  static Map<String, String> _headers() {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    final token = AuthService.authToken;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    return headers;
  }

  static Future<List<BookingModel>> _readCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCacheKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) => BookingModel.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveCache(List<BookingModel> list) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kCacheKey,
        jsonEncode(list.map((e) => e.toMap()).toList()),
      );
    } catch (_) {}
  }

  static Future<List<BookingModel>> getMyBookings() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/bookings');
    try {
      final res = await http
          .get(url, headers: _headers())
          .timeout(const Duration(seconds: 8));
      debugPrint('[BookingService] GET $url -> ${res.statusCode}');
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        final List rawList = decoded is List
            ? decoded
            : (decoded['data'] as List? ?? decoded['bookings'] as List? ?? []);
        final list = rawList
            .whereType<Map>()
            .map((e) => BookingModel.fromMap(Map<String, dynamic>.from(e)))
            .toList();
        bookingsNotifier.value = list;
        await _saveCache(list);
        return list;
      }
      debugPrint('[BookingService] GET $url failed: ${res.body}');
    } catch (e) {
      debugPrint('[BookingService] GET $url error: $e');
    }

    final cached = await _readCache();
    bookingsNotifier.value = cached;
    return cached;
  }

  static Future<BookingModel?> createBooking({
    required String kostId,
    required String kostName,
    required String kostImage,
    required String kostAddress,
    required String checkInDate,
    required String duration,
    required int totalPrice,
    Map<String, dynamic>? rawKost,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/bookings');
    final body = jsonEncode({
      'kost_id': int.tryParse(kostId) ?? kostId,
      'check_in_date': checkInDate,
      'duration': duration,
      'total_price': totalPrice,
    });

    BookingModel? created;
    try {
      final res = await http
          .post(url, headers: _headers(), body: body)
          .timeout(const Duration(seconds: 8));
      debugPrint('[BookingService] POST $url -> ${res.statusCode}');
      if (res.statusCode == 200 || res.statusCode == 201) {
        final decoded = jsonDecode(res.body);
        final data = decoded is Map ? (decoded['data'] ?? decoded) : null;
        if (data is Map) {
          created = BookingModel.fromMap(Map<String, dynamic>.from(data));
        }
      } else {
        debugPrint('[BookingService] POST $url failed: ${res.body}');
      }
    } catch (e) {
      debugPrint('[BookingService] POST $url error: $e');
    }

    created ??= BookingModel(
      id: 'local_${DateTime.now().millisecondsSinceEpoch}',
      kostId: kostId,
      kostName: kostName,
      kostImage: kostImage,
      kostAddress: kostAddress,
      checkInDate: checkInDate,
      duration: duration,
      totalPrice: totalPrice,
      status: 'Menunggu Bayar',
      invoiceNumber: 'INV-${DateTime.now().millisecondsSinceEpoch}',
      rawKost: rawKost,
    );

    final updated = [created, ...bookingsNotifier.value];
    bookingsNotifier.value = updated;
    await _saveCache(updated);
    return created;
  }

  static Future<bool> payBooking({
    required String bookingId,
    required String paymentMethod,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/bookings/$bookingId/pay');
    bool success = false;
    try {
      final res = await http
          .post(
            url,
            headers: _headers(),
            body: jsonEncode({'payment_method': paymentMethod}),
          )
          .timeout(const Duration(seconds: 8));
      debugPrint('[BookingService] POST $url -> ${res.statusCode}');
      if (res.statusCode == 200 || res.statusCode == 201) {
        success = true;
      } else {
        debugPrint('[BookingService] POST $url failed: ${res.body}');
      }
    } catch (e) {
      debugPrint('[BookingService] POST $url error: $e');
    }

    // Update status locally so UI stays responsive even if offline
    final updated = bookingsNotifier.value.map((b) {
      if (b.id == bookingId) {
        return b.copyWith(status: 'Lunas', paymentMethod: paymentMethod);
      }
      return b;
    }).toList();
    bookingsNotifier.value = updated;
    await _saveCache(updated);
    return success || bookingId.startsWith('local_');
  }

  static Future<bool> cancelBooking(String bookingId) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/bookings/$bookingId/cancel');
    bool success = false;
    try {
      final res = await http
          .post(url, headers: _headers())
          .timeout(const Duration(seconds: 8));
      debugPrint('[BookingService] POST $url -> ${res.statusCode}');
      if (res.statusCode == 200 || res.statusCode == 201) {
        success = true;
      } else {
        debugPrint('[BookingService] POST $url failed: ${res.body}');
      }
    } catch (e) {
      debugPrint('[BookingService] POST $url error: $e');
    }

    final updated = bookingsNotifier.value.map((b) {
      if (b.id == bookingId) {
        return b.copyWith(status: 'Dibatalkan');
      }
      return b;
    }).toList();
    bookingsNotifier.value = updated;
    await _saveCache(updated);
    return success || bookingId.startsWith('local_');
  }
}
