import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../api_config.dart';
import '../auth_service.dart';

class ReviewModel {
  final String? id;
  final String kostId;
  final String kostName;
  final String userName;
  final double rating;
  final String comment;
  final List<String> tags;
  final String date;
  final String? kostImage;
  final String? leaseDate;

  const ReviewModel({
    this.id,
    required this.kostId,
    required this.kostName,
    required this.userName,
    required this.rating,
    required this.comment,
    this.tags = const [],
    required this.date,
    this.kostImage,
    this.leaseDate,
  });

  String get initials {
    final parts = userName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return 'U';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return (parts[0][0] + parts[1][0]).toUpperCase();
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'kost_id': kostId,
        'kost_name': kostName,
        'user_name': userName,
        'rating': rating,
        'comment': comment,
        'tags': tags,
        'date': date,
        'kost_image': kostImage,
        'lease_date': leaseDate,
      };

  factory ReviewModel.fromMap(Map<String, dynamic> map) {
    final rawTags = map['tags'];
    List<String> parsedTags = [];
    if (rawTags is List) {
      parsedTags = rawTags
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    } else if (rawTags is String && rawTags.trim().isNotEmpty) {
      parsedTags = rawTags
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    final rawUser = map['user'];
    String userName = (map['user_name'] ??
            (rawUser is Map ? rawUser['name'] : null) ??
            'Penghuni')
        .toString();

    final rawKost = map['kost'];
    String kostName = (map['kost_name'] ??
            map['title'] ??
            (rawKost is Map ? rawKost['name'] : null) ??
            'Kos')
        .toString();

    final rawDate = (map['date'] ??
            map['review_date'] ??
            map['created_at'] ??
            '')
        .toString();

    return ReviewModel(
      id: map['id']?.toString(),
      kostId: (map['kost_id'] ??
              (rawKost is Map ? rawKost['id'] : null) ??
              '')
          .toString(),
      kostName: kostName,
      userName: userName,
      rating: double.tryParse(map['rating']?.toString() ?? '0') ?? 0.0,
      comment: (map['comment'] ?? map['komentar'] ?? '').toString(),
      tags: parsedTags,
      date: rawDate,
      kostImage: (map['kost_image'] ??
              map['image'] ??
              (rawKost is Map ? rawKost['image_url'] : null))
          ?.toString(),
      leaseDate: (map['lease_date'] ?? map['date'])?.toString(),
    );
  }
}

class ReviewService {
  ReviewService._();

  static const String _kLocalReviewsKey = 'local_synced_reviews_v1';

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

  static Future<List<ReviewModel>> _readLocalReviews() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kLocalReviewsKey);
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => ReviewModel.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveLocalReview(ReviewModel review) async {
    try {
      final list = await _readLocalReviews();
      final idx = list.indexWhere((r) {
        if (review.id != null &&
            review.id!.isNotEmpty &&
            r.id == review.id) {
          return true;
        }
        return r.kostId.isNotEmpty &&
            r.kostId == review.kostId &&
            r.userName == review.userName;
      });
      if (idx != -1) {
        list[idx] = review;
      } else {
        list.insert(0, review);
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _kLocalReviewsKey,
        jsonEncode(list.map((e) => e.toMap()).toList()),
      );
    } catch (_) {}
  }

  static String formatToday() {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final now = DateTime.now();
    return '${now.day} ${months[now.month - 1]} ${now.year}';
  }

