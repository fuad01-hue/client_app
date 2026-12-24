import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'main_screen.dart';

class DetailPembayaranPage extends StatelessWidget {
  final Map<String, dynamic>? paymentData;

  const DetailPembayaranPage({super.key, this.paymentData});

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    final data = paymentData ?? const <String, dynamic>{};
    final kost = data['kost'] is Map
        ? Map<String, dynamic>.from(data['kost'] as Map)
        : (data['kostData'] is Map
            ? Map<String, dynamic>.from(data['kostData'] as Map)
            : <String, dynamic>{});
    final List transactions =
        data['transactions'] is List ? data['transactions'] as List : const [];
    final Map<String, dynamic> trx = transactions.isNotEmpty &&
            transactions.first is Map
        ? Map<String, dynamic>.from(transactions.first as Map)
        : <String, dynamic>{};

    String str(dynamic v) => v == null ? '' : v.toString().trim();
    String firstNonEmpty(List<dynamic> values, {String fallback = '-'}) {
      for (final v in values) {
        final s = str(v);
        if (s.isNotEmpty && s != 'null') return s;
      }
      return fallback;
    }

    int toInt(dynamic v) {
      if (v == null) return 0;
      if (v is num) return v.round();
      final s = v.toString();
      if (s.trim().startsWith('Rp')) {
        return int.tryParse(s.replaceAll(RegExp(r'[^\d]'), '')) ?? 0;
      }
      return double.tryParse(s)?.round() ??
          int.tryParse(s.replaceAll(RegExp(r'[^\d]'), '')) ??
          0;
    }

    String formatRupiah(int nominal) {
      final formatted = nominal.toString().replaceAllMapped(
            RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
            (m) => '${m[1]}.',
          );
      return 'Rp $formatted';
    }

    const bulan = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    String formatTanggal(String raw, {bool withTime = false}) {
      final dt = DateTime.tryParse(raw)?.toLocal();
      if (dt == null) return raw;
      final base = '${dt.day} ${bulan[dt.month - 1]} ${dt.year}';
      if (!withTime) return base;
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$base, $hh:$mm';
    }

    // ID Transaksi: transactions[0].order_id -> order_id -> #AYOKOST-{id}
    final bookingId = str(data['id']);
    final idTransaksi = firstNonEmpty(
      [trx['order_id'], data['order_id']],
      fallback: bookingId.isNotEmpty ? '#AYOKOST-$bookingId' : '-',
    );

    // Tanggal / waktu
    final createdAt = str(data['created_at']);
    final masuk = firstNonEmpty([data['tanggal_masuk'], data['start_date']],
        fallback: '');
    final keluar = firstNonEmpty([data['tanggal_keluar'], data['end_date']],
        fallback: '');
    final String tanggal;
    if (createdAt.isNotEmpty) {
      tanggal = formatTanggal(
        firstNonEmpty([trx['paid_at'], createdAt]),
        withTime: true,
      );
    } else if (masuk.isNotEmpty) {
      tanggal = keluar.isNotEmpty
          ? '${formatTanggal(masuk)} - ${formatTanggal(keluar)}'
          : formatTanggal(masuk);
    } else {
      tanggal = '-';
    }
    final periodeSewa = masuk.isNotEmpty
        ? (keluar.isNotEmpty
            ? '${formatTanggal(masuk)} - ${formatTanggal(keluar)}'
            : formatTanggal(masuk))
        : '-';

    final metodePembayaran = firstNonEmpty([
      data['metode_pembayaran'],
      data['payment_method'],
      trx['payment_method'],
      data['metodePembayaran'],
    ]);

