import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'api_config.dart';
import 'services/review_service.dart';

class UlasanSayaPage extends StatefulWidget {
  const UlasanSayaPage({super.key});

  @override
  State<UlasanSayaPage> createState() => _UlasanSayaPageState();
}

class _UlasanSayaPageState extends State<UlasanSayaPage> {
  static const Color _kPrimaryBlue = Color(0xFF157CFD);
  static const Color _kGold = Color(0xFFF59E0B);
  static const Color _kInactiveStar = Color(0xFFCBD5E1);
  static const String _kPrefsKeyBelum = 'ulasan_belum_list_v1';
  static const String _kPrefsKeySudah = 'ulasan_sudah_list_v1';
  static const int _kMaxChars = 300;

  static const List<String> _quickTags = [
    'Kamar bersih',
    'Pemilik ramah',
    'WiFi kencang',
    'Dekat kampus',
    'Tenang & nyaman',
  ];

  static const Map<int, String> _ratingLabels = {
    1: 'Sangat Buruk',
    2: 'Kurang',
    3: 'Cukup',
    4: 'Bagus',
    5: 'Sangat Memuaskan',
  };

  bool _isBelumDiulasTab = true;
  bool _isSubmitting = false;

  int _ratingKos = 0;
  final Set<String> _selectedTags = {};
  final TextEditingController _reviewController = TextEditingController();
  String? _editingReviewId;
  int? _editingBelumIndex;

  List<Map<String, dynamic>> _belumDiulasList = [
    {
      'kost_id': '1',
      'title': 'Kost Mahogani',
      'date': 'Sewa selesai 31 Agu 2026',
      'image': 'assets/Kost-Mahogani.png',
    },
  ];

  List<Map<String, dynamic>> _sudahDiulasList = [];

  @override
  void initState() {
    super.initState();
    _reviewController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadSavedReviews();
  }

  @override
  void dispose() {
    _reviewController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedReviews() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedBelum = prefs.getString(_kPrefsKeyBelum);
      final savedSudah = prefs.getString(_kPrefsKeySudah);
      final remoteMyReviews = await ReviewService.getMyReviews();
      List<Map<String, dynamic>> remoteKosts = [];
      try {
        final res = await http
            .get(Uri.parse('${ApiConfig.baseUrl}/kosts'))
            .timeout(const Duration(seconds: 6));
        if (res.statusCode == 200) {
          final decoded = jsonDecode(res.body);
          final List rawList = decoded is List
              ? decoded
              : (decoded['data'] as List? ?? []);
          remoteKosts = rawList
              .whereType<Map>()
              .map((k) => {
                    'kost_id': (k['id'] ?? '').toString(),
                    'title': (k['name'] ?? 'Kos').toString(),
                    'date': 'Sewa aktif',
                    'image': (k['image_url'] ??
                            k['image'] ??
                            'assets/Kost-Mahogani.png')
                        .toString(),
                  })
              .where((k) => (k['kost_id'] as String).isNotEmpty)
              .toList();
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        if (remoteMyReviews.isNotEmpty) {
          _sudahDiulasList = remoteMyReviews
              .map((r) => {
                    'id': r.id,
                    'kost_id': r.kostId,
                    'title': r.kostName,
                    'date': r.leaseDate ?? r.date,
                    'reviewDate': r.date,
                    'image': r.kostImage ?? 'assets/Kost-Mahogani.png',
                    'rating': r.rating.round(),
                    'comment': r.comment,
                    'tags': r.tags,
                  })
              .toList();
        } else if (savedSudah != null) {
          final decoded = jsonDecode(savedSudah) as List;
          _sudahDiulasList =
              decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }

        if (remoteKosts.isNotEmpty) {
          final reviewedIds = _sudahDiulasList
              .map((e) => (e['kost_id'] ?? '').toString())
              .toSet();
          final pending = remoteKosts
              .where((k) => !reviewedIds.contains(k['kost_id'].toString()))
              .toList();
          if (pending.isNotEmpty) {
            _belumDiulasList = pending;
          }
        } else if (savedBelum != null) {
          final decoded = jsonDecode(savedBelum) as List;
          _belumDiulasList =
              decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      });
    } catch (_) {
      // Gunakan data default jika gagal membaca cache lokal
    }
  }

