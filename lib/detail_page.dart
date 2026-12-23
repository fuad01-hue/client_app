import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'booking_page.dart';
import 'chat/chat_room_page.dart';
import 'services/chat_service.dart';

class DetailPage extends StatelessWidget {
  final Map<String, dynamic> kostData;

  const DetailPage({
    super.key,
    required this.kostData,
  });

  String _formatRupiah(dynamic rawPrice) {
    final p = rawPrice?.toString() ?? '';
    final clean = p.replaceAll(RegExp(r'[^\d]'), '');
    int nominal = int.tryParse(clean) ?? 0;
    if (p.contains(',00') && clean.endsWith('00')) {
      nominal = int.tryParse(clean.substring(0, clean.length - 2)) ?? nominal;
    }
    if (nominal <= 0) return 'Rp 0';
    final str = nominal.toString();
    final buffer = StringBuffer();
    int count = 0;
    for (int i = str.length - 1; i >= 0; i--) {
      buffer.write(str[i]);
      count++;
      if (count % 3 == 0 && i != 0) {
        buffer.write('.');
      }
    }
    return 'Rp ${buffer.toString().split('').reversed.join('')}';
  }

  String _getFallbackAsset() {
    final existing = kostData['image']?.toString() ?? '';
    if (existing.isNotEmpty && existing.startsWith('assets/')) {
      return existing;
    }
    final name = (kostData['name']?.toString() ?? '').toLowerCase();
    if (name.contains('mahogani')) return 'assets/Kost-Mahogani.png';
    if (name.contains('mahanti') || name.contains('mahonti')) {
      return 'assets/Kost-mahonti.png';
    }
    return 'assets/Kost-meranti.png';
  }

