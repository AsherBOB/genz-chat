import 'package:flutter/material.dart';
import '../models/profile.dart';
import '../services/auth_service.dart';
import '../services/chat_service.dart';
import '../widgets/genesis_fab.dart';
import 'admin_screen.dart';
import 'chat_room_screen.dart';
import 'subscription_screen.dart';
import 'virtual_number_screen.dart';

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({super.key});

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  final _auth = AuthService();
  final _chat = ChatService();
  Profile? _profile;
  List<Map<String, dynamic>> _chats = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final profile = await _auth.fetchMyProfile();
    final chats = await _chat.fetchMyChats();
    if (!mounted) return;
    setState(() {
      _profile = profile;
      _chats = chats;
      _loading = false;
    });
  }

  void _openNewChatSheet() {
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.lock_outline, color: Color(0xFF10B981)),
              title: const Text('New E2EE Secret Chat'),
              subtitle: const Text('Disappearing messages + FLAG_SECURE protection'),
              onTap: () {
                Navigator.pop(context);
                if (!(_profile?.isPremiumOrPro ?? false)) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
                  );
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.phone_in_talk_outlined),
              title: const Text('Virtual Number & Dialer'),
              subtitle: const Text('US, UK (GB) & Canada calling and SMS'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const VirtualNumberScreen()),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Text('GNZ', style: TextStyle(fontWeight: FontWeight.w700)),
            if (_profile?.isVerified == true) ...[
              const SizedBox(width: 6),
              const Icon(Icons.verified, color: Color(0xFF38BDF8), size: 18),
            ],
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Virtual Number',
            icon: const Icon(Icons.dialpad),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const VirtualNumberScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Upgrade Plan',
            icon: const Icon(Icons.workspace_premium_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SubscriptionScreen()),
            ),
          ),
          if (_profile?.isAdmin == true)
            IconButton(
              tooltip: 'Admin Console',
              icon: const Icon(Icons.admin_panel_settings_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AdminScreen()),
              ),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                itemCount: _chats.length,
                separatorBuilder: (_, __) => Divider(height: 1, color: Colors.white.withOpacity(0.06)),
                itemBuilder: (context, index) {
                  final chat = _chats[index]['chats'] as Map<String, dynamic>;
                  final isSecret = chat['type'] == 'secret';
                  final title = chat['title'] as String? ?? 'Direct Chat';
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: isSecret ? const Color(0xFF064E3B) : const Color(0xFF1E293B),
                      child: Icon(
                        isSecret ? Icons.lock : Icons.person,
                        color: isSecret ? const Color(0xFF34D399) : Colors.white70,
                      ),
                    ),
                    title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      isSecret
                          ? 'E2EE · Auto-deletes in ${chat['disappear_seconds']}s'
                          : 'Tap to open messages or call',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatRoomScreen(
                          chatId: chat['id'] as String,
                          title: title,
                          isSecret: isSecret,
                          disappearSeconds: chat['disappear_seconds'] as int?,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
      // WhatsApp-style bottom-right floating action Column: GenesisFab on top, 12px gap, New Chat FAB below
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const GenesisFab(),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'new_chat_fab',
            onPressed: _openNewChatSheet,
            child: const Icon(Icons.chat_bubble_outline),
          ),
        ],
      ),
    );
  }
}
