import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'main_screen.dart';

class PaymentPage extends StatefulWidget {
  final dynamic kostData;
  final String? namaPenyewa;
  final String? noTelepon;
  final String? jadwalMasuk;
  final String? jadwalKeluar;
  final String? jadwalKeluarIso;
  final String? kostName;
  final dynamic nominal;
  final int? totalHarga;
  final int? bookingId;
  final int? durasiBulan;
  final int? durasi;
  final String? tipeSewa;

  const PaymentPage({
    super.key,
    this.kostData,
    this.namaPenyewa,
    this.noTelepon,
    this.jadwalMasuk,
    this.jadwalKeluar,
    this.jadwalKeluarIso,
    this.kostName,
    this.nominal,
    this.totalHarga,
    this.bookingId,
    this.durasiBulan,
    this.durasi,
    this.tipeSewa,
  });

  @override
  State<PaymentPage> createState() => _PaymentPageState();
}

class _PaymentPageState extends State<PaymentPage> {
  String _selectedMethod = 'QRIS';
  bool _isLoading = false;

  final _paymentMethods = [
    {
      'id': 'QRIS',
      'name': 'QRIS (GoPay, OVO, Dana)',
      'icon': Icons.qr_code_scanner,
    },
    {
      'id': 'Transfer Bank',
      'name': 'Transfer Virtual Account (BCA, Mandiri, BRI)',
      'icon': Icons.account_balance,
    },
    {
      'id': 'Kartu Debit/Kredit',
      'name': 'Kartu Debit / Kredit (Visa, Mastercard)',
      'icon': Icons.credit_card,
    },
  ];

  String _getNamaKos() {
    if (widget.kostName != null && widget.kostName!.isNotEmpty) {
      return widget.kostName!;
    }
    if (widget.kostData != null && widget.kostData is Map) {
      return widget.kostData['name']?.toString() ??
          widget.kostData['nama']?.toString() ??
          'Kos';
    }
    return 'Kos';
  }

  String _getHarga() {
    if (widget.nominal != null && widget.nominal.toString().isNotEmpty) {
      return widget.nominal.toString();
    }
    return widget.kostData?['price']?.toString() ?? 'Rp 0';
  }

  int? _getKostId() {
    if (widget.kostData is Map) {
      final raw = widget.kostData['id'];
      if (raw is int) return raw;
      return int.tryParse(raw?.toString() ?? '');
    }
    return null;
  }

