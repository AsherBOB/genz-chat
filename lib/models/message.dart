class ChatMessage {
  final String id;
  final String chatId;
  final String? senderId;
  final bool isAi;
  final String? body;
  final bool isEncrypted;
  final String? ciphertextB64;
  final String? nonceB64;
  final String? macB64;
  final String? senderPubKeyB64;
  final String? mediaUrl;
  final String? mediaType;
  final int? mediaSizeBytes;
  final DateTime? expiresAt;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.chatId,
    this.senderId,
    required this.isAi,
    this.body,
    this.isEncrypted = false,
    this.ciphertextB64,
    this.nonceB64,
    this.macB64,
    this.senderPubKeyB64,
    this.mediaUrl,
    this.mediaType,
    this.mediaSizeBytes,
    this.expiresAt,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String,
        chatId: json['chat_id'] as String,
        senderId: json['sender_id'] as String?,
        isAi: json['is_ai'] as bool? ?? false,
        body: json['body'] as String?,
        isEncrypted: json['is_encrypted'] as bool? ?? false,
        ciphertextB64: json['ciphertext_b64'] as String?,
        nonceB64: json['nonce_b64'] as String?,
        macB64: json['mac_b64'] as String?,
        senderPubKeyB64: json['sender_pub_key_b64'] as String?,
        mediaUrl: json['media_url'] as String?,
        mediaType: json['media_type'] as String?,
        mediaSizeBytes: (json['media_size_bytes'] as num?)?.toInt(),
        expiresAt: json['expires_at'] != null ? DateTime.parse(json['expires_at'] as String) : null,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}
