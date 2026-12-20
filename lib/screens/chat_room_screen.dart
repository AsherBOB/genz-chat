import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/e2ee_service.dart';
import '../core/screen_guard.dart';
import '../models/message.dart';
import '../services/chat_service.dart';
import '../services/genesis_service.dart';
import '../services/voip_service.dart';
import 'call_screen.dart';

class ChatRoomScreen extends StatefulWidget {
  final String chatId;
  final String title;
  final bool isSecret;
  final int? disappearSeconds;
  final String? peerUserId;

  const ChatRoomScreen({
    super.key,
    required this.chatId,
    required this.title,
    this.isSecret = false,
    this.disappearSeconds,
    this.peerUserId,
  });

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final _chat = ChatService();
  final _genesis = GenesisService();
  final _e2ee = E2eeService();
  final _recorder = AudioRecorder();
  final _inputCtrl = TextEditingController();
  final Map<String, String> _decryptedCache = {};
  bool _recording = false;

  @override
  void initState() {
    super.initState();
    if (widget.isSecret) {
      ScreenGuard.enable();
    }
  }

  @override
  void dispose() {
    if (widget.isSecret) {
      ScreenGuard.disable();
    }
    _recorder.dispose();
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<String> _resolveBody(ChatMessage msg) async {
    if (!msg.isEncrypted) return msg.body ?? '';
    if (_decryptedCache.containsKey(msg.id)) return _decryptedCache[msg.id]!;
    if (widget.peerUserId == null ||
        msg.ciphertextB64 == null ||
        msg.nonceB64 == null ||
        msg.macB64 == null) {
      return '[Encrypted payload]';
    }
    final peerPub = await _e2ee.fetchPeerPublicKey(widget.peerUserId!);
    if (peerPub == null) return '[Missing peer key]';
    final plain = await _e2ee.decryptFromChat(
      chatId: widget.chatId,
      peerPublicKeyB64: peerPub,
      ciphertextB64: msg.ciphertextB64!,
      nonceB64: msg.nonceB64!,
      macB64: msg.macB64!,
    );
    _decryptedCache[msg.id] = plain;
    return plain;
  }

  Future<void> _send() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) return;
    _inputCtrl.clear();
    await _chat.sendMessage(
      chatId: widget.chatId,
      text: text,
      isSecret: widget.isSecret,
      peerUserId: widget.peerUserId,
    );
  }

  Future<void> _askGenesis() async {
    final prompt = _inputCtrl.text.trim().isEmpty
        ? 'Summarize the last few messages in one concise paragraph.'
        : _inputCtrl.text.trim();
    _inputCtrl.clear();
    await _genesis.askInline(chatId: widget.chatId, message: prompt);
  }

  Future<void> _showSafetyNumber() async {
    if (widget.peerUserId == null) return;
    final peerPub = await _e2ee.fetchPeerPublicKey(widget.peerUserId!);
    final code = peerPub != null
        ? await _e2ee.computeSafetyNumber(peerPub)
        : 'Peer has not uploaded a device key yet.';
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('E2EE Safety Number'),
        content: Text(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 16)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Verified')),
        ],
      ),
    );
  }

  Future<void> _pickImage() async {
    final img = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (img == null) return;
    await _chat.sendMediaMessage(
      chatId: widget.chatId,
      file: File(img.path),
      mediaType: 'image',
    );
  }

  Future<void> _toggleVoiceNote() async {
    if (_recording) {
      final path = await _recorder.stop();
      setState(() => _recording = false);
      if (path != null) {
        await _chat.sendMediaMessage(
          chatId: widget.chatId,
          file: File(path),
          mediaType: 'audio',
        );
      }
    } else if (await _recorder.hasPermission()) {
      final outPath = '${Directory.systemTemp.path}/gnz_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder.start(const RecordConfig(), path: outPath);
      setState(() => _recording = true);
    }
  }

  void _startVoiceCall() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CallScreen(
          peerName: widget.title,
          mode: CallMode.webrtc,
          chatId: widget.chatId,
          calleeId: widget.peerUserId,
          isEncrypted: widget.isSecret,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final myId = Supabase.instance.client.auth.currentUser?.id;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title),
            if (widget.isSecret)
              Text(
                'E2EE · FLAG_SECURE · ${widget.disappearSeconds ?? 30}s',
                style: const TextStyle(fontSize: 11, color: Color(0xFF34D399)),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'HD Voice Call',
            icon: const Icon(Icons.call_outlined),
            onPressed: _startVoiceCall,
          ),
          if (widget.isSecret)
            IconButton(
              tooltip: 'Verify Safety Number',
              icon: const Icon(Icons.verified_user_outlined, color: Color(0xFF34D399)),
              onPressed: _showSafetyNumber,
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: _chat.streamMessages(widget.chatId),
              builder: (context, snap) {
                final messages = snap.data ?? [];
                return ListView.builder(
                  padding: const EdgeInsets.all(14),
                  itemCount: messages.length,
                  itemBuilder: (_, i) {
                    final msg = messages[i];
                    final isMine = msg.senderId == myId;
                    return FutureBuilder<String>(
                      future: _resolveBody(msg),
                      builder: (_, bodySnap) {
                        return Align(
                          alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                            decoration: BoxDecoration(
                              color: msg.isAi
                                  ? const Color(0xFF1E1B4B)
                                  : isMine
                                      ? const Color(0xFF0C4A6E)
                                      : const Color(0xFF1E293B),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (msg.isAi)
                                  const Text('GENESIS AI', style: TextStyle(fontSize: 10, color: Color(0xFF38BDF8))),
                                Text(bodySnap.data ?? 'Decrypting...'),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  IconButton(icon: const Icon(Icons.image_outlined), onPressed: _pickImage),
                  IconButton(
                    icon: Icon(_recording ? Icons.stop_circle : Icons.mic_none),
                    color: _recording ? Colors.redAccent : null,
                    onPressed: _toggleVoiceNote,
                  ),
                  IconButton(
                    tooltip: 'Ask Genesis',
                    icon: const Icon(Icons.auto_awesome, color: Color(0xFF38BDF8)),
                    onPressed: _askGenesis,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _inputCtrl,
                      decoration: InputDecoration(
                        hintText: widget.isSecret ? 'Encrypted message...' : 'Message...',
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.send), onPressed: _send),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
