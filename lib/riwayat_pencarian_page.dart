import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api_config.dart';
import 'detail_page.dart';
import 'services/search_history_service.dart';

class RiwayatPencarianPage extends StatefulWidget {
  const RiwayatPencarianPage({super.key});

  @override
  State<RiwayatPencarianPage> createState() => _RiwayatPencarianPageState();
}

class _RiwayatPencarianPageState extends State<RiwayatPencarianPage> {
  static const Color _kPrimaryBlue = Color(0xFF157CFD);

  List<Map<String, dynamic>> _riwayatList = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistoryAndSync();
  }

  String _formatHarga(dynamic rawPrice) {
    final numeric = int.tryParse(
          rawPrice.toString().replaceAll(RegExp(r'[^\d]'), ''),
        ) ??
        0;
    if (numeric <= 0) return rawPrice?.toString() ?? '-';
    final formatted = numeric.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (m) => '${m[1]}.',
        );
    return 'Rp $formatted/Bulan';
  }

  Future<void> _loadHistoryAndSync() async {
    final local = await SearchHistoryService.getHistory();
    if (!mounted) return;
    setState(() {
      _riwayatList = local;
      _isLoading = false;
    });

    if (local.isEmpty) return;

    // Sinkronkan harga & info terbaru dengan GET /api/kosts
    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/kosts'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return;

      final decoded = jsonDecode(response.body);
      final List rawList =
          decoded is List ? decoded : (decoded['data'] as List? ?? []);
      final apiKosts =
          rawList.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      final synced = local.map((item) {
        final itemId = item['id']?.toString();
        final itemName = (item['name'] ?? '').toString().trim().toLowerCase();
        final match = apiKosts.where((k) {
          if (itemId != null &&
              itemId.isNotEmpty &&
              k['id']?.toString() == itemId) {
            return true;
          }
          return (k['name'] ?? '').toString().trim().toLowerCase() == itemName;
        }).toList();

        if (match.isNotEmpty) {
          final latest = match.first;
          final rawPrice = latest['price_per_month'] ?? latest['price'] ?? 0;
          return {
            ...item,
            ...latest,
            'location': (latest['city']?.toString().trim().isNotEmpty == true)
                ? latest['city'].toString().trim()
                : (item['location'] ?? 'Lhokseumawe'),
            'price': _formatHarga(rawPrice),
          };
        }
        return item;
      }).toList();

      if (mounted) {
        setState(() {
          _riwayatList = synced;
        });
      }
    } catch (_) {
      // Tetap tampilkan riwayat lokal jika server offline/timeout
    }
  }

  Future<void> _hapusSatuItem(int index) async {
    await SearchHistoryService.removeAt(index);
    if (!mounted) return;
    setState(() {
      _riwayatList.removeAt(index);
    });
  }

  Future<void> _konfirmasiHapusSemua() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Hapus Semua Riwayat?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Semua riwayat pencarian kost akan dihapus dari perangkat ini.',
          style: TextStyle(fontSize: 13, color: Color(0xFF475569)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Hapus',
              style: TextStyle(
                color: Color(0xFFEF4444),
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    await SearchHistoryService.clearAll();
    if (!mounted) return;
    setState(() {
      _riwayatList.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Column(
        children: [
          // Header Biru
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 8,
              left: 12,
              right: 16,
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
                const Expanded(
                  child: Text(
                    'Riwayat Pencarian',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_riwayatList.isNotEmpty)
                  TextButton(
                    onPressed: _konfirmasiHapusSemua,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                    ),
                    child: const Text(
                      'Hapus Semua',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Daftar Kartu Riwayat / Empty State
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: _kPrimaryBlue),
                  )
                : _riwayatList.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 36),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  color: _kPrimaryBlue.withOpacity(0.08),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.history,
                                  size: 34,
                                  color: _kPrimaryBlue.withOpacity(0.75),
                                ),
                              ),
                              const SizedBox(height: 14),
                              const Text(
                                'Belum ada riwayat pencarian',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Kost yang pernah kamu buka dari halaman Cari akan tampil di sini.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 16,
                        ),
                        physics: const BouncingScrollPhysics(),
                        itemCount: _riwayatList.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = _riwayatList[index];
                          final name = item['name']?.toString() ?? 'Kost';
                          final location =
                              item['location']?.toString() ?? 'Lhokseumawe';
                          final priceRaw =
                              item['price_per_month'] ?? item['price'] ?? '';
                          final priceText = _formatHarga(priceRaw);
                          final type = item['type']?.toString() ?? '';
                          final subtitleParts = [
                            location,
                            if (priceText.isNotEmpty) priceText,
                            if (type.isNotEmpty) type,
                          ];

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withOpacity(0.03),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        name,
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.black87,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        subtitleParts.join(' • '),
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Color(0xFF64748B),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                OutlinedButton(
                                  onPressed: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (context) =>
                                            DetailPage(kostData: item),
                                      ),
                                    );
                                  },
                                  style: OutlinedButton.styleFrom(
                                    side: const BorderSide(
                                      color: _kPrimaryBlue,
                                      width: 1.2,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: const Text(
                                    'Cari lagi',
                                    style: TextStyle(
                                      color: _kPrimaryBlue,
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => _hapusSatuItem(index),
                                  icon: const Icon(
                                    Icons.close,
                                    size: 18,
                                    color: Color(0xFF94A3B8),
                                  ),
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.only(left: 4),
                                  constraints: const BoxConstraints(),
                                  tooltip: 'Hapus',
                                ),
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
}
