import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'api_config.dart';
import 'booking_page.dart';
import 'cek_ongkir_page.dart';
import 'chat/chat_room_page.dart';
import 'services/chat_service.dart';
import 'services/review_service.dart';

class DetailPage extends StatefulWidget {
  final Map<String, dynamic> kostData;

  const DetailPage({
    super.key,
    required this.kostData,
  });

  @override
  State<DetailPage> createState() => _DetailPageState();
}

class _DetailPageState extends State<DetailPage> {
  static const Color _kPrimaryBlue = Color(0xFF157CFD);
  static const Color _kBackground = Color(0xFFF4F7FC);

  late bool _isFavorite;
  List<Map<String, dynamic>> _recommendations = [];
  List<ReviewModel> _reviews = [];
  bool _isLoadingReviews = true;

  double get _averageRating {
    if (_reviews.isEmpty) return 0.0;
    final sum = _reviews.fold<double>(0, (acc, r) => acc + r.rating);
    return sum / _reviews.length;
  }

  @override
  void initState() {
    super.initState();
    _isFavorite = widget.kostData['isFavorite'] == true ||
        widget.kostData['is_favorite'] == 1 ||
        widget.kostData['is_favorite'] == true;
    _fetchReviews();
    _fetchRecommendations();
  }

  Future<void> _fetchReviews() async {
    final kostId = (widget.kostData['id'] ?? widget.kostData['kost_id'] ?? '')
        .toString();
    final kostName = widget.kostData['name']?.toString();
    final loaded =
        await ReviewService.getKostReviews(kostId, kostName: kostName);
    if (!mounted) return;
    setState(() {
      _reviews = loaded;
      _isLoadingReviews = false;
    });
  }