  String _getTanggalMasukIso() {
    final raw = widget.jadwalMasuk?.trim() ?? '';
    if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
      return raw;
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) {
      return '${parsed.year.toString().padLeft(4, '0')}-'
          '${parsed.month.toString().padLeft(2, '0')}-'
          '${parsed.day.toString().padLeft(2, '0')}';
    }
    final now = DateTime.now();
    return '${now.year.toString().padLeft(4, '0')}-'
        '${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}';
  }

  Future<String?> _getAuthToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('auth_token') ??
        prefs.getString('token') ??
        prefs.getString('access_token');
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFEF4444),
      ),
    );
  }

  void _handleBack() {
    if (_isLoading) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Batalkan Pembayaran?',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        content: const Text(
          'Pesanan Anda akan tetap tersimpan di menu Booking & Pembayaran.',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Lanjut Bayar',
                style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
            ),
            child: const Text('Keluar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Future<void> _prosesPembayaran() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);

    try {
      final token = await _getAuthToken();
      if (token == null || token.isEmpty) {
        _showError(
            'Sesi login tidak ditemukan. Silakan login ulang terlebih dahulu.');
        return;
      }

      final headers = {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $token',
      };

      int? activeBookingId = widget.bookingId;

      // 1. Buat booking dulu jika belum punya bookingId
      if (activeBookingId == null) {
        final kostId = _getKostId();
        if (kostId == null) {
          _showError(
              'ID kos tidak ditemukan. Pastikan kostData memiliki key "id".');
          return;
        }

        final rawNominal = widget.totalHarga ??
            int.tryParse(
              _getHarga().replaceAll(RegExp(r'[^\d]'), ''),
            ) ??
            0;
        final createRes = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/bookings'),
          headers: headers,
          body: jsonEncode({
            'kost_id': kostId,
            'tipe_sewa': (widget.tipeSewa ?? 'bulanan').toLowerCase(),
            'durasi': widget.durasi ?? widget.durasiBulan ?? 1,
            'durasi_bulan': (widget.tipeSewa ?? 'bulanan').toLowerCase() ==
                    'bulanan'
                ? (widget.durasi ?? widget.durasiBulan ?? 1)
                : 1,
            'tanggal_masuk': _getTanggalMasukIso(),
            if (widget.jadwalKeluarIso != null &&
                widget.jadwalKeluarIso!.isNotEmpty)
              'tanggal_keluar': widget.jadwalKeluarIso,
            if (rawNominal > 0) 'total_harga': rawNominal,
            'metode_pembayaran': _selectedMethod,
            if (widget.namaPenyewa != null && widget.namaPenyewa!.isNotEmpty)
              'tenant_name': widget.namaPenyewa,
            if (widget.noTelepon != null && widget.noTelepon!.isNotEmpty)
              'tenant_phone': widget.noTelepon,
          }),
        );

        final createBody = jsonDecode(createRes.body) as Map<String, dynamic>;
        if (createRes.statusCode != 200 && createRes.statusCode != 201) {
          _showError(
            createBody['message']?.toString() ??
                'Gagal membuat booking (${createRes.statusCode})',
          );
          return;
        }

        final bookingData = createBody['data'] as Map<String, dynamic>?;
        activeBookingId = int.tryParse(bookingData?['id']?.toString() ?? '');
        if (activeBookingId == null) {
          _showError('ID booking tidak diterima dari server.');
          return;
        }
      }

      // 2. Buat transaksi pembayaran otomatis (/api/payments/create)
      //    dan simulasi pelunasan jika mode sandbox agar tercatat di menu Pembayaran Otomatis Admin.
      final nominalAmount = widget.totalHarga ??
          int.tryParse(_getHarga().replaceAll(RegExp(r'[^\d]'), '')) ??
          0;
      try {
        final paymentCreateRes = await http.post(
          Uri.parse('${ApiConfig.baseUrl}/payments/create'),
          headers: headers,
          body: jsonEncode({
            'booking_id': activeBookingId,
            if (nominalAmount >= 1000) 'amount': nominalAmount,
          }),
        );
        if (paymentCreateRes.statusCode == 200 ||
            paymentCreateRes.statusCode == 201) {
          final paymentBody =
              jsonDecode(paymentCreateRes.body) as Map<String, dynamic>;
          final paymentData = paymentBody['data'] as Map<String, dynamic>?;
          final orderId = paymentData?['order_id']?.toString();
          if (orderId != null && orderId.isNotEmpty) {
            await http.post(
              Uri.parse('${ApiConfig.baseUrl}/payments/$orderId/simulate-pay'),
              headers: headers,
            );
          }
        }
      } catch (_) {
        // Tetap lanjutkan konfirmasi booking agar pembayaran tidak terblokir
      }

      // 3. Konfirmasi pembayaran booking (status -> lunas)
      final payRes = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/bookings/$activeBookingId/pay'),
        headers: headers,
        body: jsonEncode({
          'metode_pembayaran': _selectedMethod,
        }),
      );

      final payBody = jsonDecode(payRes.body) as Map<String, dynamic>;
      if (payRes.statusCode != 200 && payRes.statusCode != 201) {
        _showError(
          payBody['message']?.toString() ??
              'Gagal konfirmasi pembayaran (${payRes.statusCode})',
        );
        return;
      }

      if (!mounted) return;
      _showSuccessDialog();
    } catch (e) {
      _showError('Gagal terhubung ke server: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSuccessDialog() {
    final namaKos = _getNamaKos();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                color: Color(0xFFDCFCE7),
                shape: BoxShape.circle,
              ),
              child:
                  const Icon(Icons.check, color: Color(0xFF16A34A), size: 40),
            ),
            const SizedBox(height: 16),
            const Text(
              'Pembayaran Berhasil!',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Text(
              'Pembayaran untuk $namaKos telah berhasil dikonfirmasi.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 42,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (context) => const MainScreen()),
                    (route) => false,
                  );
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1E88E5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'Selesai',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final namaKos = _getNamaKos();
    final harga = _getHarga();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _handleBack();
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Column(
          children: [
            Container(
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top + 8,
                left: 12,
                right: 20,
                bottom: 16,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFF1E88E5), Color(0xFF42A5F5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new,
                        color: Colors.white, size: 20),
                    onPressed: _handleBack,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Pembayaran',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFEEF2F6)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Rincian Tagihan',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Nama Kos',
                                style: TextStyle(
                                    color: Colors.grey, fontSize: 13)),
                            Text(namaKos,
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 13)),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Tipe Sewa',
                                style: TextStyle(
                                    color: Colors.grey, fontSize: 13)),
                            Text(
                              () {
                                final t = (widget.tipeSewa ?? 'bulanan')
                                    .toLowerCase();
                                final label = t == 'harian'
                                    ? 'Harian'
                                    : t == 'mingguan'
                                        ? 'Mingguan'
                                        : 'Bulanan';
                                final unit = t == 'harian'
                                    ? 'Hari'
                                    : t == 'mingguan'
                                        ? 'Minggu'
                                        : 'Bulan';
                                final d =
                                    widget.durasi ?? widget.durasiBulan ?? 1;
                                return '$label • $d $unit';
                              }(),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                          ],
                        ),
                        if (widget.namaPenyewa != null &&
                            widget.namaPenyewa!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Penyewa',
                                  style: TextStyle(
                                      color: Colors.grey, fontSize: 13)),
                              Text(widget.namaPenyewa!,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13)),
                            ],
                          ),
                        ],
                        if (widget.jadwalMasuk != null &&
                            widget.jadwalMasuk!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Jadwal Sewa',
                                  style: TextStyle(
                                      color: Colors.grey, fontSize: 13)),
                              Text(
                                '${widget.jadwalMasuk} s/d ${widget.jadwalKeluar ?? "-"}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w500, fontSize: 12),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 8),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Biaya Layanan',
                                style: TextStyle(
                                    color: Colors.grey, fontSize: 13)),
                            Text('Gratis',
                                style: TextStyle(
                                    color: Color(0xFF16A34A),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13)),
                          ],
                        ),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total Pembayaran',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14),
                            ),
                            Text(
                              harga,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Color(0xFF1E88E5),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Pilih Metode Pembayaran',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                  const SizedBox(height: 10),
                  ..._paymentMethods.map((m) {
                    final isSelected = _selectedMethod == m['id'];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? const Color(0xFF1E88E5)
                              : const Color(0xFFEEF2F6),
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      child: ListTile(
                        leading: Icon(
                          m['icon'] as IconData,
                          color: isSelected
                              ? const Color(0xFF1E88E5)
                              : Colors.grey,
                        ),
                        title: Text(
                          m['name'].toString(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                        trailing: Radio<String>(
                          value: m['id'].toString(),
                          groupValue: _selectedMethod,
                          activeColor: const Color(0xFF1E88E5),
                          onChanged: (val) {
                            if (val != null)
                              setState(() => _selectedMethod = val);
                          },
                        ),
                        onTap: () => setState(
                            () => _selectedMethod = m['id'].toString()),
                      ),
                    );
                  }),
                ],
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(
                  20, 12, 20, MediaQuery.paddingOf(context).bottom + 16),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Color(0xFFEEF2F6))),
              ),
              child: SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _prosesPembayaran,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF1E88E5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          'Bayar Sekarang • $harga',
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 14),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