  static String _normalizeKostName(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'\bkost\b'), 'kos')
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  /// Mengambil daftar ulasan untuk satu kost (`GET /api/kosts/{id}/reviews`).
  /// Fallback/gabung dengan cache lokal jika server offline atau timeout.
  static Future<List<ReviewModel>> getKostReviews(
    String kostId, {
    String? kostName,
  }) async {
    List<ReviewModel> remote = [];
    if (kostId.isNotEmpty) {
      final url = Uri.parse('${ApiConfig.baseUrl}/kosts/$kostId/reviews');
      try {
        final response = await http
            .get(url, headers: _headers())
            .timeout(const Duration(seconds: 6));
        debugPrint(
          '[ReviewService] GET $url -> ${response.statusCode}: ${response.body}',
        );
        if (response.statusCode == 200) {
          final decoded = jsonDecode(response.body);
          final List rawList = decoded is List
              ? decoded
              : (decoded['reviews'] as List? ??
                  decoded['data'] as List? ??
                  []);
          remote = rawList
              .map((e) =>
                  ReviewModel.fromMap(Map<String, dynamic>.from(e as Map)))
              .toList();
        }
      } catch (e) {
        debugPrint('[ReviewService] GET $url error: $e');
      }
    }

    if (remote.isNotEmpty) {
      return remote;
    }

    final local = await _readLocalReviews();
    final normalizedTarget = _normalizeKostName(kostName ?? '');
    return local.where((r) {
      if (kostId.isNotEmpty && r.kostId.isNotEmpty && r.kostId == kostId) {
        return true;
      }
      if (normalizedTarget.isNotEmpty &&
          _normalizeKostName(r.kostName) == normalizedTarget) {
        return true;
      }
      return false;
    }).toList();
  }

  /// Mengambil daftar ulasan milik user (`GET /api/reviews/my`).
  /// Fallback ke cache lokal jika server offline atau timeout.
  static Future<List<ReviewModel>> getMyReviews() async {
    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/reviews/my'),
            headers: _headers(),
          )
          .timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final List rawList =
            decoded is List ? decoded : (decoded['data'] as List? ?? []);
        return rawList
            .map((e) =>
                ReviewModel.fromMap(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {}

    return _readLocalReviews();
  }

  /// Mengirim ulasan baru (`POST /api/reviews`) atau memperbarui ulasan
  /// (`PUT /api/reviews/{id}`), dan selalu menyimpannya ke cache lokal.
  static Future<ReviewModel> submitOrUpdateReview({
    String? reviewId,
    required String kostId,
    required String kostName,
    required int rating,
    required String comment,
    List<String> tags = const [],
    String? kostImage,
    String? leaseDate,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    final userName = (user?.displayName?.trim().isNotEmpty == true)
        ? user!.displayName!.trim()
        : (user?.email?.split('@').first ?? 'Penghuni');

    String? savedId = reviewId;
    final dateText = 'Diulas ${formatToday()}';

    final body = jsonEncode({
      'kost_id': int.tryParse(kostId) ?? kostId,
      'rating': rating,
      'komentar': comment,
      'tags': tags,
    });

    try {
      final isUpdate = reviewId != null && reviewId.isNotEmpty;
      final url = isUpdate
          ? Uri.parse('${ApiConfig.baseUrl}/reviews/$reviewId')
          : Uri.parse('${ApiConfig.baseUrl}/reviews');
      final response = isUpdate
          ? await http
              .put(url, headers: _headers(), body: body)
              .timeout(const Duration(seconds: 6))
          : await http
              .post(url, headers: _headers(), body: body)
              .timeout(const Duration(seconds: 6));

      debugPrint(
        '[ReviewService] ${isUpdate ? 'PUT' : 'POST'} $url -> ${response.statusCode}: ${response.body}',
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        final data = decoded is Map ? (decoded['data'] ?? decoded) : null;
        if (data is Map && data['id'] != null) {
          savedId = data['id'].toString();
        }
      }
    } catch (e) {
      debugPrint('[ReviewService] submitOrUpdateReview error: $e');
      // Tetap simpan ke cache lokal jika server offline/timeout
    }

    final model = ReviewModel(
      id: savedId,
      kostId: kostId,
      kostName: kostName,
      userName: userName,
      rating: rating.toDouble(),
      comment: comment,
      tags: tags,
      date: dateText,
      kostImage: kostImage,
      leaseDate: leaseDate,
    );

    await _saveLocalReview(model);
    return model;
  }
}