    // Status: lunas / menunggu_bayar / selesai / dibatalkan
    final rawStatus = firstNonEmpty(
      [data['status_raw'], data['status']],
      fallback: '',
    ).toLowerCase();
    final String status;
    if (rawStatus.contains('lunas') || rawStatus.contains('paid')) {
      status = 'Lunas';
    } else if (rawStatus.contains('selesai') ||
        rawStatus.contains('complete')) {
      status = 'Selesai';
    } else if (rawStatus.contains('batal') || rawStatus.contains('cancel')) {
      status = 'Dibatalkan';
    } else if (rawStatus.isNotEmpty) {
      status = 'Menunggu Bayar';
    } else {
      status = '-';
    }
    final Color statusBg;
    final Color statusFg;
    switch (status) {
      case 'Lunas':
      case 'Selesai':
        statusBg = const Color(0xFFDCFCE7);
        statusFg = const Color(0xFF14532D);
        break;
      case 'Dibatalkan':
        statusBg = const Color(0xFFFEE2E2);
        statusFg = const Color(0xFFDC2626);
        break;
      default:
        statusBg = const Color(0xFFFEF3C7);
        statusFg = const Color(0xFFD97706);
    }

    final namaKos = firstNonEmpty([
      kost['name'],
      kost['nama'],
      data['nama_kos'],
      data['title'],
      data['namaKos'],
    ]);

    final penyewa = firstNonEmpty([
      data['tenant_name'],
      data['nama_penyewa'],
      data['penyewa'],
      currentUser?.displayName,
      currentUser?.email,
    ]);

    final alamat = firstNonEmpty([kost['address'], kost['alamat']],
        fallback: '');
    final kota = str(kost['city']);
    final lokasi = alamat.isNotEmpty && kota.isNotEmpty
        ? '$alamat, $kota'
        : firstNonEmpty([alamat, kota, data['lokasi']]);

    // Tipe sewa & durasi
    final tipeRaw = firstNonEmpty([data['tipe_sewa'], data['tipeSewa']],
        fallback: '').toLowerCase();
    final durasi = toInt(data['durasi']) > 0
        ? toInt(data['durasi'])
        : toInt(data['durasi_bulan']);
    final String tipeSewa;
    if (tipeRaw.isEmpty) {
      tipeSewa = '-';
    } else {
      final label = tipeRaw == 'harian'
          ? 'Harian'
          : tipeRaw == 'mingguan'
              ? 'Mingguan'
              : 'Bulanan';
      final unit = tipeRaw == 'harian'
          ? 'Hari'
          : tipeRaw == 'mingguan'
              ? 'Minggu'
              : 'Bulan';
      tipeSewa = durasi > 0 ? '$label \u2022 $durasi $unit' : label;
    }

    final biayaLayanan = firstNonEmpty([data['biayaLayanan']],
        fallback: 'Gratis');

