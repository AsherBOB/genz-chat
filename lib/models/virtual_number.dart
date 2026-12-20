class VirtualNumber {
  final String id;
  final String userId;
  final String twilioSid;
  final String e164Number;
  final String country;
  final String status;

  const VirtualNumber({
    required this.id,
    required this.userId,
    required this.twilioSid,
    required this.e164Number,
    required this.country,
    required this.status,
  });

  bool get isActive => status == 'active';

  factory VirtualNumber.fromJson(Map<String, dynamic> json) => VirtualNumber(
        id: json['id'] as String,
        userId: json['user_id'] as String,
        twilioSid: json['twilio_sid'] as String,
        e164Number: json['e164_number'] as String,
        country: json['country'] as String,
        status: json['status'] as String,
      );
}

class SmsLog {
  final String id;
  final String direction;
  final String peerNumber;
  final String body;
  final DateTime createdAt;

  const SmsLog({
    required this.id,
    required this.direction,
    required this.peerNumber,
    required this.body,
    required this.createdAt,
  });

  factory SmsLog.fromJson(Map<String, dynamic> json) => SmsLog(
        id: json['id'] as String,
        direction: json['direction'] as String,
        peerNumber: json['peer_number'] as String,
        body: json['body'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}
