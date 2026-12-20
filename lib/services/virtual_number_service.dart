import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/virtual_number.dart';

class VirtualNumberService {
  final _supabase = Supabase.instance.client;

  Future<VirtualNumber?> fetchMyNumber() async {
    final uid = _supabase.auth.currentUser!.id;
    final row = await _supabase
        .from('virtual_numbers')
        .select()
        .eq('user_id', uid)
        .order('created_at', ascending: false)
        .limit(1)
        .maybeSingle();
    return row != null ? VirtualNumber.fromJson(row) : null;
  }

  Future<VirtualNumber> provision(String country) async {
    final res = await _supabase.functions.invoke(
      'provision-number',
      body: {'country': country},
    );
    final data = (res.data as Map<String, dynamic>)['virtual_number'] as Map<String, dynamic>;
    return VirtualNumber.fromJson(data);
  }

  Stream<List<SmsLog>> streamSmsLogs(String virtualNumberId) {
    return _supabase
        .from('virtual_sms_logs')
        .stream(primaryKey: ['id'])
        .eq('virtual_number_id', virtualNumberId)
        .order('created_at', ascending: false)
        .map((rows) => rows.map(SmsLog.fromJson).toList());
  }

  Future<void> sendSms({required String to, required String body}) async {
    await _supabase.functions.invoke(
      'twilio-sms-send',
      body: {'to': to, 'body': body},
    );
  }
}
