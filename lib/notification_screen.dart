import 'package:flutter/material.dart';
import 'chat/chat_room_page.dart';
import 'detail_pembayaran_page.dart';
import 'notification_service.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  String _selectedTab = 'Semua';

  @override
  void initState() {
    super.initState();
    NotificationService.startListening();
    NotificationService.refreshBackendNotifications();
  }

  // 1. FUNGSI UNTUK MENGHILANGKAN SEMUA TITIK BIRU (TAB AKTIF)
  void _tandaiSemuaTelahDibaca() {
    NotificationService.markAllAsRead(category: _selectedTab);

    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Semua notifikasi ditandai telah dibaca'),
        duration: const Duration(seconds: 1),
        backgroundColor: const Color(0xFF1E88E5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  // 2. NAVIGASI SESUAI TIPE NOTIFIKASI & TANDAI TERBACA
  void _bukaDetailNotifikasi(AppNotification item) {
    NotificationService.markAsRead(item.id);

    if (item.category == 'Pesan' && item.chatRoomId != null) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => ChatRoomPage(
            name: item.kostName ?? 'Pemilik Kost',
            chatRoomId: item.chatRoomId!,
            kostId: item.kostId ?? '',
            kostName: item.kostName ?? 'Kost',
            ownerId: item.ownerId,
          ),
        ),
      );
      return;
    }

    final String title = item.title.toLowerCase();
    final String desc = item.desc.toLowerCase();

    if (title.contains('pembayaran') ||
        title.contains('bayar') ||
        desc.contains('pembayaran') ||
        item.category == 'Booking') {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => const DetailPembayaranPage(),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          // ==========================================
          // HEADER BIRU DENGAN TOMBOL "Tandai telah dibaca"
          // ==========================================
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 8,
              left: 12,
              right: 16,
              bottom: 8,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF1E88E5), Color(0xFF42A5F5)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new, color: Colors.white, size: 20),
                          onPressed: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 4),
                        const Text(
                          'Notifikasi',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),

                    // TOMBOL TANDAI TELAH DIBACA
                    InkWell(
                      onTap: _tandaiSemuaTelahDibaca,
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.06),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Text(
                          'Tandai telah dibaca',
                          style: TextStyle(
                            color: Color(0xFF1E88E5),
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // TAB FILTER (Semua, Booking, Pesan, Lainnya)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: ['Semua', 'Booking', 'Pesan', 'Lainnya'].map((tab) {
                    final isSelected = _selectedTab == tab;
                    return GestureDetector(
                      onTap: () => setState(() => _selectedTab = tab),
                      child: Column(
                        children: [
                          Text(
                            tab,
                            style: TextStyle(
                              color: isSelected ? Colors.white : Colors.white70,
                              fontSize: 14,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 3,
                            width: 32,
                            decoration: BoxDecoration(
                              color: isSelected ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),

          // ==========================================
          // DAFTAR ITEM NOTIFIKASI (REAL-TIME)
          // ==========================================
          Expanded(
            child: ValueListenableBuilder<List<AppNotification>>(
              valueListenable: NotificationService.notificationsNotifier,
              builder: (context, allNotifications, _) {
                final filtered = allNotifications.where((n) {
                  if (_selectedTab == 'Semua') return true;
                  return n.category == _selectedTab;
                }).toList();

                if (filtered.isEmpty) {
                  return Center(
                    child: Text(
                      'Belum ada notifikasi',
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 13.5,
                      ),
                    ),
                  );
                }

                final hariIniList = filtered
                    .where((n) =>
                        NotificationService.periodLabel(n.timestamp) ==
                        'Hari ini')
                    .toList();
                final mingguIniList = filtered
                    .where((n) =>
                        NotificationService.periodLabel(n.timestamp) !=
                        'Hari ini')
                    .toList();

                return RefreshIndicator(
                  onRefresh: NotificationService.refreshBackendNotifications,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 16),
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    children: [
                      if (hariIniList.isNotEmpty) ...[
                        const Text(
                          'Hari ini',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...hariIniList
                            .map((item) => _buildNotificationTile(item)),
                        const SizedBox(height: 16),
                      ],
                      if (mingguIniList.isNotEmpty) ...[
                        const Text(
                          'Minggu ini',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 10),
                        ...mingguIniList
                            .map((item) => _buildNotificationTile(item)),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationTile(AppNotification item) {
    final bool isUnread = item.isUnread;
    IconData iconData = Icons.local_offer_outlined;
    Color iconColor = const Color(0xFFFB8C00);
    Color iconBg = const Color(0xFFFFF3E0);

    if (item.category == 'Pesan') {
      iconData = Icons.chat_bubble_outline;
      iconColor = const Color(0xFF757575);
      iconBg = const Color(0xFFF1F5F9);
    } else if (item.category == 'Booking') {
      final lowerTitle = item.title.toLowerCase();
      if (lowerTitle.contains('batas') || lowerTitle.contains('peringatan')) {
        iconData = Icons.warning_amber_rounded;
        iconColor = const Color(0xFFE53935);
        iconBg = const Color(0xFFFFEBEE);
      } else {
        iconData = Icons.check_circle;
        iconColor = const Color(0xFF1E88E5);
        iconBg = const Color(0xFFE3F2FD);
      }
    }

    return InkWell(
      onTap: () => _bukaDetailNotifikasi(item),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Lingkaran Ikon Notifikasi
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: iconBg,
                shape: BoxShape.circle,
              ),
              child: Icon(
                iconData,
                color: iconColor,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),

            // Konten Teks
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.desc,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade700,
                      height: 1.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    NotificationService.formatRelativeTime(item.timestamp),
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade400,
                    ),
                  ),
                ],
              ),
            ),

            // TITIK BIRU NOTIFIKASI BELUM DIBACA
            if (isUnread)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 8),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF1E88E5), // Titik biru
                    shape: BoxShape.circle,
                  ),
                ),
              )
            else
              const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}