import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../api_config.dart';

class ChatService {
  ChatService({FirebaseFirestore? firestore, FirebaseAuth? auth})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  User? get currentUser => _auth.currentUser;

  /// Membuat/mendapatkan ID ruang chat unik berdasarkan kombinasi ID kost dan UID penyewa.
  String getChatRoomId({
    required String kostId,
    required String userId,
  }) {
    final safeKostId = kostId.trim().replaceAll('/', '_');
    final safeUserId = userId.trim().replaceAll('/', '_');
    return '${safeKostId}_$safeUserId';
  }

  /// Menyimpan pesan baru ke `chats/{chatRoomId}/messages` dan memperbarui
  /// metadata dokumen induk `chats/{chatRoomId}`.
  Future<void> sendMessage({
    required String chatRoomId,
    required String kostId,
    required String kostName,
    required String text,
    String? ownerId,
  }) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) return;

    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Pengguna belum login.');
    }

    final senderId = user.uid;
    final senderName = (user.displayName?.trim().isNotEmpty == true)
        ? user.displayName!.trim()
        : (user.email?.split('@').first ?? 'Pengguna');

    final roomRef = _firestore.collection('chats').doc(chatRoomId);
    final messageRef = roomRef.collection('messages').doc();

    final participants = <String>[
      senderId,
      if (ownerId != null && ownerId.trim().isNotEmpty) ownerId.trim(),
    ];

    final batch = _firestore.batch();

    batch.set(messageRef, {
      'senderId': senderId,
      'senderName': senderName,
      'text': trimmedText,
      'timestamp': FieldValue.serverTimestamp(),
    });

    batch.set(
      roomRef,
      {
        'kostId': kostId,
        'kostName': kostName,
        'lastMessage': trimmedText,
        'lastTimestamp': FieldValue.serverTimestamp(),
        'participants': FieldValue.arrayUnion(participants),
        'userName': senderName,
      },
      SetOptions(merge: true),
    );

    await batch.commit();
  }

  /// Mengembalikan base host dari `ApiConfig.baseUrl` tanpa suffix `/api`.
  static String get apiHost {
    var base = ApiConfig.baseUrl.trim();
    if (base.endsWith('/')) {
      base = base.substring(0, base.length - 1);
    }
    if (base.endsWith('/api')) {
      base = base.substring(0, base.length - 4);
    }
    return base;
  }

  /// Menggabungkan base host ApiConfig (tanpa /api) + audioPath jika ada, fallback audioUrl.
  static String? resolveAudioUrl({String? audioPath, String? audioUrl}) {
    final path = audioPath?.trim() ?? '';
    if (path.isNotEmpty) {
      if (path.startsWith('http://') || path.startsWith('https://')) {
        return path;
      }
      final normalizedPath = path.startsWith('/') ? path : '/$path';
      return '$apiHost$normalizedPath';
    }
    final url = audioUrl?.trim() ?? '';
    if (url.isNotEmpty) {
      return url;
    }
    return null;
  }

  /// Mengunggah file voice note ke `POST /api/chat/upload-voice` dengan field multipart `audio`.
  Future<Map<String, String>> uploadVoiceNote(String filePath) async {
    final uri = Uri.parse('${ApiConfig.baseUrl}/chat/upload-voice');
    final request = http.MultipartRequest('POST', uri);
    request.files.add(await http.MultipartFile.fromPath('audio', filePath));

    final streamedResponse = await request.send().timeout(
          const Duration(seconds: 30),
        );
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Upload voice note gagal (HTTP ${response.statusCode}): ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw Exception('Respons server tidak valid.');
    }

    final payload = decoded['data'] is Map<String, dynamic>
        ? decoded['data'] as Map<String, dynamic>
        : decoded;

    final audioPath = (payload['audioPath'] ??
            payload['audio_path'] ??
            payload['path'] ??
            '')
        .toString()
        .trim();
    final audioUrl = (payload['audioUrl'] ??
            payload['audio_url'] ??
            payload['url'] ??
            '')
        .toString()
        .trim();

    if (audioPath.isEmpty && audioUrl.isEmpty) {
      throw Exception('Server tidak mengembalikan audioPath atau audioUrl.');
    }

    return {
      'audioPath': audioPath,
      'audioUrl': audioUrl,
    };
  }

  /// Menyimpan pesan voice note ke `chats/{chatRoomId}/messages` dan memperbarui
  /// metadata dokumen induk `chats/{chatRoomId}`.
  Future<void> sendVoiceMessage({
    required String chatRoomId,
    required String kostId,
    required String kostName,
    required String audioPath,
    required String audioUrl,
    required int durationSec,
    String? ownerId,
  }) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw StateError('Pengguna belum login.');
    }

    final senderId = user.uid;
    final senderName = (user.displayName?.trim().isNotEmpty == true)
        ? user.displayName!.trim()
        : (user.email?.split('@').first ?? 'Pengguna');

    final roomRef = _firestore.collection('chats').doc(chatRoomId);
    final messageRef = roomRef.collection('messages').doc();

    final participants = <String>[
      senderId,
      if (ownerId != null && ownerId.trim().isNotEmpty) ownerId.trim(),
    ];

    final batch = _firestore.batch();

    batch.set(messageRef, {
      'senderId': senderId,
      'senderName': senderName,
      'type': 'voice',
      'audioPath': audioPath,
      'audioUrl': audioUrl,
      'durationSec': durationSec,
      'text': '🎤 Pesan suara',
      'timestamp': FieldValue.serverTimestamp(),
    });

    batch.set(
      roomRef,
      {
        'kostId': kostId,
        'kostName': kostName,
        'lastMessage': '🎤 Pesan suara',
        'lastTimestamp': FieldValue.serverTimestamp(),
        'participants': FieldValue.arrayUnion(participants),
        'userName': senderName,
      },
      SetOptions(merge: true),
    );

    await batch.commit();
  }

  /// Stream pesan real-time untuk satu ruang chat, terurut berdasarkan `timestamp`.
  Stream<QuerySnapshot<Map<String, dynamic>>> getMessagesStream(
    String chatRoomId,
  ) {
    return _firestore
        .collection('chats')
        .doc(chatRoomId)
        .collection('messages')
        .orderBy('timestamp', descending: false)
        .snapshots();
  }

  /// Mengambil daftar riwayat chat milik pengguna yang sedang login.
  /// Diurutkan di sisi klien berdasarkan `lastTimestamp` terbaru agar tidak
  /// membutuhkan composite index Firestore tambahan.
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> getUserChatRooms(
    String userId,
  ) {
    final currentUser = _auth.currentUser;
    if (currentUser == null || userId.trim().isEmpty) {
      return Stream.value([]);
    }

    return _firestore
        .collection('chats')
        .where('participants', arrayContains: userId)
        .snapshots()
        .map((snapshot) {
      final docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>.from(
        snapshot.docs,
      );
      docs.sort((a, b) {
        final aTs = a.data()['lastTimestamp'];
        final bTs = b.data()['lastTimestamp'];
        final aMillis = aTs is Timestamp ? aTs.millisecondsSinceEpoch : 0;
        final bMillis = bTs is Timestamp ? bTs.millisecondsSinceEpoch : 0;
        return bMillis.compareTo(aMillis);
      });
      return docs;
    });
  }
}