    // Total bayar
    int totalInt = 0;
    for (final v in [
      data['total_harga'],
      data['total_biaya'],
      trx['amount'],
      data['amount'],
      data['monthly_price'],
    ]) {
      final n = toInt(v);
      if (n > 0) {
        totalInt = n;
        break;
      }
    }
    final totalBayar = totalInt > 0 ? formatRupiah(totalInt) : '-';

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FC),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            // ==========================================
            // HEADER BIRU MELENGKUNG DENGAN TOMBOL KEMBALI
            // ==========================================
            Container(
              width: double.infinity,
              padding: EdgeInsets.only(
                top: MediaQuery.paddingOf(context).top + 12,
                bottom: 22,
                left: 16,
                right: 16,
              ),
              decoration: const ShapeDecoration(
                gradient: RadialGradient(
                  center: Alignment(0.50, 0.51),
                  radius: 1.42,
                  colors: [Color(0xFF59B4FF), Color(0xFF1681FB)],
                ),
                shape: RoundedRectangleBorder(
                  side: BorderSide(
                    width: 1,
                    color: Color(0xFF2FA9FD),
                  ),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(28),
                    bottomRight: Radius.circular(28),
                  ),
                ),
              ),
              child: Row(
                children: [
                  InkWell(
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(20),
                    child: const Padding(
                      padding: EdgeInsets.all(8.0),
                      child: Icon(
                        Icons.arrow_back_ios_new,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Detail Pembayaran',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontFamily: 'Poppins', 
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  // Placeholder penyeimbang agar judul tetap berada persis di tengah
                  const SizedBox(width: 36),
                ],
              ),
            ),

            // ==========================================
            // KONTEN UTAMA (SCROLLABLE)
            // ==========================================
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
                child: Column(
                  children: [
                    const SizedBox(height: 8),

                    // IKON CENTANG SUKSES
                    Container(
                      width: 76,
                      height: 76,
                      decoration: const BoxDecoration(
                        color: Color(0xFF2FA9FD),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: Color(0xFFF4F7FC),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            color: Color(0xFF2FA9FD),
                            size: 40,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // JUDUL STATUS PEMBAYARAN
                    Text(
                      'Pembayaran Berhasil',
                      style: TextStyle(fontFamily: 'Poppins', 
                        color: Colors.black,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // WAKTU TRANSAKSI
                    Text(
                      tanggal,
                      style: TextStyle(fontFamily: 'Poppins', 
                        color: const Color(0xFF797979),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ==========================================
                    // KARTU RINCIAN PEMBAYARAN
                    // ==========================================
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.06),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildDetailRow(label: 'ID Transaksi', value: idTransaksi),
                          const SizedBox(height: 12),
                          _buildDetailRow(label: 'Metode Pembayaran', value: metodePembayaran),
                          const SizedBox(height: 12),
                          
                          // Baris Status dengan badge hijau 'Lunas'
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Status',
                                style: TextStyle(fontFamily: 'Poppins', 
                                  color: const Color(0xFF797979),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                                decoration: BoxDecoration(
                                  color: statusBg,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  status,
                                  style: TextStyle(fontFamily: 'Poppins', 
                                    color: statusFg,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 14),
                          const Divider(color: Color(0xFFE5E7EB), thickness: 1, height: 1),
                          const SizedBox(height: 14),

                          _buildDetailRow(label: 'Nama Kos', value: namaKos),
                          const SizedBox(height: 12),
                          _buildDetailRow(label: 'Penyewa', value: penyewa),
                          const SizedBox(height: 12),
                          _buildDetailRow(label: 'Lokasi', value: lokasi),
                          const SizedBox(height: 12),
                          _buildDetailRow(label: 'Tipe Sewa', value: tipeSewa),
                          const SizedBox(height: 12),
                          _buildDetailRow(label: 'Periode Sewa', value: periodeSewa),
                          const SizedBox(height: 12),
                          _buildDetailRow(label: 'Biaya Layanan', value: biayaLayanan),

                          const SizedBox(height: 14),
                          const Divider(color: Color(0xFFE5E7EB), thickness: 1, height: 1),
                          const SizedBox(height: 14),

                          // Baris Total Bayar
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Total Bayar',
                                style: TextStyle(fontFamily: 'Poppins', 
                                  color: Colors.black,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                totalBayar,
                                style: TextStyle(fontFamily: 'Poppins', 
                                  color: Colors.black,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),

            // ==========================================
            // TOMBOL KEMBALI KE BERANDA (BOTTOM BAR)
            // ==========================================
            Container(
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                MediaQuery.paddingOf(context).bottom > 0
                    ? MediaQuery.paddingOf(context).bottom + 10
                    : 16,
              ),
              child: SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (context) => const MainScreen()),
                      (route) => false,
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2FA9FD),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: Text(
                    'Kembali ke Beranda',
                    style: TextStyle(fontFamily: 'Poppins', 
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow({required String label, required String value}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontFamily: 'Poppins', 
            color: const Color(0xFF797979),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          textAlign: TextAlign.right,
          style: TextStyle(fontFamily: 'Poppins', 
            color: const Color(0xFF797979),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