  List<String> _parseFacilities(dynamic raw) {
    if (raw is List) {
      final list = raw.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList();
      if (list.isNotEmpty) return list;
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final list = raw.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      if (list.isNotEmpty) return list;
    }
    return [
      'AC',
      'Kasur',
      'Meja',
      'Lemari',
      'Jendela',
      'Tempat Tidur',
      'Kursi',
      'Wifi',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final topPadding = MediaQuery.paddingOf(context).top;

    final imageUrl = kostData['image_url']?.toString().trim() ?? '';
    final fallbackAsset = _getFallbackAsset();
    final hargaFormatted = _formatRupiah(kostData['price_per_month'] ?? kostData['price']);
    final city = kostData['city']?.toString().trim() ?? '';
    final address = kostData['address']?.toString().trim() ?? '';
    final lokasiText = address.isNotEmpty && city.isNotEmpty
        ? '$address, $city'
        : (city.isNotEmpty
            ? city
            : (address.isNotEmpty
                ? address
                : (kostData['location']?.toString() ?? 'Kota Lhokseumawe')));
    final availableRooms = kostData['available_rooms']?.toString() ?? '';
    final totalRooms = kostData['total_rooms']?.toString() ?? '';
    final description = kostData['description']?.toString().trim() ?? '';

    // Foto interior kamar yang bisa digeser horizontal
    final List<String> interiorPhotos = [
      'assets/Interior-kamar.png',
      'assets/Interior-kamar.png',
      'assets/Interior-kamar.png',
    ];

    // Daftar fasilitas kamar dari API atau fallback
    final List<String> fasilitas = _parseFacilities(kostData['facilities']);

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // 1. Seluruh Konten Detail (Bisa di-scroll)
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 90),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // HEADER ATAS: Background Biru Lengkung + Foto Melayang
                SizedBox(
                  height: topPadding + 235,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      // Latar Belakang Biru Melengkung
                      Container(
                        height: topPadding + 140,
                        width: double.infinity,
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF1E88E5), Color(0xFF42A5F5)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(28),
                          ),
                        ),
                      ),

                      // Tombol Back Bundar Putih (Pojok Kiri Atas)
                      Positioned(
                        top: topPadding + 8,
                        left: 20,
                        child: GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black12,
                                  blurRadius: 6,
                                  offset: Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.arrow_back,
                              color: Color(0xFF1E88E5),
                              size: 20,
                            ),
                          ),
                        ),
                      ),

                      // Kartu Foto Utama Melayang (Rounded Corner + Shadow)
                      Positioned(
                        top: topPadding + 54,
                        left: 20,
                        right: 20,
                        child: Container(
                          height: 175,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.12),
                                blurRadius: 14,
                                offset: const Offset(0, 6),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: imageUrl.isNotEmpty && imageUrl.startsWith('http')
                                ? Image.network(
                                    imageUrl,
                                    width: double.infinity,
                                    height: 175,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) =>
                                        Image.asset(
                                      fallbackAsset,
                                      width: double.infinity,
                                      height: 175,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : Image.asset(
                                    fallbackAsset,
                                    width: double.infinity,
                                    height: 175,
                                    fit: BoxFit.cover,
                                    errorBuilder: (context, error, stackTrace) =>
                                        Container(
                                      color: Colors.grey.shade200,
                                      alignment: Alignment.center,
                                      child: const Icon(
                                        Icons.home_work_outlined,
                                        size: 48,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // KONTEN DETAIL KOS
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Nama Kos
                      Text(
                        kostData['name'] ?? 'Kos Mahogani',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Tag Kategori & Lokasi
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF42A5F5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              kostData['type'] ?? 'Laki - Laki',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.location_on_outlined, size: 15, color: Colors.grey),
                          const SizedBox(width: 3),
                          Expanded(
                            child: Text(
                              lokasiText,
                              style: const TextStyle(fontSize: 12, color: Colors.black54),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),

                      // Rating Bintang & Harga/Kamar
                      Row(
                        children: [
                          const Icon(Icons.star, size: 15, color: Colors.amber),
                          const SizedBox(width: 4),
                          const Text(
                            '4.7 (12)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          if (availableRooms.isNotEmpty || totalRooms.isNotEmpty) ...[
                            const SizedBox(width: 12),
                            const Icon(Icons.meeting_room_outlined, size: 15, color: Colors.grey),
                            const SizedBox(width: 3),
                            Text(
                              'Kamar: ${availableRooms.isNotEmpty ? availableRooms : '-'} / ${totalRooms.isNotEmpty ? totalRooms : '-'}',
                              style: const TextStyle(fontSize: 12, color: Colors.black54),
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: 8),

                      // Harga per bulan dari API
                      Text(
                        '$hargaFormatted / bulan',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E88E5),
                        ),
                      ),

                      const SizedBox(height: 12),
                      const Divider(height: 1, color: Color(0xFFEEEEEE)),
                      const SizedBox(height: 12),

                      if (description.isNotEmpty) ...[
                        const Text(
                          'Deskripsi',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          description,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Colors.black87,
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Fasilitas Kamar (Format List Titik/Bullet Figma)
                      const Text(
                        'Fasilitas Kamar',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 8),

                      ...fasilitas.map((item) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Row(
                            children: [
                              const Text(
                                '• ',
                                style: TextStyle(
                                  fontSize: 14,
                                  color: Colors.black54,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                item,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Colors.black87,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),

                      const SizedBox(height: 16),

                      // Bagian Foto Kamar Geser
                      const Text(
                        'Foto Kamar',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // Galeri Foto Interior Geser Horizontal
                SizedBox(
                  height: 150,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: interiorPhotos.length,
                    separatorBuilder: (context, index) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: size.width * 0.72,
                          decoration: BoxDecoration(
                            color: Colors.grey.shade100,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.05),
                                blurRadius: 6,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Image.asset(
                            interiorPhotos[index],
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) => Container(
                              color: Colors.grey.shade200,
                              alignment: Alignment.center,
                              child: const Icon(
                                Icons.image_not_supported_outlined,
                                color: Colors.grey,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 16),
              ],
            ),
          ),

          // 2. Tombol Navigasi Bawah (Chat Pemilik & Booking)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.08),
                    blurRadius: 10,
                    offset: const Offset(0, -3),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    // Tombol Chat Pemilik Sekarang
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: OutlinedButton(
                          onPressed: () {
                            final user = FirebaseAuth.instance.currentUser;
                            if (user == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Silakan login terlebih dahulu untuk chat pemilik.'),
                                ),
                              );
                              return;
                            }

                            final namaKos = (kostData['name']?.toString().trim().isNotEmpty == true)
                                ? kostData['name'].toString().trim()
                                : 'Kost Meranti';
                            final kostId = (kostData['id'] ?? kostData['kost_id'] ?? namaKos).toString();
                            final ownerId = (kostData['owner_id'] ?? kostData['ownerId'] ?? '').toString();
                            final chatRoomId = ChatService().getChatRoomId(
                              kostId: kostId,
                              userId: user.uid,
                            );

                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => ChatRoomPage(
                                  name: 'Pemilik $namaKos',
                                  chatRoomId: chatRoomId,
                                  kostId: kostId,
                                  kostName: namaKos,
                                  ownerId: ownerId.isNotEmpty ? ownerId : null,
                                ),
                              ),
                            );
                          },
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF1E88E5), width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Chat Pemilik Sekarang',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF1E88E5),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Tombol Booking Sekarang
                    Expanded(
                      child: SizedBox(
                        height: 44,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => BookingPage(kostData: kostData),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1E88E5),
                            elevation: 2,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Booking Sekarang',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}