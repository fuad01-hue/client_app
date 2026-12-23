import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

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
