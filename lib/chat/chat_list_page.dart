import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../services/chat_service.dart';
import 'chat_room_page.dart';

class ChatListPage extends StatefulWidget {
  const ChatListPage({super.key});

  @override
  State<ChatListPage> createState() => _ChatListPageState();
}

class _ChatListPageState extends State<ChatListPage> {
  final ChatService _chatService = ChatService();
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  Timer? _timeoutTimer;
  bool _timedOut = false;
  String? _probeError;
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>? _chatRoomsStream;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    debugPrint('CHAT_LIST_UID: ${user?.uid}');

    if (user != null) {
      _chatRoomsStream = _chatService.getUserChatRooms(user.uid);
      _startTimeoutTimer();
      _runFirestoreProbe();
    }
  }

  void _startTimeoutTimer() {
    _timeoutTimer?.cancel();
    _timeoutTimer = Timer(const Duration(seconds: 8), () {
      if (mounted && !_timedOut) {
        debugPrint('CHAT_LIST_TIMEOUT: Tidak ada respons dari Firestore dalam 8 detik.');
        setState(() => _timedOut = true);
      }
    });
  }

  Future<void> _runFirestoreProbe() async {
    try {
      final result = await FirebaseFirestore.instance
          .collection('chats')
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 8));
      debugPrint('CHAT_PROBE_OK: ${result.docs.length} doc(s)');
    } catch (e) {
      debugPrint('CHAT_PROBE_ERROR: $e');
      if (mounted) {
        setState(() => _probeError = e.toString());
      }
    }
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp is Timestamp) {
      final dt = timestamp.toDate().toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '';
  }

  String _getAvatarForKost(String kostName) {
    if (kostName.toLowerCase().contains('mahogani')) {
      return 'assets/foto_profile_1.png';
    }
    return 'assets/foto_profile_2.png';
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      body: Column(
        children: [
          // Header Biru AyoKost
          Container(
            width: double.infinity,
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 14,
              left: 20,
              right: 20,
              bottom: 20,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF4CA0FF), Color(0xFF1E88E5)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(24),
              ),
            ),
            child: const Text(
              'Chat',
              style: TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),

          // Search Bar & Daftar Percakapan
          Expanded(
            child: user == null
                ? _buildEmptyState(
                    icon: Icons.lock_outline_rounded,
                    title: 'Silakan Login Terlebih Dahulu',
                    subtitle: 'Masuk ke akun Anda untuk melihat riwayat chat dengan pemilik kost.',
                  )
                : Column(
                    children: [
                      // Kolom Pencarian
                      Padding(
                        padding: const EdgeInsets.all(20.0),
                        child: Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.04),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: TextField(
                            controller: _searchController,
                            onChanged: (value) {
                              setState(() => _searchQuery = value.trim().toLowerCase());
                            },
                            decoration: const InputDecoration(
                              hintText: 'Cari...',
                              hintStyle: TextStyle(color: Colors.grey),
                              prefixIcon: Icon(Icons.search, color: Colors.grey),
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(vertical: 14),
                            ),
                          ),
                        ),
                      ),

                      // Stream Daftar Chat Real-Time
                      Expanded(
                        child: StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
                          stream: _chatRoomsStream ?? _chatService.getUserChatRooms(user.uid),
                          builder: (context, snapshot) {
                            if (snapshot.hasError) {
                              _timeoutTimer?.cancel();
                              debugPrint('CHAT_STREAM_ERROR: ${snapshot.error}');
                              return _buildEmptyState(
                                icon: Icons.error_outline_rounded,
                                title: 'Gagal Memuat Chat',
                                subtitle:
                                    'Terjadi kesalahan saat mengambil riwayat percakapan.\n\n${snapshot.error}',
                              );
                            }

                            if (snapshot.connectionState == ConnectionState.waiting &&
                                !snapshot.hasData) {
                              if (_timedOut || _probeError != null) {
                                final detail = _probeError ??
                                    'Waktu tunggu habis (8 detik) tanpa respons dari Firestore.';
                                return _buildEmptyState(
                                  icon: Icons.error_outline_rounded,
                                  title: 'Gagal Memuat Chat',
                                  subtitle:
                                      'Terjadi kesalahan saat mengambil riwayat percakapan.\n\n$detail',
                                );
                              }
                              return const Center(
                                child: CircularProgressIndicator(
                                  color: Color(0xFF1E88E5),
                                ),
                              );
                            }

                            _timeoutTimer?.cancel();

                            final allRooms = snapshot.data ?? [];
                            final filteredRooms = _searchQuery.isEmpty
                                ? allRooms
                                : allRooms.where((doc) {
                                    final data = doc.data();
                                    final kostName = (data['kostName'] ?? '').toString().toLowerCase();
                                    final lastMessage = (data['lastMessage'] ?? '').toString().toLowerCase();
                                    return kostName.contains(_searchQuery) ||
                                        lastMessage.contains(_searchQuery);
                                  }).toList();

                            if (filteredRooms.isEmpty) {
                              return _buildEmptyState(
                                icon: Icons.chat_bubble_outline_rounded,
                                title: _searchQuery.isEmpty
                                    ? 'Belum ada riwayat chat'
                                    : 'Percakapan tidak ditemukan',
                                subtitle: _searchQuery.isEmpty
                                    ? 'Mulai chat dari halaman detail kost untuk menghubungi pemilik.'
                                    : 'Coba gunakan kata kunci pencarian lain.',
                              );
                            }

                            return ListView.builder(
                              padding: EdgeInsets.zero,
                              physics: const BouncingScrollPhysics(),
                              itemCount: filteredRooms.length,
                              itemBuilder: (context, index) {
                                final doc = filteredRooms[index];
                                final chat = doc.data();
                                final String kostId = (chat['kostId'] ?? '').toString();
                                final String kostName = (chat['kostName'] ?? 'Kost').toString();
                                final String displayName = kostName.startsWith('Pemilik ')
                                    ? kostName
                                    : 'Pemilik $kostName';
                                final String message = (chat['lastMessage'] ?? '').toString();
                                final String time = _formatTime(chat['lastTimestamp']);
                                final String avatar = _getAvatarForKost(kostName);

                                return Container(
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 20.0,
                                    vertical: 6.0,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withOpacity(0.03),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: ListTile(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16.0,
                                      vertical: 6.0,
                                    ),
                                    leading: ClipRRect(
                                      borderRadius: BorderRadius.circular(24),
                                      child: Image.asset(
                                        avatar,
                                        width: 48,
                                        height: 48,
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stackTrace) =>
                                            CircleAvatar(
                                          radius: 24,
                                          backgroundColor: Colors.grey.shade300,
                                          child: const Icon(Icons.person, color: Colors.grey),
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      displayName,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    subtitle: Text(
                                      message.isEmpty ? 'Belum ada pesan' : message,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.black87,
                                        fontSize: 12,
                                      ),
                                    ),
                                    trailing: Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          time,
                                          style: const TextStyle(
                                            color: Colors.grey,
                                            fontSize: 10,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                      ],
                                    ),
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) => ChatRoomPage(
                                            name: displayName,
                                            avatar: avatar,
                                            chatRoomId: doc.id,
                                            kostId: kostId,
                                            kostName: kostName,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 56, color: Colors.blue.shade200),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
