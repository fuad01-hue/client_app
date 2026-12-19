import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

class EditProfilPage extends StatefulWidget {
  const EditProfilPage({super.key});

  @override
  State<EditProfilPage> createState() => _EditProfilPageState();
}

class _EditProfilPageState extends State<EditProfilPage> {
  final TextEditingController _namaController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _noHpController = TextEditingController();
  final TextEditingController _alamatController =
      TextEditingController(text: 'Lhokseumawe');

  String _jenisKelamin = 'Laki-Laki';
  String? _photoPath;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _namaController.text = user?.displayName?.trim() ?? '';
    _emailController.text = user?.email ?? '';
    _noHpController.text = user?.phoneNumber?.trim() ?? '';
    _loadLocalProfile();
  }

  Future<void> _loadLocalProfile() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    final savedName = prefs.getString('profile_name_${user.uid}');
    final savedPhone = prefs.getString('profile_phone_${user.uid}');
    final savedAddress = prefs.getString('profile_address_${user.uid}');
    final savedGender = prefs.getString('profile_gender_${user.uid}');
    final savedPhoto = prefs.getString('profile_photo_${user.uid}');
    if (!mounted) return;
    setState(() {
      if (savedName != null && savedName.trim().isNotEmpty) {
        _namaController.text = savedName.trim();
      }
      if (savedPhone != null && savedPhone.trim().isNotEmpty) {
        _noHpController.text = savedPhone.trim();
      }
      if (savedAddress != null && savedAddress.trim().isNotEmpty) {
        _alamatController.text = savedAddress.trim();
      }
      if (savedGender != null) {
        _jenisKelamin = savedGender.toLowerCase().contains('perempuan')
            ? 'Perempuan'
            : 'Laki-Laki';
      }
      if (savedPhoto != null && savedPhoto.trim().isNotEmpty && File(savedPhoto).existsSync()) {
        _photoPath = savedPhoto;
      }
    });
  }

  Future<void> _pilihFoto(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(source: source, imageQuality: 80);
      if (picked == null) return;
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('profile_photo_${user.uid}', picked.path);
      }
      if (!mounted) return;
      setState(() {
        _photoPath = picked.path;
      });
    } catch (e) {
      if (!mounted) return;
      _tampilNotif('Gagal memilih foto: $e');
    }
  }

  @override
  void dispose() {
    _namaController.dispose();
    _emailController.dispose();
    _noHpController.dispose();
    _alamatController.dispose();
    super.dispose();
  }

  Future<void> _simpanProfil() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      final namaBaru = _namaController.text.trim();
      final prefs = await SharedPreferences.getInstance();
      if (namaBaru.isNotEmpty) {
        await prefs.setString('profile_name_${user.uid}', namaBaru);
        try {
          await user.updateDisplayName(namaBaru);
          await user.reload();
        } catch (_) {}
      }
      await prefs.setString('profile_phone_${user.uid}', _noHpController.text.trim());
      await prefs.setString('profile_address_${user.uid}', _alamatController.text.trim());
      await prefs.setString('profile_gender_${user.uid}', _jenisKelamin);
      if (_photoPath != null && _photoPath!.trim().isNotEmpty) {
        await prefs.setString('profile_photo_${user.uid}', _photoPath!);
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Profil berhasil diperbarui!'),
        backgroundColor: const Color(0xFF1E88E5),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
    Navigator.pop(context, true);
  }

  // ==========================================
  // BOTTOM SHEET: UBAH FOTO PROFIL
  // ==========================================
  void _tampilkanModalUbahFoto() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Ubah Foto Profil',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 16),

              // Opsi 1: Ambil Foto
              _buildModalItem(
                icon: Icons.camera_alt_outlined,
                title: 'Ambil Foto',
                onTap: () {
                  Navigator.pop(ctx);
                  _pilihFoto(ImageSource.camera);
                },
              ),
              const SizedBox(height: 10),

              // Opsi 2: Pilih Foto
              _buildModalItem(
                icon: Icons.image_outlined,
                title: 'Pilih Foto',
                onTap: () {
                  Navigator.pop(ctx);
                  _pilihFoto(ImageSource.gallery);
                },
              ),
              const SizedBox(height: 16),

              // Tombol Batal
              SizedBox(
                width: double.infinity,
                height: 42,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF90CAF9), width: 1.2),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Batal',
                    style: TextStyle(
                      color: Colors.black87,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _tampilNotif(String pesan) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(pesan),
        duration: const Duration(seconds: 1),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildModalItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFE3F2FD),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: const Color(0xFF1E88E5), size: 20),
            ),
            const SizedBox(width: 14),
            Text(
              title,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final double topPadding = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: Column(
          children: [
            // ==========================================
            // HEADER DENGAN AREA KLIK PENUH (NO OVERFLOW)
            // ==========================================
            SizedBox(
              height: topPadding + 165,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  // Latar Belakang Biru Melengkung
                  Container(
                    height: topPadding + 115,
                    width: double.infinity,
                    padding: EdgeInsets.only(
                      top: topPadding + 6,
                      left: 12,
                      right: 16,
                    ),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF1E88E5), Color(0xFF42A5F5)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius:
                          BorderRadius.vertical(bottom: Radius.circular(26)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios_new,
                              color: Colors.white, size: 20),
                          onPressed: () => Navigator.pop(context),
                        ),
                        const Padding(
                          padding: EdgeInsets.only(top: 8),
                          child: Text(
                            'Edit Profil',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        // Tombol Simpan
                        GestureDetector(
                          onTap: _simpanProfil,
                          child: Container(
                            margin: const EdgeInsets.only(top: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Text(
                              'Simpan',
                              style: TextStyle(
                                color: Color(0xFF1E88E5),
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Avatar & Tombol Kamera (Berada di Dalam Kotak Sentuh)
                  Positioned(
                    bottom: 0,
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        // Foto Profil Lingkaran
                        Container(
                          padding: const EdgeInsets.all(3),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black12,
                                blurRadius: 8,
                                offset: Offset(0, 3),
                              ),
                            ],
                          ),
                          child: CircleAvatar(
                            radius: 46,
                            backgroundImage: _photoPath != null
                                ? FileImage(File(_photoPath!)) as ImageProvider
                                : const AssetImage('assets/foto_profile_1.png'),
                          ),
                        ),

                        // Tombol Kamera Interaktif
                        Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _tampilkanModalUbahFoto,
                            borderRadius: BorderRadius.circular(24),
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF1E88E5),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black26,
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.camera_alt,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ==========================================
            // KARTU FORM DATA DIRI
            // ==========================================
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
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
                    _buildLabel('Nama'),
                    _buildInputContainer(
                      child: TextField(
                        controller: _namaController,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    _buildLabel('Jenis Kelamin'),
                    _buildInputContainer(
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _jenisKelamin,
                          isExpanded: true,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          icon: const Icon(Icons.keyboard_arrow_down,
                              color: Colors.black54),
                          items: ['Laki-Laki', 'Perempuan'].map((val) {
                            return DropdownMenuItem<String>(
                              value: val,
                              child: Text(val,
                                  style: const TextStyle(fontSize: 13)),
                            );
                          }).toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _jenisKelamin = val);
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    _buildLabel('Email'),
                    _buildInputContainer(
                      child: TextField(
                        controller: _emailController,
                        readOnly: true,
                        style: const TextStyle(
                            fontSize: 13, color: Colors.black54),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                          suffixIcon: Icon(Icons.lock_outline,
                              size: 18, color: Colors.black45),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    _buildLabel('No Hp'),
                    _buildInputContainer(
                      child: TextField(
                        controller: _noHpController,
                        keyboardType: TextInputType.phone,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    _buildLabel('Alamat Lengkap'),
                    _buildInputContainer(
                      child: TextField(
                        controller: _alamatController,
                        style: const TextStyle(fontSize: 13),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(
                              horizontal: 14, vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  Widget _buildLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF64748B),
        ),
      ),
    );
  }

  Widget _buildInputContainer({required Widget child}) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: child,
    );
  }
}