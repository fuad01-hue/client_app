import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'auth_service.dart';
import 'detail_page.dart';
import 'detail_pembayaran_page.dart';
import 'payment_page.dart';
import 'ulasan_saya_page.dart';

class BookingPembayaranPage extends StatefulWidget {
  final Map<String, dynamic>? bookingData;

  const BookingPembayaranPage({super.key, this.bookingData});

  @override
  State<BookingPembayaranPage> createState() => _BookingPembayaranPageState();
}

class _BookingPembayaranPageState extends State<BookingPembayaranPage> {
  static const Color _kPrimaryBlue = Color(0xFF157CFD);
  static const String _kLocalKey = 'booking_history_local_v1';

  static const List<String> _filters = [
    'Semua',
    'Menunggu Bayar',
    'Lunas',
    'Selesai',
    'Dibatalkan',
  ];

  String _selectedFilter = 'Semua';
  bool _isLoading = true;
  List<Map<String, dynamic>> _bookingList = [];

  @override
  void initState() {
    super.initState();
    _loadBookings();
  }

  String _normalizeStatus(dynamic raw) {
    final s = (raw ?? '').toString().trim().toLowerCase();
    if (s.contains('batal') || s.contains('cancel')) return 'Dibatalkan';
    if (s.contains('selesai') || s.contains('done') || s.contains('complete')) {
      return 'Selesai';
    }
    if (s.contains('lunas') || s.contains('paid') || s.contains('success')) {
      return 'Lunas';
    }
    return 'Menunggu Bayar';
  }