  Future<void> _persistReviews() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kPrefsKeyBelum, jsonEncode(_belumDiulasList));
      await prefs.setString(_kPrefsKeySudah, jsonEncode(_sudahDiulasList));
    } catch (_) {}
  }

  String _formatToday() {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Agu',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final now = DateTime.now();
    return '${now.day} ${months[now.month - 1]} ${now.year}';
  }

  void _toggleQuickTag(String tag) {
    setState(() {
      final current = _reviewController.text.trim();
      if (_selectedTags.contains(tag)) {
        _selectedTags.remove(tag);
        final updated = current
            .replaceAll(RegExp('(^|,\\s*)${RegExp.escape(tag)}(?=\\s*,|\$)'), '')
            .replaceAll(RegExp(r'^,\s*|,\s*$'), '')
            .replaceAll(RegExp(r',\s*,'), ', ')
            .trim();
        _reviewController.text = updated;
      } else {
        _selectedTags.add(tag);
        if (current.isEmpty) {
          _reviewController.text = tag;
        } else if (!current.toLowerCase().contains(tag.toLowerCase())) {
          final next = '$current, $tag';
          if (next.length <= _kMaxChars) {
            _reviewController.text = next;
          }
        }
      }
      _reviewController.selection = TextSelection.fromPosition(
        TextPosition(offset: _reviewController.text.length),
      );
    });
  }

  Future<void> _kirimUlasan() async {
    if (_ratingKos == 0 || _isSubmitting || _belumDiulasList.isEmpty) return;

    setState(() => _isSubmitting = true);

    final targetIndex =
        (_editingBelumIndex != null && _editingBelumIndex! < _belumDiulasList.length)
            ? _editingBelumIndex!
            : 0;
    final item = _belumDiulasList[targetIndex];
    final savedReview = await ReviewService.submitOrUpdateReview(
      reviewId: _editingReviewId,
      kostId: (item['kost_id'] ?? item['id'] ?? '').toString(),
      kostName: item['title'].toString(),
      rating: _ratingKos,
      comment: _reviewController.text.trim(),
      tags: _selectedTags.toList(),
      kostImage: item['image']?.toString(),
      leaseDate: item['date']?.toString(),
    );

    final newReview = {
      'id': savedReview.id,
      'kost_id': savedReview.kostId,
      'title': item['title'],
      'date': item['date'],
      'reviewDate': savedReview.date,
      'image': item['image'],
      'rating': _ratingKos,
      'comment': _reviewController.text.trim(),
      'tags': _selectedTags.toList(),
    };

    if (!mounted) return;

    setState(() {
      _belumDiulasList.removeAt(targetIndex);
      _sudahDiulasList.insert(0, newReview);
      _ratingKos = 0;
      _selectedTags.clear();
      _reviewController.clear();
      _editingReviewId = null;
      _editingBelumIndex = null;
      _isSubmitting = false;
      _isBelumDiulasTab = false;
    });

    await _persistReviews();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Ulasan berhasil dikirim!'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: _kPrimaryBlue,
      ),
    );
  }

  void _editUlasan(int index) {
    final item = _sudahDiulasList[index];
    setState(() {
      _sudahDiulasList.removeAt(index);
      _belumDiulasList.insert(0, {
        'kost_id': item['kost_id'] ?? '',
        'title': item['title'],
        'date': item['date'],
        'image': item['image'],
      });
      _editingReviewId = item['id']?.toString();
      _ratingKos = (item['rating'] as int?) ?? 0;
      _reviewController.text = item['comment']?.toString() ?? '';
      _selectedTags
        ..clear()
        ..addAll(
          (item['tags'] as List?)?.map((e) => e.toString()) ?? const [],
        );
      _editingBelumIndex = 0;
      _isBelumDiulasTab = true;
    });
    _persistReviews();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FC),
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          // Header Biru Melengkung
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 8,
              left: 12,
              right: 20,
              bottom: 18,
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
                  'Ulasan Saya',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),

          // Tab Segmented Pill
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0).withOpacity(0.65),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildSegmentTab(
                      label: _belumDiulasList.isNotEmpty
                          ? 'Belum diulas (${_belumDiulasList.length})'
                          : 'Belum diulas',
                      isActive: _isBelumDiulasTab,
                      onTap: () => setState(() => _isBelumDiulasTab = true),
                    ),
                  ),
                  Expanded(
                    child: _buildSegmentTab(
                      label: _sudahDiulasList.isNotEmpty
                          ? 'Sudah diulas (${_sudahDiulasList.length})'
                          : 'Sudah diulas',
                      isActive: !_isBelumDiulasTab,
                      onTap: () => setState(() => _isBelumDiulasTab = false),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Konten Tab
          Expanded(
            child: _isBelumDiulasTab ? _buildBelumDiulas() : _buildSudahDiulas(),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentTab({
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isActive ? _kPrimaryBlue : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: _kPrimaryBlue.withOpacity(0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            color: isActive ? Colors.white : const Color(0xFF475569),
            fontWeight: FontWeight.w700,
            fontSize: 12.5,
          ),
        ),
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
              child: Icon(icon, size: 34, color: _kPrimaryBlue.withOpacity(0.7)),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF64748B),
                height: 1.4,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBelumDiulas() {
    if (_belumDiulasList.isEmpty) {
      return _buildEmptyState(
        icon: Icons.rate_review_outlined,
        title: 'Semua kost sudah diulas',
        subtitle:
            'Terima kasih sudah berbagi pengalaman. Ulasanmu sangat membantu pencari kost lainnya.',
      );
    }

    final item = _belumDiulasList.first;
    final canSubmit = _ratingKos > 0 && !_isSubmitting;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      physics: const BouncingScrollPhysics(),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Info Kost
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      item['image'].toString(),
                      width: 62,
                      height: 54,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 62,
                        height: 54,
                        color: const Color(0xFFF1F5F9),
                        child: const Icon(
                          Icons.home_work_outlined,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['title'].toString(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item['date'].toString(),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Rating Bintang Interaktif
              const Text(
                'Bagaimana Pengalamanmu?',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: List.generate(5, (idx) {
                  final starNum = idx + 1;
                  final active = starNum <= _ratingKos;
                  return GestureDetector(
                    onTap: () => setState(() => _ratingKos = starNum),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Icon(
                        active
                            ? Icons.star_rounded
                            : Icons.star_outline_rounded,
                        color: active ? _kGold : _kInactiveStar,
                        size: 35,
                      ),
                    ),
                  );
                }),
              ),
              if (_ratingKos > 0) ...[
                const SizedBox(height: 4),
                Text(
                  _ratingLabels[_ratingKos] ?? '',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: _kGold,
                  ),
                ),
              ],

              const SizedBox(height: 16),

              // Chip Tag Cepat
              const Text(
                'Tag Cepat',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _quickTags.map((tag) {
                  final selected = _selectedTags.contains(tag);
                  return GestureDetector(
                    onTap: () => _toggleQuickTag(tag),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? _kPrimaryBlue.withOpacity(0.12)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: selected
                              ? _kPrimaryBlue
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight:
                              selected ? FontWeight.w600 : FontWeight.w500,
                          color: selected
                              ? _kPrimaryBlue
                              : const Color(0xFF475569),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),

              const SizedBox(height: 16),

              // Kolom Ulasan
              const Text(
                'Ulasan',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF334155),
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _reviewController,
                maxLines: 4,
                maxLength: _kMaxChars,
                style: const TextStyle(
                  fontSize: 13,
                  color: Color(0xFF0F172A),
                ),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: const Color(0xFFF8FAFC),
                  contentPadding: const EdgeInsets.all(12),
                  hintText:
                      'Ceritakan pengalamanmu (mis. kamar bersih dan pemilik ramah)...',
                  hintStyle: const TextStyle(
                    fontSize: 12.5,
                    color: Color(0xFF94A3B8),
                  ),
                  counterText:
                      '${_reviewController.text.length}/$_kMaxChars',
                  counterStyle: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF94A3B8),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide:
                        const BorderSide(color: _kPrimaryBlue, width: 1.4),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Tombol Kirim Ulasan
              SizedBox(
                width: double.infinity,
                height: 44,
                child: ElevatedButton(
                  onPressed: canSubmit ? _kirimUlasan : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _kPrimaryBlue,
                    disabledBackgroundColor: const Color(0xFFE2E8F0),
                    disabledForegroundColor: const Color(0xFF94A3B8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Kirim Ulasan',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                            color: Colors.white,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSudahDiulas() {
    if (_sudahDiulasList.isEmpty) {
      return _buildEmptyState(
        icon: Icons.star_outline_rounded,
        title: 'Belum ada ulasan terkirim',
        subtitle:
            'Ulasan yang sudah kamu kirim akan tampil rapi di halaman ini.',
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
      physics: const BouncingScrollPhysics(),
      itemCount: _sudahDiulasList.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final item = _sudahDiulasList[index];
        final int rating = (item['rating'] as int?) ?? 0;
        final List<String> tags =
            (item['tags'] as List?)?.map((e) => e.toString()).toList() ?? [];
        final comment = item['comment']?.toString() ?? '';
        final reviewDate =
            item['reviewDate']?.toString() ?? item['date']?.toString() ?? '';

        return Container(
          padding: const EdgeInsets.all(16),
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
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      item['image'].toString(),
                      width: 56,
                      height: 48,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        width: 56,
                        height: 48,
                        color: const Color(0xFFF1F5F9),
                        child: const Icon(
                          Icons.home_work_outlined,
                          color: Color(0xFF94A3B8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item['title'].toString(),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          reviewDate,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _editUlasan(index),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text(
                      'Edit Ulasan',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _kPrimaryBlue,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: List.generate(5, (s) {
                  return Icon(
                    s < rating ? Icons.star_rounded : Icons.star_outline_rounded,
                    color: s < rating ? _kGold : _kInactiveStar,
                    size: 20,
                  );
                }),
              ),
              if (tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: tags.map((tag) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: _kPrimaryBlue.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tag,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: _kPrimaryBlue,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              if (comment.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    comment,
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFF334155),
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
