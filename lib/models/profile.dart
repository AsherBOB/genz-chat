enum UserTier { basic, premium, pro }

class Profile {
  final String id;
  final String? phone;
  final String? username;
  final String displayName;
  final String? avatarUrl;
  final UserTier tier;
  final bool isVerified;
  final bool isAdmin;
  final bool hideReadReceipts;
  final String themeKey;

  const Profile({
    required this.id,
    this.phone,
    this.username,
    required this.displayName,
    this.avatarUrl,
    required this.tier,
    required this.isVerified,
    required this.isAdmin,
    this.hideReadReceipts = false,
    this.themeKey = 'default',
  });

  bool get isPremiumOrPro => tier == UserTier.premium || tier == UserTier.pro;

  factory Profile.fromJson(Map<String, dynamic> json) {
    final tierStr = json['tier'] as String? ?? 'basic';
    return Profile(
      id: json['id'] as String,
      phone: json['phone'] as String?,
      username: json['username'] as String?,
      displayName: json['display_name'] as String? ?? 'GNZ User',
      avatarUrl: json['avatar_url'] as String?,
      tier: UserTier.values.firstWhere(
        (t) => t.name == tierStr,
        orElse: () => UserTier.basic,
      ),
      isVerified: json['is_verified'] as bool? ?? false,
      isAdmin: json['is_admin'] as bool? ?? false,
      hideReadReceipts: json['hide_read_receipts'] as bool? ?? false,
      themeKey: json['theme_key'] as String? ?? 'default',
    );
  }
}
