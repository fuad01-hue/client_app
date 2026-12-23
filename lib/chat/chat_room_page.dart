import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../services/chat_service.dart';
import 'call_page.dart';

class ChatRoomPage extends StatefulWidget {
  final String name;
  final String? avatar;
  final String chatRoomId;
  final String kostId;
  final String kostName;
  final String? ownerId;

  const ChatRoomPage({
    super.key,
    required this.name,
    this.avatar,
    required this.chatRoomId,
    required this.kostId,
    required this.kostName,
    this.ownerId,
  });

  @override
  State<ChatRoomPage> createState() => _ChatRoomPageState();
}

class _ChatRoomPageState extends State<ChatRoomPage> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ChatService _chatService = ChatService();

  // Voice note recorder & player
  final AudioRecorder _audioRecorder = AudioRecorder();
  final AudioPlayer _audioPlayer = AudioPlayer();

  bool _isSending = false;

  // State rekaman
  bool _isRecording = false;
  bool _isUploadingVoice = false;
  int _recordDurationSec = 0;
  Timer? _recordTimer;
  String? _currentRecordingPath;

  // State pemutaran (hanya 1 VN bersamaan)
  String? _playingMessageId;
  bool _isPlaying = false;
  bool _isLoadingAudio = false;
  Duration _currentPosition = Duration.zero;
  Duration _currentDuration = Duration.zero;

  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration>? _durationSub;
  StreamSubscription<void>? _completeSub;
  StreamSubscription<String>? _logSub;

  @override
  void initState() {
    super.initState();
    _playerStateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      debugPrint('[VoicePlayer] state=$state');
      setState(() {
        _isPlaying = state == PlayerState.playing;
        if (state == PlayerState.playing ||
            state == PlayerState.paused ||
            state == PlayerState.stopped ||
            state == PlayerState.completed) {
          _isLoadingAudio = false;
        }
      });
    });

    _positionSub = _audioPlayer.onPositionChanged.listen((position) {
      if (!mounted) return;
      setState(() {
        _currentPosition = position;
      });
    });

    _durationSub = _audioPlayer.onDurationChanged.listen((duration) {
      if (!mounted) return;
      setState(() {
        _currentDuration = duration;
      });
    });

    _completeSub = _audioPlayer.onPlayerComplete.listen((_) {
      if (!mounted) return;
      debugPrint('[VoicePlayer] completed');
      setState(() {
        _isPlaying = false;
        _isLoadingAudio = false;
        _currentPosition = Duration.zero;
        _playingMessageId = null;
      });
    });

    _logSub = _audioPlayer.onLog.listen((message) {
      debugPrint('[VoicePlayer][LOG] $message');
    });
  }

  @override
  void dispose() {
    _recordTimer?.cancel();
    _playerStateSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _completeSub?.cancel();
    _logSub?.cancel();
    _audioRecorder.dispose();
    _audioPlayer.dispose();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _formatTime(dynamic timestamp) {
    if (timestamp is Timestamp) {
      final dt = timestamp.toDate().toLocal();
      return '${dt.hour.toString().padLeft(2, '0')}.${dt.minute.toString().padLeft(2, '0')}';
    }
    final now = TimeOfDay.now();
    return '${now.hour.toString().padLeft(2, '0')}.${now.minute.toString().padLeft(2, '0')}';
  }

  String _formatDuration(int totalSeconds) {
    final safeSeconds = totalSeconds < 0 ? 0 : totalSeconds;
    final minutes = (safeSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (safeSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  Future<void> _deleteTempFile(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Abaikan error hapus file sementara
    }
  }

  Future<void> _mulaiRekam() async {
    if (_isRecording || _isUploadingVoice || _isSending) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan login terlebih dahulu.')),
      );
      return;
    }

    try {
      final hasPermission = await _audioRecorder.hasPermission();
      if (!hasPermission) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Izin mikrofon ditolak. Aktifkan di pengaturan.'),
          ),
        );
        return;
      }

      // Hentikan audio yang sedang diputar saat mulai merekam
      if (_playingMessageId != null) {
        await _audioPlayer.stop();
        if (mounted) {
          setState(() {
            _playingMessageId = null;
            _isPlaying = false;
            _currentPosition = Duration.zero;
          });
        }
      }

      final tempDir = await getTemporaryDirectory();
      final filePath =
          '${tempDir.path}/vn_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await _audioRecorder.start(
        const RecordConfig(
          encoder: AudioEncoder.aacLc,
          bitRate: 128000,
          sampleRate: 44100,
        ),
        path: filePath,
      );

      _currentRecordingPath = filePath;
      _recordDurationSec = 0;

      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() {
          _recordDurationSec++;
        });
      });

      if (mounted) {
        setState(() {
          _isRecording = true;
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memulai rekaman: $e')),
      );
    }
  }

  Future<void> _batalRekam() async {
    _recordTimer?.cancel();
    _recordTimer = null;

    String? pathToDelete = _currentRecordingPath;
    try {
      if (await _audioRecorder.isRecording()) {
        final stoppedPath = await _audioRecorder.stop();
        pathToDelete = stoppedPath ?? pathToDelete;
      }
    } catch (_) {
      // Abaikan error stop saat batal
    } finally {
      await _deleteTempFile(pathToDelete);
      _currentRecordingPath = null;
      if (mounted) {
        setState(() {
          _isRecording = false;
          _recordDurationSec = 0;
        });
      }
    }
  }

  Future<void> _kirimVoiceNote() async {
    if (!_isRecording || _isUploadingVoice) return;

    final durationSec = _recordDurationSec;
    if (durationSec < 1) {
      ScaffoldMessenger.of(context).clearSnackBars();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Durasi rekaman minimal 1 detik.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    _recordTimer?.cancel();
    _recordTimer = null;

    setState(() {
      _isUploadingVoice = true;
      _isRecording = false;
    });

    String? filePath = _currentRecordingPath;
    try {
      final stoppedPath = await _audioRecorder.stop();
      filePath = stoppedPath ?? filePath;

      if (filePath == null || filePath.isEmpty) {
        throw Exception('File rekaman tidak ditemukan.');
      }

      final uploadResult = await _chatService.uploadVoiceNote(filePath);
      final audioPath = uploadResult['audioPath'] ?? '';
      final audioUrl = uploadResult['audioUrl'] ?? '';

      await _chatService.sendVoiceMessage(
        chatRoomId: widget.chatRoomId,
        kostId: widget.kostId,
        kostName: widget.kostName,
        audioPath: audioPath,
        audioUrl: audioUrl,
        durationSec: durationSec,
        ownerId: widget.ownerId,
      );

      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim voice note: $e')),
      );
    } finally {
      await _deleteTempFile(filePath);
      _currentRecordingPath = null;
      if (mounted) {
        setState(() {
          _isUploadingVoice = false;
          _recordDurationSec = 0;
        });
      }
    }
  }

  Future<void> _togglePlayVoice({
    required String messageId,
    String? audioPath,
    String? audioUrl,
    required int durationSec,
  }) async {
    final resolvedUrl = ChatService.resolveAudioUrl(
      audioPath: audioPath,
      audioUrl: audioUrl,
    );
    if (resolvedUrl == null || resolvedUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('URL audio tidak tersedia.')),
      );
      return;
    }

    try {
      if (_playingMessageId == messageId) {
        if (_isPlaying) {
          await _audioPlayer.pause();
        } else {
          await _audioPlayer.resume();
        }
        return;
      }

      // Hentikan audio sebelumnya agar hanya 1 VN diputar bersamaan
      await _audioPlayer.stop();
      if (mounted) {
        setState(() {
          _playingMessageId = messageId;
          _isLoadingAudio = true;
          _isPlaying = false;
          _currentPosition = Duration.zero;
          _currentDuration = Duration(seconds: durationSec);
        });
      }

      // Download-then-play ke temporary directory pakai http.Client timeout 12 detik
      final tempDir = await getTemporaryDirectory();
      final localPath = '${tempDir.path}/vn_play_$messageId.m4a';
      final localFile = File(localPath);

      if (!await localFile.exists() || await localFile.length() == 0) {
        final client = http.Client();
        try {
          debugPrint('[VoicePlayer] Downloading URL: $resolvedUrl');
          final response = await client
              .get(Uri.parse(resolvedUrl))
              .timeout(const Duration(seconds: 12));
          debugPrint(
            '[VoicePlayer] Download statusCode=${response.statusCode} bytes=${response.bodyBytes.length} url=$resolvedUrl',
          );

          if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
            if (!mounted) return;
            setState(() {
              _isLoadingAudio = false;
              _isPlaying = false;
              _playingMessageId = null;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  response.statusCode != 200
                      ? 'Gagal mengunduh voice note (HTTP ${response.statusCode}).'
                      : 'File voice note kosong atau rusak.',
                ),
                duration: const Duration(seconds: 3),
              ),
            );
            return;
          }

          await localFile.writeAsBytes(response.bodyBytes, flush: true);
        } finally {
          client.close();
        }
      }

      if (!await localFile.exists() || await localFile.length() == 0) {
        if (!mounted) return;
        setState(() {
          _isLoadingAudio = false;
          _isPlaying = false;
          _playingMessageId = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('File voice note tidak valid.'),
            duration: Duration(seconds: 3),
          ),
        );
        return;
      }

      await _audioPlayer.play(DeviceFileSource(localPath));
      if (mounted) {
        setState(() {
          _isPlaying = true;
          _isLoadingAudio = false;
        });
      }
    } catch (e) {
      debugPrint('[VoicePlayer] Playback error: $e');
      if (!mounted) return;
      setState(() {
        _isPlaying = false;
        _playingMessageId = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Gagal memutar voice note: $e'),
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted && _isLoadingAudio) {
        setState(() {
          _isLoadingAudio = false;
        });
      }
    }
  }

  // Kirim Pesan Teks ke Cloud Firestore
  Future<void> _kirimPesanTeks() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Silakan login terlebih dahulu.')),
      );
      return;
    }

    setState(() => _isSending = true);
    _textController.clear();

    try {
      await _chatService.sendMessage(
        chatRoomId: widget.chatRoomId,
        kostId: widget.kostId,
        kostName: widget.kostName,
        text: text,
        ownerId: widget.ownerId,
      );
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      _textController.text = text;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim pesan: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSending = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatarPath = widget.avatar ??
        (widget.name.contains('Mahogani')
            ? 'assets/foto_profile_1.png'
            : 'assets/foto_profile_2.png');
    final currentUid = FirebaseAuth.instance.currentUser?.uid;

    return Scaffold(
      backgroundColor: const Color(0xFFF6F8FB),
      body: Column(
        children: [
          // Header Biru AyoKost
          Container(
            padding: EdgeInsets.only(
              top: MediaQuery.paddingOf(context).top + 10,
              left: 10,
              right: 18,
              bottom: 18,
            ),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF4CA0FF), Color(0xFF1E88E5)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(22)),
            ),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new,
                      color: Colors.white, size: 20),
                  onPressed: () => Navigator.pop(context),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    avatarPath,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => CircleAvatar(
                      radius: 20,
                      backgroundColor: Colors.grey.shade300,
                      child: const Icon(Icons.person, color: Colors.grey),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        "Online",
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                // DIBUNGKUS INKWELL AGAR BISA DIKLIK MEMBUKA TELEPON
                InkWell(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => CallPage(
                          name: widget.name,
                          avatar: avatarPath,
                        ),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.call, color: Color(0xFF4CA0FF), size: 18),
                  ),
                ),
              ],
            ),
          ),

          // Area Gelembung Pesan Real-Time dari Firestore
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _chatService.getMessagesStream(widget.chatRoomId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(
                      color: Color(0xFF1E88E5),
                    ),
                  );
                }

                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'Gagal memuat pesan.\n${snapshot.error}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                    ),
                  );
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return _buildEmptyState();
                }

                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (_scrollController.hasClients) {
                    _scrollController.jumpTo(
                      _scrollController.position.maxScrollExtent,
                    );
                  }
                });

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                  physics: const BouncingScrollPhysics(),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index];
                    final msg = doc.data();
                    final bool isMe = msg['senderId'] == currentUid;
                    final String type = (msg['type'] ?? 'text').toString();

                    if (type == 'voice') {
                      final int durationSec = msg['durationSec'] is int
                          ? msg['durationSec'] as int
                          : int.tryParse('${msg['durationSec'] ?? 0}') ?? 0;
                      return Align(
                        alignment:
                            isMe ? Alignment.centerRight : Alignment.centerLeft,
                        child: _buildVoiceBubble(
                          messageId: doc.id,
                          audioPath: msg['audioPath']?.toString(),
                          audioUrl: msg['audioUrl']?.toString(),
                          durationSec: durationSec,
                          time: _formatTime(msg['timestamp']),
                          isMe: isMe,
                        ),
                      );
                    }

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: _buildTextBubble(
                        text: (msg['text'] ?? '').toString(),
                        time: _formatTime(msg['timestamp']),
                        isMe: isMe,
                      ),
                    );
                  },
                );
              },
            ),
          ),

          // Input Bar Bawah
          Container(
            padding: EdgeInsets.fromLTRB(
              16,
              10,
              16,
              MediaQuery.paddingOf(context).bottom + 10,
            ),
            decoration: BoxDecoration(
              color: Colors.white,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: _isRecording
                ? _buildRecordingBar()
                : _isUploadingVoice
                    ? _buildUploadingBar()
                    : _buildNormalInputBar(),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.chat_bubble_outline_rounded,
              size: 56,
              color: Colors.blue.shade200,
            ),
            const SizedBox(height: 12),
            const Text(
              'Belum ada pesan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Mulai percakapan dengan ${widget.name} untuk menanyakan ketersediaan kamar.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 13,
                color: Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Gelembung Pesan Teks
  Widget _buildTextBubble({
    required String text,
    required String time,
    required bool isMe,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.75,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: isMe ? const Color(0xFF4CA0FF) : Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: isMe ? const Radius.circular(16) : Radius.zero,
          bottomRight: isMe ? Radius.zero : const Radius.circular(16),
        ),
        boxShadow: isMe
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(
              color: isMe ? Colors.white : Colors.black87,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            time,
            style: TextStyle(
              color: isMe ? Colors.white70 : Colors.grey,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  // Gelembung Pesan Voice Note (Biru untuk pengirim, Putih untuk penerima)
  Widget _buildVoiceBubble({
    required String messageId,
    String? audioPath,
    String? audioUrl,
    required int durationSec,
    required String time,
    required bool isMe,
  }) {
    final bool isActive = _playingMessageId == messageId;
    final bool isCurrentlyPlaying = isActive && _isPlaying;
    final bool isCurrentlyLoading = isActive && _isLoadingAudio;

    final int totalSec = isActive && _currentDuration.inSeconds > 0
        ? _currentDuration.inSeconds
        : durationSec;
    final double progress = (isActive && totalSec > 0)
        ? (_currentPosition.inMilliseconds / (totalSec * 1000)).clamp(0.0, 1.0)
        : 0.0;

    final String displayedDuration = isActive && _currentPosition.inSeconds > 0
        ? _formatDuration(_currentPosition.inSeconds)
        : _formatDuration(durationSec);

    final Color bubbleColor = isMe ? const Color(0xFF4CA0FF) : Colors.white;
    final Color primaryFg = isMe ? Colors.white : const Color(0xFF1E88E5);
    final Color mutedFg = isMe ? Colors.white70 : Colors.grey;
    final Color inactiveBar = isMe ? Colors.white38 : Colors.blue.shade100;

    const List<double> waveformHeights = [
      8, 14, 10, 18, 22, 12, 16, 20, 10, 15, 22, 14, 9, 17, 13, 19, 11, 16, 8, 14,
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      constraints: BoxConstraints(
        maxWidth: MediaQuery.of(context).size.width * 0.75,
        minWidth: 210,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bubbleColor,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: isMe ? const Radius.circular(16) : Radius.zero,
          bottomRight: isMe ? Radius.zero : const Radius.circular(16),
        ),
        boxShadow: isMe
            ? []
            : [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 5,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment:
            isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () => _togglePlayVoice(
                  messageId: messageId,
                  audioPath: audioPath,
                  audioUrl: audioUrl,
                  durationSec: durationSec,
                ),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: isMe ? Colors.white : const Color(0xFF4CA0FF),
                    shape: BoxShape.circle,
                  ),
                  child: isCurrentlyLoading
                      ? Padding(
                          padding: const EdgeInsets.all(9),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: isMe ? const Color(0xFF4CA0FF) : Colors.white,
                          ),
                        )
                      : Icon(
                          isCurrentlyPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          color: isMe ? const Color(0xFF4CA0FF) : Colors.white,
                          size: 22,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: List.generate(waveformHeights.length, (i) {
                        final barRatio = (i + 1) / waveformHeights.length;
                        final isPlayed = progress > 0 && barRatio <= progress;
                        return Container(
                          width: 3,
                          height: waveformHeights[i],
                          decoration: BoxDecoration(
                            color: isPlayed ? primaryFg : inactiveBar,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          displayedDuration,
                          style: TextStyle(
                            color: mutedFg,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          time,
                          style: TextStyle(
                            color: mutedFg,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Bar saat sedang merekam voice note
  Widget _buildRecordingBar() {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: const BoxDecoration(
            color: Colors.red,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _formatDuration(_recordDurationSec),
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const Spacer(),
        TextButton(
          onPressed: _batalRekam,
          child: const Text(
            'Batal',
            style: TextStyle(
              color: Colors.red,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 4),
        ElevatedButton.icon(
          onPressed: _kirimVoiceNote,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF4CA0FF),
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          icon: const Icon(Icons.send_rounded, size: 16),
          label: const Text('Kirim'),
        ),
      ],
    );
  }

  // Bar loading saat mengunggah voice note (anti double-send)
  Widget _buildUploadingBar() {
    return const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Color(0xFF4CA0FF),
          ),
        ),
        SizedBox(width: 10),
        Text(
          'Mengirim pesan suara...',
          style: TextStyle(
            color: Colors.black54,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  // Input Bar Biasa
  Widget _buildNormalInputBar() {
    return Row(
      children: [
        const Icon(Icons.sentiment_satisfied_alt, color: Colors.grey, size: 24),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: _textController,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _kirimPesanTeks(),
            decoration: const InputDecoration(
              hintText: 'Ketik Pesan....',
              hintStyle: TextStyle(color: Colors.grey, fontSize: 14),
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ),
        const SizedBox(width: 8),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: _textController,
          builder: (context, value, _) {
            final hasText = value.text.trim().isNotEmpty;
            if (!hasText && !_isSending) {
              return GestureDetector(
                onTap: _mulaiRekam,
                child: const Icon(
                  Icons.mic_none_rounded,
                  color: Colors.grey,
                  size: 26,
                ),
              );
            }
            return GestureDetector(
              onTap: _kirimPesanTeks,
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  color: Color(0xFF4CA0FF),
                  shape: BoxShape.circle,
                ),
                child: _isSending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
              ),
            );
          },
        ),
      ],
    );
  }
}
