import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'api_config.dart';

class CekOngkirPage extends StatefulWidget {
  final String? initialDestinationHint;

  const CekOngkirPage({super.key, this.initialDestinationHint});

  @override
  State<CekOngkirPage> createState() => _CekOngkirPageState();
}

class _CekOngkirPageState extends State<CekOngkirPage> {
  static const Color _kPrimaryBlue = Color(0xFF1E88E5);

  final TextEditingController _weightController =
      TextEditingController(text: '5');

  List<Map<String, dynamic>> _cities = [];
  String? _originCityId;
  String? _destinationCityId;
  String _selectedCourier = 'jne';

  bool _isLoadingCities = true;
  bool _isCalculating = false;
  String? _error;
  List<Map<String, dynamic>> _results = [];

  final List<Map<String, String>> _couriers = const [
    {'code': 'jne', 'label': 'JNE'},
    {'code': 'pos', 'label': 'POS Indonesia'},
    {'code': 'tiki', 'label': 'TIKI'},
  ];

  @override
  void initState() {
    super.initState();
    _fetchCities();
  }

  @override
  void dispose() {
    _weightController.dispose();
    super.dispose();
  }

  Future<void> _fetchCities() async {
    setState(() {
      _isLoadingCities = true;
      _error = null;
    });

    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/shipping/cities'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(ApiConfig.timeout);

      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final decoded = jsonDecode(response.body);
      final List rawList =
          decoded is List ? decoded : (decoded['data'] as List? ?? []);
      final parsed = rawList
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      if (!mounted) return;
      setState(() {
        _cities = parsed;
        if (_cities.isNotEmpty) {
          _originCityId = _cities.first['city_id']?.toString();
          _destinationCityId = _cities.length > 1
              ? _cities[1]['city_id']?.toString()
              : _originCityId;

          final hint = widget.initialDestinationHint?.toLowerCase() ?? '';
          if (hint.isNotEmpty) {
            for (final c in _cities) {
              final cityName = (c['city_name'] ?? '').toString().toLowerCase();
              if (cityName.isNotEmpty && hint.contains(cityName)) {
                _destinationCityId = c['city_id']?.toString();
                break;
              }
            }
          }
        }
        _isLoadingCities = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingCities = false;
        _error = 'Gagal memuat daftar kota: $e';
      });
    }
  }

  Future<void> _calculateCost() async {
    FocusScope.of(context).unfocus();
    if (_originCityId == null || _destinationCityId == null) {
      setState(() => _error = 'Pilih kota asal dan kota tujuan terlebih dahulu');
      return;
    }

    final kg = double.tryParse(_weightController.text.trim().replaceAll(',', '.'));
    if (kg == null || kg <= 0) {
      setState(() => _error = 'Masukkan berat barang yang valid (kg)');
      return;
    }

    final weightGram = (kg * 1000).round().clamp(100, 1000000);

    setState(() {
      _isCalculating = true;
      _error = null;
      _results = [];
    });

    try {
      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/shipping/cost'),
            headers: const {
              'Accept': 'application/json',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'origin': _originCityId,
              'destination': _destinationCityId,
              'weight': weightGram,
              'courier': _selectedCourier,
            }),
          )
          .timeout(ApiConfig.timeout);

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode != 200) {
        throw Exception(
          decoded['message']?.toString() ?? 'HTTP ${response.statusCode}',
        );
      }

      final List dataList = decoded['data'] as List? ?? [];
      final services = <Map<String, dynamic>>[];

      for (final courierItem in dataList) {
        if (courierItem is! Map) continue;
        final courierName =
            (courierItem['name'] ?? courierItem['code'] ?? _selectedCourier)
                .toString();
        final costs = courierItem['costs'] as List? ?? [];
        for (final costItem in costs) {
          if (costItem is! Map) continue;
          final costDetails = costItem['cost'] as List? ?? [];
          final firstCost =
              costDetails.isNotEmpty && costDetails.first is Map
                  ? Map<String, dynamic>.from(costDetails.first as Map)
                  : <String, dynamic>{};

          services.add({
            'courier': courierName,
            'service': (costItem['service'] ?? '-').toString(),
            'description': (costItem['description'] ?? '').toString(),
            'value': int.tryParse((firstCost['value'] ?? 0).toString()) ?? 0,
            'etd': (firstCost['etd'] ?? '-').toString(),
          });
        }
      }

      if (!mounted) return;
      setState(() {
        _results = services;
        _isCalculating = false;
        if (services.isEmpty) {
          _error = 'Tidak ada layanan ekspedisi tersedia untuk rute ini.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isCalculating = false;
        _error = 'Gagal menghitung ongkir: $e';
      });
    }
  }

  String _formatRupiah(int value) {
    final str = value.toString();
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text(
          'Cek Ongkir Pindahan',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
        ),
        backgroundColor: _kPrimaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: _isLoadingCities
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Estimasi Ongkir Barang Pindahan',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Kota Asal',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: _originCityId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        items: _cities.map((c) {
                          final id = c['city_id']?.toString() ?? '';
                          final name =
                              '${c['city_name'] ?? ''} (${c['province'] ?? ''})';
                          return DropdownMenuItem<String>(
                            value: id,
                            child: Text(
                              name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          );
                        }).toList(),
                        onChanged: (val) => setState(() => _originCityId = val),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Kota Tujuan',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF475569),
                        ),
                      ),
                      const SizedBox(height: 6),
                      DropdownButtonFormField<String>(
                        initialValue: _destinationCityId,
                        isExpanded: true,
                        decoration: InputDecoration(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        items: _cities.map((c) {
                          final id = c['city_id']?.toString() ?? '';
                          final name =
                              '${c['city_name'] ?? ''} (${c['province'] ?? ''})';
                          return DropdownMenuItem<String>(
                            value: id,
                            child: Text(
                              name,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13.5),
                            ),
                          );
                        }).toList(),
                        onChanged: (val) =>
                            setState(() => _destinationCityId = val),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Berat Barang (kg)',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: _weightController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: 'Contoh: 5',
                                    suffixText: 'kg',
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 12,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Kurir',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                DropdownButtonFormField<String>(
                                  initialValue: _selectedCourier,
                                  isExpanded: true,
                                  decoration: InputDecoration(
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  items: _couriers.map((c) {
                                    return DropdownMenuItem<String>(
                                      value: c['code'],
                                      child: Text(
                                        c['label']!,
                                        style: const TextStyle(fontSize: 13.5),
                                      ),
                                    );
                                  }).toList(),
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _selectedCourier = val);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: _isCalculating ? null : _calculateCost,
                          icon: _isCalculating
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.local_shipping_outlined),
                          label: Text(
                            _isCalculating
                                ? 'Menghitung...'
                                : 'Cek Estimasi Ongkir',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kPrimaryBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECACA)),
                    ),
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: Color(0xFFDC2626),
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
                if (_results.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  const Text(
                    'Hasil Estimasi Ongkir',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 10),
                  ..._results.map(
                    (item) => Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: _kPrimaryBlue.withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.inventory_2_outlined,
                              color: _kPrimaryBlue,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${item['courier']} - ${item['service']}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                if ((item['description'] ?? '')
                                    .toString()
                                    .isNotEmpty)
                                  Text(
                                    item['description'].toString(),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                const SizedBox(height: 2),
                                Text(
                                  'Estimasi tiba: ${item['etd']}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: Color(0xFF059669),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            _formatRupiah(item['value'] as int),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: _kPrimaryBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