  String _formatRupiah(dynamic rawPrice) {
    final raw = rawPrice?.toString() ?? '';
    final digits = raw.replaceAll(RegExp(r'[^\d]'), '');
    final nominal = int.tryParse(digits) ?? 0;
    if (nominal <= 0) return raw.isNotEmpty ? raw : 'Rp 0';
    final formatted = nominal.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
        );
    return 'Rp $formatted';
  }

  Map<String, dynamic> _normalizeBookingItem(Map<String, dynamic> raw) {
    final kost = raw['kost'] is Map
        ? Map<String, dynamic>.from(raw['kost'] as Map)
        : <String, dynamic>{};

    final title = (raw['title'] ??
            raw['namaKos'] ??
            raw['kost_name'] ??
            kost['name'] ??
            'Kost')
        .toString();

    final startDate = (raw['tanggal_masuk'] ??
            raw['start_date'] ??
            raw['check_in'] ??
            '')
        .toString()
        .trim();
    final endDate = (raw['end_date'] ?? raw['tanggal_keluar'] ?? '')
        .toString()
        .trim();
    final tipeSewa = (raw['tipe_sewa'] ?? 'bulanan').toString().trim();
    final duration = (raw['durasi'] ??
            raw['durasi_bulan'] ??
            raw['duration_months'] ??
            '')
        .toString()
        .trim();
    final unit = tipeSewa.toLowerCase() == 'harian'
        ? 'Hari'
        : tipeSewa.toLowerCase() == 'mingguan'
            ? 'Minggu'
            : 'Bulan';
    final period = (raw['period']?.toString().trim().isNotEmpty == true)
        ? raw['period'].toString().trim()
        : (startDate.isNotEmpty
            ? 'Masuk: $startDate${endDate.isNotEmpty ? ' s/d $endDate' : ''}${duration.isNotEmpty ? ' • $duration $unit' : ''}'
            : (duration.isNotEmpty ? '$duration $unit' : '-'));

    final rawTotal = raw['total_harga'] ??
        raw['total'] ??
        raw['total_price'] ??
        raw['totalBayar'] ??
        raw['amount'] ??
        raw['monthly_price'] ??
        kost['price_per_month'];
    final total = _formatRupiah(rawTotal);

    final status = _normalizeStatus(raw['status']);
    final image = (raw['image'] ??
            raw['image_url'] ??
            kost['image_url'] ??
            'assets/Kost-meranti.png')
        .toString();

    return {
      ...raw,
      'id': (raw['id'] ?? DateTime.now().millisecondsSinceEpoch).toString(),
      'kost_id': (raw['kost_id'] ?? kost['id'] ?? '').toString(),
      'title': title,
      'period': period,
      'total': total,
      'status_raw': (raw['status_raw'] ?? raw['status'] ?? '').toString(),
      'status': status,
      'image': image,
      'extraInfo': raw['extraInfo'] ?? raw['payment_deadline'],
      'kostData': kost.isNotEmpty
          ? kost
          : {
              'id': raw['kost_id'],
              'name': title,
              'image': image,
              'price_per_month': raw['price_per_month'] ?? rawTotal,
            },
    };
  }

  Future<List<Map<String, dynamic>>> _readLocalBookings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kLocalKey);
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw) as List;
      return decoded
          .map((e) =>
              _normalizeBookingItem(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveLocalBookings(List<Map<String, dynamic>> items) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kLocalKey, jsonEncode(items));
    } catch (_) {}
  }

  Future<void> _loadBookings() async {
    setState(() => _isLoading = true);

    List<Map<String, dynamic>> loaded = [];
    try {
      final headers = <String, String>{'Accept': 'application/json'};
      final token = AuthService.authToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
      final response = await http
          .get(Uri.parse('${ApiConfig.baseUrl}/bookings/my'), headers: headers)
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final List rawList =
            decoded is List ? decoded : (decoded['data'] as List? ?? []);
        loaded = rawList
            .map((e) =>
                _normalizeBookingItem(Map<String, dynamic>.from(e as Map)))
            .toList();
        await _saveLocalBookings(loaded);
      } else {
        loaded = await _readLocalBookings();
      }
    } catch (_) {
      loaded = await _readLocalBookings();
    }

    if (widget.bookingData != null) {
      final incoming = _normalizeBookingItem(widget.bookingData!);
      final exists = loaded.any((item) => item['id'] == incoming['id']);
      if (!exists) {
        loaded.insert(0, incoming);
        await _saveLocalBookings(loaded);
      }
    }

    if (!mounted) return;
    setState(() {
      _bookingList = loaded;
      _isLoading = false;
    });
  }

  Future<void> _batalkanBooking(String id, String namaKos) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Batalkan Booking?',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: Text(
          'Apakah Anda yakin ingin membatalkan pesanan $namaKos?',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tidak', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              elevation: 0,
            ),
            child: const Text(
              'Ya, Batalkan',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    // Panggil API cancel jika backend tersedia
    try {
      final headers = <String, String>{'Accept': 'application/json'};
      final token = AuthService.authToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
      await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/bookings/$id/cancel'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 5));
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      final idx = _bookingList.indexWhere((item) => item['id'] == id);
      if (idx != -1) {
        _bookingList[idx] = {
          ..._bookingList[idx],
          'status': 'Dibatalkan',
        };
      }
    });
    await _saveLocalBookings(_bookingList);

    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Pesanan $namaKos berhasil dibatalkan'),
        backgroundColor: const Color(0xFFEF4444),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Color _badgeBgFor(String status) {
    switch (status) {
      case 'Menunggu Bayar':
        return const Color(0xFFFEF3C7);
      case 'Lunas':
        return const Color(0xFFDCFCE7);
      case 'Dibatalkan':
        return const Color(0xFFFEE2E2);
      default:
        return const Color(0xFFF1F5F9);
    }
  }

  Color _badgeTextFor(String status) {
    switch (status) {
      case 'Menunggu Bayar':
        return const Color(0xFFD97706);
      case 'Lunas':
        return const Color(0xFF16A34A);
      case 'Dibatalkan':
        return const Color(0xFFDC2626);
      default:
        return const Color(0xFF64748B);
    }
  }

  Widget _buildThumbnail(String path) {
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return Image.network(
        path,
        width: 72,
        height: 66,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: 72,
          height: 66,
          color: const Color(0xFFF1F5F9),
          child: const Icon(Icons.home_work_outlined, color: Color(0xFF94A3B8)),
        ),
      );
    }
    return Image.asset(
      path,
      width: 72,
      height: 66,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        width: 72,
        height: 66,
        color: const Color(0xFFF1F5F9),
        child: const Icon(Icons.home_work_outlined, color: Color(0xFF94A3B8)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount =
        _bookingList.where((e) => e['status'] == 'Menunggu Bayar').length;
    final filtered = _selectedFilter == 'Semua'
        ? _bookingList
        : _bookingList.where((e) => e['status'] == _selectedFilter).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FC),
      body: Column(
        children: [
          // Header Biru
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 8,
              left: 12,
              right: 20,
              bottom: 16,
            ),
            decoration: const BoxDecoration(
              color: _kPrimaryBlue,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new,
                    color: Colors.white,
                    size: 20,
                  ),
                  onPressed: () => Navigator.pop(context),
                ),
                const SizedBox(width: 8),
                const Text(
                  'Booking & Pembayaran',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          // Filter Status Horizontal
          SizedBox(
            height: 54,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 6),
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: _filters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final filter = _filters[index];
                final active = _selectedFilter == filter;
                final showBadge =
                    filter == 'Menunggu Bayar' && pendingCount > 0;
                final label = showBadge ? '$filter ($pendingCount)' : filter;

                return GestureDetector(
                  onTap: () => setState(() => _selectedFilter = filter),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: active ? _kPrimaryBlue : Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: active ? _kPrimaryBlue : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: active ? Colors.white : const Color(0xFF475569),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // Daftar Booking / Loading / Empty State
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: _kPrimaryBlue),
                  )
                : RefreshIndicator(
                    color: _kPrimaryBlue,
                    onRefresh: _loadBookings,
                    child: filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height: MediaQuery.sizeOf(context).height * 0.55,
                                child: Center(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 36,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 72,
                                          height: 72,
                                          decoration: BoxDecoration(
                                            color:
                                                _kPrimaryBlue.withOpacity(0.08),
                                            shape: BoxShape.circle,
                                          ),
                                          child: Icon(
                                            Icons.receipt_long_outlined,
                                            size: 34,
                                            color:
                                                _kPrimaryBlue.withOpacity(0.75),
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        const Text(
                                          'Belum ada transaksi booking',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          _selectedFilter == 'Semua'
                                              ? 'Pesanan kost kamu akan muncul di sini setelah melakukan booking.'
                                              : 'Tidak ada booking dengan status "$_selectedFilter".',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: Color(0xFF64748B),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
                            physics: const AlwaysScrollableScrollPhysics(
                              parent: BouncingScrollPhysics(),
                            ),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 14),
                            itemBuilder: (context, index) =>
                                _buildBookingCard(filtered[index]),
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookingCard(Map<String, dynamic> item) {
    final status = item['status'] as String;
    final badgeBg = _badgeBgFor(status);
    final badgeText = _badgeTextFor(status);
    final extraInfo = item['extraInfo']?.toString();

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Info Kos & Badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: _buildThumbnail(item['image'].toString()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            item['title'].toString(),
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              color: badgeText,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item['period'].toString(),
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Total: ${item['total']}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: _kPrimaryBlue,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Batas bayar menonjol jika Menunggu Bayar
          if (status == 'Menunggu Bayar' &&
              extraInfo != null &&
              extraInfo.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF7ED),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFED7AA)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.access_time_rounded,
                    size: 15,
                    color: Color(0xFFEA580C),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      extraInfo,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFC2410C),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 12),

          // Tombol Aksi Berdasarkan Status
          if (status == 'Menunggu Bayar') ...[
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: OutlinedButton(
                      onPressed: () => _batalkanBooking(
                        item['id'].toString(),
                        item['title'].toString(),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFFEF4444)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Batal Booking',
                        style: TextStyle(
                          color: Color(0xFFEF4444),
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => PaymentPage(
                              bookingId: int.tryParse(item['id'].toString()),
                              kostData: item['kostData'],
                              kostName: item['title'].toString(),
                              nominal: item['total'].toString(),
                              namaPenyewa: item['tenant_name']?.toString(),
                              noTelepon: item['tenant_phone']?.toString(),
                              jadwalMasuk: item['tanggal_masuk']?.toString(),
                              jadwalKeluar: (item['tanggal_keluar'] ??
                                      item['end_date'])
                                  ?.toString(),
                              tipeSewa: item['tipe_sewa']?.toString(),
                              durasi: int.tryParse(
                                  item['durasi']?.toString() ?? ''),
                              totalHarga: int.tryParse(
                                  item['total_harga']?.toString() ?? ''),
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _kPrimaryBlue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Bayar Sekarang',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ] else if (status == 'Lunas') ...[
            SizedBox(
              width: double.infinity,
              height: 40,
              child: OutlinedButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => DetailPembayaranPage(
                        paymentData: Map<String, dynamic>.from(item),
                      ),
                    ),
                  );
                },
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: _kPrimaryBlue),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Lihat Detail & Invoice',
                  style: TextStyle(
                    color: _kPrimaryBlue,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ] else if (status == 'Selesai') ...[
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: OutlinedButton(
                      onPressed: () {
                        final kostData = item['kostData'] is Map
                            ? Map<String, dynamic>.from(item['kostData'] as Map)
                            : {'name': item['title'], 'image': item['image']};
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                DetailPage(kostData: kostData),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: _kPrimaryBlue),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text(
                        'Pesan lagi',
                        style: TextStyle(
                          color: _kPrimaryBlue,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const UlasanSayaPage(),
                      ),
                    );
                  },
                  child: const Text(
                    'Beri Ulasan',
                    style: TextStyle(
                      color: _kPrimaryBlue,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
