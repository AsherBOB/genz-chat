import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/e2ee_service.dart';
import '../models/message.dart';

class ChatService {
  final _supabase = Supabase.instance.client;
  final _e2ee = E2eeService();

  Stream<List<ChatMessage>> streamMessages(String chatId) {
    return _supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('chat_id', chatId)
        .order('created_at', ascending: true)
        .map((rows) => rows.map(ChatMessage.fromJson).toList());
  }

  Future<List<Map<String, dynamic>>> fetchMyChats() async {
    final uid = _supabase.auth.currentUser!.id;
    final memberships = await _supabase
        .from('chat_members')
        .select('chat_id, chats(id, type, title, disappear_seconds, is_e2ee, created_at)')
        .eq('user_id', uid);
    return List<Map<String, dynamic>>.from(memberships);
  }

  Future<String> createSecretChat({
    required String peerUserId,
    required String title,
    int disappearSeconds = 30,
  }) async {
    final uid = _supabase.auth.currentUser!.id;
    final chat = await _supabase
        .from('chats')
        .insert({
          'type': 'secret',
          'title': title,
          'disappear_seconds': disappearSeconds < 5 ? 5 : disappearSeconds,
          'is_e2ee': true,
          'created_by': uid,
        })
        .select()
        .single();

    final chatId = chat['id'] as String;
    await _supabase.from('chat_members').insert([
      {'chat_id': chatId, 'user_id': uid, 'role': 'owner'},
      {'chat_id': chatId, 'user_id': peerUserId, 'role': 'member'},
    ]);
    return chatId;
  }

  /// Sends a plaintext message (standard chats) or an AES-256-GCM encrypted payload (Secret Chats).
  Future<void> sendMessage({
    required String chatId,
    required String text,
    bool isSecret = false,
    String? peerUserId,
  }) async {
    final uid = _supabase.auth.currentUser!.id;
    if (isSecret) {
      if (peerUserId == null) {
        throw StateError('peerUserId required to perform X25519 key exchange');
      }
      final peerPub = await _e2ee.fetchPeerPublicKey(peerUserId);
      if (peerPub == null) {
        throw StateError('Recipient has not published an E2EE identity key yet');
      }
      final encrypted = await _e2ee.encryptForChat(
        plaintext: text,
        chatId: chatId,
        peerPublicKeyB64: peerPub,
      );
      await _supabase.from('messages').insert({
        'chat_id': chatId,
        'sender_id': uid,
        'is_ai': false,
        ...encrypted.toMessageColumns(),
      });
      return;
    }

    await _supabase.from('messages').insert({
      'chat_id': chatId,
      'sender_id': uid,
      'is_ai': false,
      'body': text,
    });
  }

  /// Uploads voice note / image / document to private chat-media bucket and returns signed URL.
  Future<void> sendMediaMessage({
    required String chatId,
    required File file,
    required String mediaType,
  }) async {
    final uid = _supabase.auth.currentUser!.id;
    final bytes = await file.readAsBytes();
    final ext = file.path.split('.').last;
    final path = '$chatId/$uid/${DateTime.now().millisecondsSinceEpoch}.$ext';

    await _supabase.storage.from('chat-media').uploadBinary(path, bytes);
    final signedUrl = await _supabase.storage.from('chat-media').createSignedUrl(path, 3600);

    await _supabase.from('messages').insert({
      'chat_id': chatId,
      'sender_id': uid,
      'is_ai': false,
      'body': mediaType == 'audio' ? 'Voice note' : 'Media attachment',
      'media_url': signedUrl,
      'media_type': mediaType,
      'media_size_bytes': bytes.length,
    });
  }
}