  Future<void> _fetchRecommendations() async {
    try {
      final response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}/kosts'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 6));

      if (response.statusCode != 200) return;

      final decoded = jsonDecode(response.body);
      final List rawList =
          decoded is List ? decoded : (decoded['data'] as List? ?? []);

      final currentId = widget.kostData['id']?.toString();
      final currentName = widget.kostData['name']?.toString().trim().toLowerCase();

      final filtered = rawList
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((item) {
        final itemId = item['id']?.toString();
        final itemName = item['name']?.toString().trim().toLowerCase();
        if (currentId != null && currentId.isNotEmpty && itemId != null) {
          return itemId != currentId;
        }
        return itemName != currentName;
      }).toList();

      if (mounted) {
        setState(() {
          _recommendations = filtered;
        });
      }
    } catch (_) {
      // Abaikan jika gagal mengambil rekomendasi
    }
  }

  Future<void> _openGoogleMaps(String lokasiText) async {
    final lat = double.tryParse(
      (widget.kostData['latitude'] ?? widget.kostData['lat'] ?? '').toString(),
    );
    final lng = double.tryParse(
      (widget.kostData['longitude'] ?? widget.kostData['lng'] ?? '').toString(),
    );

    final Uri mapsUri;
    if (lat != null && lng != null && (lat != 0 || lng != 0)) {
      mapsUri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
      );
    } else {
      final fallbackQuery = lokasiText.trim().isNotEmpty
          ? lokasiText.trim()
          : (widget.kostData['name']?.toString() ?? 'Kost');
      mapsUri = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(fallbackQuery)}',
      );
    }

    try {
      final launched = await launchUrl(
        mapsUri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak dapat membuka Google Maps')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak dapat membuka Google Maps')),
        );
      }
    }
  }

  String _getFallbackAssetFor(Map<String, dynamic> data) {
    final existing = data['image']?.toString() ?? '';
    if (existing.isNotEmpty && existing.startsWith('assets/')) {
      return existing;
    }
    final name = (data['name']?.toString() ?? '').toLowerCase();
    if (name.contains('mahogani')) return 'assets/Kost-Mahogani.png';
    if (name.contains('mahanti') || name.contains('mahonti')) {
      return 'assets/Kost-mahonti.png';
    }
    return 'assets/Kost-meranti.png';
  }

  void _showAllReviewsSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (_, scrollController) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFCBD5E1),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Semua Ulasan',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _reviews.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, index) =>
                          _buildReviewCard(_reviews[index]),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildReviewCard(ReviewModel review) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: _kPrimaryBlue.withOpacity(0.12),
                child: Text(
                  review.initials,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: _kPrimaryBlue,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      review.userName,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        ...List.generate(5, (i) {
                          final starVal = i + 1;
                          IconData icon;
                          if (review.rating >= starVal) {
                            icon = Icons.star_rounded;
                          } else if (review.rating >= starVal - 0.5) {
                            icon = Icons.star_half_rounded;
                          } else {
                            icon = Icons.star_border_rounded;
                          }
                          return Icon(
                            icon,
                            size: 14,
                            color: const Color(0xFFF59E0B),
                          );
                        }),
                        const SizedBox(width: 6),
                        Text(
                          review.date,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (review.tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: review.tags
                  .map(
                    (tag) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: _kPrimaryBlue.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        tag,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: _kPrimaryBlue,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (review.comment.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              review.comment,
              style: const TextStyle(
                fontSize: 12.5,
                color: Color(0xFF475569),
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRecommendationCard(
    BuildContext context,
    Map<String, dynamic> item,
  ) {
    final imageUrl = _resolveImageUrl(item);
    final fallbackAsset = _getFallbackAssetFor(item);
    final name = item['name']?.toString() ?? 'Kost';
    final type = (item['type']?.toString().trim().isNotEmpty == true)
        ? item['type'].toString().trim()
        : 'Umum';
    final city = (item['city'] ?? item['kota'])?.toString().trim() ?? '';
    final address =
        (item['address'] ?? item['alamat'] ?? item['lokasi'])?.toString().trim() ??
            '';
    final loc = address.isNotEmpty && city.isNotEmpty
        ? '$address, $city'
        : (city.isNotEmpty
            ? city
            : (address.isNotEmpty
                ? address
                : (item['location']?.toString() ?? '')));
    final price = _formatRupiah(item['price_per_month'] ?? item['price']);

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => DetailPage(kostData: item),
          ),
        );
      },
      child: Container(
        width: 210,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 112,
                width: double.infinity,
                child: _buildHeroImage(imageUrl, fallbackAsset, 112),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _kPrimaryBlue.withOpacity(0.10),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                type,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: _kPrimaryBlue,
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  size: 12.5,
                  color: Color(0xFF64748B),
                ),
                const SizedBox(width: 2),
                Expanded(
                  child: Text(
                    loc,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
            const Spacer(),
            RichText(
              text: TextSpan(
                children: [
                  TextSpan(
                    text: price,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: _kPrimaryBlue,
                    ),
                  ),
                  const TextSpan(
                    text: ' / bln',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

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
    final existing = widget.kostData['image']?.toString() ?? '';
    if (existing.isNotEmpty && existing.startsWith('assets/')) {
      return existing;
    }
    final name = (widget.kostData['name']?.toString() ?? '').toLowerCase();
    if (name.contains('mahogani')) return 'assets/Kost-Mahogani.png';
    if (name.contains('mahanti') || name.contains('mahonti')) {
      return 'assets/Kost-mahonti.png';
    }
    return 'assets/Kost-meranti.png';
  }

  List<String> _parseFacilities(dynamic raw) {
    if (raw is List) {
      final list = raw
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (list.isNotEmpty) return list;
    }
    if (raw is String && raw.trim().isNotEmpty) {
      final list = raw
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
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
      'WiFi',
    ];
  }

  IconData _facilityIcon(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('ac')) return Icons.ac_unit;
    if (lower.contains('wifi') || lower.contains('wi-fi')) return Icons.wifi;
    if (lower.contains('kamar mandi')) return Icons.bathtub_outlined;
    if (lower.contains('parkir')) return Icons.two_wheeler;
    if (lower.contains('cctv')) return Icons.videocam_outlined;
    return Icons.check_circle_outline;
  }

  void _showFullscreenGallery(
    BuildContext context,
    List<String> photos,
    int initialIndex,
  ) {
    final pageController = PageController(initialPage: initialIndex);
    int currentIndex = initialIndex;

    showDialog(
      context: context,
      barrierColor: Colors.black.withOpacity(0.95),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: EdgeInsets.zero,
              child: Stack(
                children: [
                  PageView.builder(
                    controller: pageController,
                    itemCount: photos.length,
                    onPageChanged: (index) {
                      setDialogState(() => currentIndex = index);
                    },
                    itemBuilder: (_, index) {
                      final photo = photos[index];
                      return Center(
                        child: InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: photo.startsWith('http')
                              ? Image.network(
                                  photo,
                                  fit: BoxFit.contain,
                                  loadingBuilder: (context, child, progress) {
                                    if (progress == null) return child;
                                    return const Center(
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white70,
                                      ),
                                    );
                                  },
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.image_not_supported_outlined,
                                    color: Colors.white54,
                                    size: 48,
                                  ),
                                )
                              : Image.asset(
                                  photo,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.image_not_supported_outlined,
                                    color: Colors.white54,
                                    size: 48,
                                  ),
                                ),
                        ),
                      );
                    },
                  ),
                  // Tombol tutup (X) bulat di pojok kanan atas
                  Positioned(
                    top: MediaQuery.paddingOf(ctx).top + 12,
                    right: 16,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(ctx),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.18),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  // Indikator angka foto di bawah
                  Positioned(
                    bottom: MediaQuery.paddingOf(ctx).bottom + 24,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.55),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${currentIndex + 1} dari ${photos.length}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    ).whenComplete(pageController.dispose);
  }

  Widget _buildRoomGalleryImage(String source) {
    Widget errorPlaceholder() => Container(
          color: const Color(0xFFF1F5F9),
          alignment: Alignment.center,
          child: const Icon(
            Icons.bed_outlined,
            color: Color(0xFF94A3B8),
            size: 36,
          ),
        );

    if (source.startsWith('http')) {
      return Image.network(
        source,
        fit: BoxFit.contain,
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return Container(
            color: const Color(0xFFF1F5F9),
            alignment: Alignment.center,
            child: const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _kPrimaryBlue,
              ),
            ),
          );
        },
        errorBuilder: (_, __, ___) => errorPlaceholder(),
      );
    }

    return Image.asset(
      source,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) => errorPlaceholder(),
    );
  }

  String _resolveImageUrl(Map<String, dynamic> data) {
    final candidates = [
      data['image_url']?.toString().trim() ?? '',
      data['image']?.toString().trim() ?? '',
    ];
    for (final raw in candidates) {
      if (raw.isEmpty) continue;
      if (raw.startsWith('http://') || raw.startsWith('https://')) {
        return raw;
      }
      if (!raw.startsWith('assets/')) {
        final origin = ApiConfig.baseUrl.replaceFirst(RegExp(r'/api/?$'), '');
        final normalized = raw.startsWith('/') ? raw : '/$raw';
        return '$origin$normalized';
      }
    }
    return '';
  }

  List<String> _resolveGalleryPhotos(
    Map<String, dynamic> data,
    String heroImageUrl,
    String fallbackAsset,
  ) {
    final photos = <String>[];
    if (heroImageUrl.isNotEmpty) {
      photos.add(heroImageUrl);
    }

    final rawGallery = data['photos'] ?? data['gallery'] ?? data['images'];
    if (rawGallery is List) {
      for (final item in rawGallery) {
        final raw = item?.toString().trim() ?? '';
        if (raw.isEmpty) continue;
        final resolved = (raw.startsWith('http://') || raw.startsWith('https://'))
            ? raw
            : (raw.startsWith('assets/')
                ? raw
                : '${ApiConfig.baseUrl.replaceFirst(RegExp(r'/api/?$'), '')}${raw.startsWith('/') ? raw : '/$raw'}');
        if (!photos.contains(resolved)) {
          photos.add(resolved);
        }
      }
    }

    if (photos.isEmpty) {
      photos.add(fallbackAsset);
    }
    return photos;
  }

  Widget _buildHeroImage(String imageUrl, String fallbackAsset, double height) {
    if (imageUrl.isNotEmpty && imageUrl.startsWith('http')) {
      return Image.network(
        imageUrl,
        width: double.infinity,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Image.asset(
          fallbackAsset,
          width: double.infinity,
          height: height,
          fit: BoxFit.cover,
        ),
      );
    }
    return Image.asset(
      fallbackAsset,
      width: double.infinity,
      height: height,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => Container(
        height: height,
        color: Colors.grey.shade200,
        alignment: Alignment.center,
        child: const Icon(
          Icons.home_work_outlined,
          size: 56,
          color: Colors.grey,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final topPadding = MediaQuery.paddingOf(context).top;
    final heroHeight = (size.height * 0.34).clamp(240.0, 310.0);

    final kostData = widget.kostData;
    final imageUrl = _resolveImageUrl(kostData);
    final fallbackAsset = _getFallbackAsset();
    final hargaFormatted =
        _formatRupiah(kostData['price_per_month'] ?? kostData['price']);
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
    final availableInt = int.tryParse(availableRooms) ?? 0;

    final List<String> interiorPhotos = _resolveGalleryPhotos(
      kostData,
      imageUrl,
      fallbackAsset,
    );

    final List<String> fasilitas = _parseFacilities(kostData['facilities']);

    return Scaffold(
      backgroundColor: _kBackground,
      body: Stack(
        children: [
          // 1. Seluruh Konten Detail (Bisa di-scroll)
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 112),
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // HERO FOTO UTAMA dengan sudut bawah melengkung
                SizedBox(
                  height: heroHeight,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: const BorderRadius.vertical(
                          bottom: Radius.circular(28),
                        ),
                        child: _buildHeroImage(
                          imageUrl,
                          fallbackAsset,
                          heroHeight,
                        ),
                      ),
                      // Gradasi halus di atas agar tombol selalu terlihat jelas
                      IgnorePointer(
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.vertical(
                              bottom: Radius.circular(28),
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withOpacity(0.28),
                                Colors.transparent,
                                Colors.transparent,
                              ],
                              stops: const [0.0, 0.35, 1.0],
                            ),
                          ),
                        ),
                      ),
                      // Tombol Back bulat putih (kiri atas)
                      Positioned(
                        top: topPadding + 10,
                        left: 16,
                        child: Material(
                          color: Colors.white,
                          shape: const CircleBorder(),
                          elevation: 3,
                          shadowColor: Colors.black26,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => Navigator.pop(context),
                            child: const SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                Icons.arrow_back,
                                color: _kPrimaryBlue,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Tombol Favorit bulat putih (kanan atas)
                      Positioned(
                        top: topPadding + 10,
                        right: 16,
                        child: Material(
                          color: Colors.white,
                          shape: const CircleBorder(),
                          elevation: 3,
                          shadowColor: Colors.black26,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              setState(() {
                                _isFavorite = !_isFavorite;
                                widget.kostData['isFavorite'] = _isFavorite;
                              });
                            },
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                _isFavorite
                                    ? Icons.favorite
                                    : Icons.favorite_border,
                                color: _isFavorite
                                    ? const Color(0xFFEF4444)
                                    : Colors.black54,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. KONTEN DETAIL KOS
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Badge Tipe Kost (pill lembut)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _kPrimaryBlue.withOpacity(0.10),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          (kostData['type']?.toString().trim().isNotEmpty == true)
                              ? kostData['type'].toString().trim()
                              : 'Laki - Laki',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: _kPrimaryBlue,
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),

                      // Nama Kost
                      Text(
                        kostData['name']?.toString() ?? 'Kos Mahogani',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                          letterSpacing: -0.3,
                        ),
                      ),

                      const SizedBox(height: 8),

                      // Lokasi
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 16,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              lokasiText,
                              style: const TextStyle(
                                fontSize: 13,
                                color: Color(0xFF64748B),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 10),

                      // Tombol Google Maps & Cek Ongkir Pindahan
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => _openGoogleMaps(lokasiText),
                            icon: const Icon(Icons.map_outlined, size: 16),
                            label: const Text(
                              'Buka Google Maps',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: _kPrimaryBlue,
                              side: const BorderSide(color: _kPrimaryBlue),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => CekOngkirPage(
                                    initialDestinationHint: lokasiText,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.local_shipping_outlined,
                              size: 16,
                            ),
                            label: const Text(
                              'Cek Ongkir Pindahan',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF0F766E),
                              side: const BorderSide(color: Color(0xFF0F766E)),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 12),

                      // Baris Rating Bintang & Ketersediaan Kamar
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            size: 18,
                            color: Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _reviews.isEmpty
                                ? 'Belum ada ulasan'
                                : '${_averageRating.toStringAsFixed(1)} (${_reviews.length})',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1E293B),
                            ),
                          ),
                          if (availableRooms.isNotEmpty ||
                              totalRooms.isNotEmpty) ...[
                            const SizedBox(width: 14),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: availableInt > 0
                                    ? const Color(0xFFECFDF5)
                                    : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.meeting_room_outlined,
                                    size: 14,
                                    color: availableInt > 0
                                        ? const Color(0xFF059669)
                                        : const Color(0xFF64748B),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${availableRooms.isNotEmpty ? availableRooms : '-'} / ${totalRooms.isNotEmpty ? totalRooms : '-'} kamar tersedia',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: availableInt > 0
                                          ? const Color(0xFF059669)
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Harga Menonjol
                      RichText(
                        text: TextSpan(
                          children: [
                            TextSpan(
                              text: hargaFormatted,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: _kPrimaryBlue,
                                letterSpacing: -0.4,
                              ),
                            ),
                            const TextSpan(
                              text: ' / bulan',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),

                      // Seksi Deskripsi
                      if (description.isNotEmpty) ...[
                        const Text(
                          'Deskripsi',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          description,
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: Color(0xFF475569),
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Seksi Fasilitas Kamar (Wrap chip berikon)
                      const Text(
                        'Fasilitas Kamar',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: fasilitas.map((item) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  _facilityIcon(item),
                                  size: 16,
                                  color: _kPrimaryBlue,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  item,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),

                      const SizedBox(height: 24),

                      // Seksi Foto Kamar
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Foto Kamar',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          Text(
                            '${interiorPhotos.length} foto',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                // Galeri Foto Interior Geser Horizontal (Tap untuk fullscreen gallery)
                SizedBox(
                  height: 240,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: interiorPhotos.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final photo = interiorPhotos[index];
                      return GestureDetector(
                        onTap: () => _showFullscreenGallery(
                          context,
                          interiorPhotos,
                          index,
                        ),
                        child: Container(
                          width: size.width * 0.88,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: const Color(0xFFE2E8F0),
                              width: 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.06),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(15),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(
                                  color: const Color(0xFFF1F5F9),
                                  child: _buildRoomGalleryImage(photo),
                                ),
                                // Gradient gelap tipis di bagian bawah foto
                                IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          Colors.black.withOpacity(0.32),
                                        ],
                                        stops: const [0.6, 1.0],
                                      ),
                                    ),
                                  ),
                                ),
                                // Pill kecil urutan foto
                                Positioned(
                                  right: 10,
                                  bottom: 10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 9,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.55),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: Text(
                                      '${index + 1} / ${interiorPhotos.length}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),

                const SizedBox(height: 24),

                // Seksi Rating & Ulasan
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Rating & Ulasan',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          if (_reviews.isNotEmpty)
                            TextButton(
                              onPressed: () => _showAllReviewsSheet(context),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'Lihat semua',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: _kPrimaryBlue,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (_isLoadingReviews)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _kPrimaryBlue,
                              ),
                            ),
                          ),
                        )
                      else if (_reviews.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFE2E8F0),
                              width: 1,
                            ),
                          ),
                          child: const Text(
                            'Belum ada ulasan untuk kost ini',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        )
                      else ...[
                        // Ringkasan Rating
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFE2E8F0),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            children: [
                              Text(
                                _averageRating.toStringAsFixed(1),
                                style: const TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF0F172A),
                                  height: 1,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: List.generate(5, (index) {
                                      final starVal = index + 1;
                                      IconData icon;
                                      if (_averageRating >= starVal) {
                                        icon = Icons.star_rounded;
                                      } else if (_averageRating >=
                                          starVal - 0.5) {
                                        icon = Icons.star_half_rounded;
                                      } else {
                                        icon = Icons.star_border_rounded;
                                      }
                                      return Icon(
                                        icon,
                                        color: const Color(0xFFF59E0B),
                                        size: 20,
                                      );
                                    }),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Berdasarkan ${_reviews.length} ulasan penghuni',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        ..._reviews
                            .take(2)
                            .map((r) => Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _buildReviewCard(r),
                                )),
                      ],
                    ],
                  ),
                ),

                // Seksi Rekomendasi Kost Lainnya (disembunyikan jika tidak ada kost lain)
                if (_recommendations.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      'Rekomendasi Kost Lainnya',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 238,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      itemCount: _recommendations.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(width: 12),
                      itemBuilder: (context, index) => _buildRecommendationCard(
                        context,
                        _recommendations[index],
                      ),
                    ),
                  ),
                ],

                const SizedBox(height: 20),
              ],
            ),
          ),

          // 2. Bottom Action Bar (Chat Pemilik & Booking Sekarang)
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
                    color: Colors.black.withOpacity(0.07),
                    blurRadius: 14,
                    offset: const Offset(0, -4),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    // Tombol Kiri: Chat Pemilik
                    Expanded(
                      flex: 5,
                      child: SizedBox(
                        height: 46,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            final user = FirebaseAuth.instance.currentUser;
                            if (user == null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Silakan login terlebih dahulu untuk chat pemilik.',
                                  ),
                                ),
                              );
                              return;
                            }

                            final namaKos = (kostData['name']
                                        ?.toString()
                                        .trim()
                                        .isNotEmpty ==
                                    true)
                                ? kostData['name'].toString().trim()
                                : 'Kost Meranti';
                            final kostId = (kostData['id'] ??
                                    kostData['kost_id'] ??
                                    namaKos)
                                .toString();
                            final ownerId = (kostData['owner_id'] ??
                                    kostData['ownerId'] ??
                                    '')
                                .toString();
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
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 17,
                            color: _kPrimaryBlue,
                          ),
                          label: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Chat Pemilik',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: _kPrimaryBlue,
                              ),
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(
                              color: _kPrimaryBlue,
                              width: 1.4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Tombol Kanan: Booking Sekarang
                    Expanded(
                      flex: 6,
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    BookingPage(kostData: kostData),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _kPrimaryBlue,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Booking Sekarang',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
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
