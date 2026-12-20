import 'package:supabase_flutter/supabase_flutter.dart';

class GenesisService {
  final _supabase = Supabase.instance.client;

  Future<void> warmup() async {
    try {
      await _supabase.functions.invoke('genesis-warmup');
    } catch (_) {
      // Non-blocking background wakeup ping for Render cold start
    }
  }

  Future<String> askInline({
    required String chatId,
    required String message,
    List<Map<String, String>> history = const [],
  }) async {
    final res = await _supabase.functions.invoke(
      'genesis-chat',
      body: {
        'chat_id': chatId,
        'message': message,
        'history': history,
      },
    );
    return (res.data as Map<String, dynamic>)['reply'] as String? ?? '';
  }
}
