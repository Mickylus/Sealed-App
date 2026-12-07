import 'dart:convert';

import '../l10n.dart';

/// Profilo e preferenze locali: non esiste un account su un server.
class Profile {
  const Profile({
    this.name = '',
    this.email = '',
    this.photoPath,
    this.familyName = '',
    this.members = const [],
    this.notifications = false,
    this.notifyDaysBefore = 2,
    this.notifyHour = 9,
    this.metric = true,
    this.language = AppLanguage.en,
  });

  final String name;
  final String email;
  final String? photoPath;
  final String familyName;

  /// Altri membri del gruppo Famiglia, oltre a chi usa il telefono.
  final List<String> members;
  final bool notifications;
  final int notifyDaysBefore;
  final int notifyHour;
  final bool metric;
  final AppLanguage language;

  String get familyTitle => familyName.isEmpty ? tr('My family', 'La mia famiglia') : familyName;

  Profile copyWith({
    String? name,
    String? email,
    String? photoPath,
    bool clearPhoto = false,
    String? familyName,
    List<String>? members,
    bool? notifications,
    int? notifyDaysBefore,
    int? notifyHour,
    bool? metric,
    AppLanguage? language,
  }) =>
      Profile(
        name: name ?? this.name,
        email: email ?? this.email,
        photoPath: clearPhoto ? null : photoPath ?? this.photoPath,
        familyName: familyName ?? this.familyName,
        members: members ?? this.members,
        notifications: notifications ?? this.notifications,
        notifyDaysBefore: notifyDaysBefore ?? this.notifyDaysBefore,
        notifyHour: notifyHour ?? this.notifyHour,
        metric: metric ?? this.metric,
        language: language ?? this.language,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'email': email,
        if (photoPath != null) 'photoPath': photoPath,
        'familyName': familyName,
        'members': members,
        'notifications': notifications,
        'notifyDaysBefore': notifyDaysBefore,
        'notifyHour': notifyHour,
        'metric': metric,
        'language': language.name,
      };

  factory Profile.fromJson(Map<String, dynamic> json) => Profile(
        name: json['name'] as String? ?? '',
        email: json['email'] as String? ?? '',
        photoPath: json['photoPath'] as String?,
        familyName: json['familyName'] as String? ?? '',
        members: (json['members'] as List<dynamic>? ?? const []).whereType<String>().toList(),
        notifications: json['notifications'] as bool? ?? false,
        notifyDaysBefore: (json['notifyDaysBefore'] as num?)?.toInt() ?? 2,
        notifyHour: (json['notifyHour'] as num?)?.toInt() ?? 9,
        metric: json['metric'] as bool? ?? true,
        language: AppLanguage.fromId(json['language']),
      );
}

/// Invito al gruppo Famiglia contenuto nel QR: nome del gruppo e membri.
class FamilyInvite {
  const FamilyInvite(this.familyName, this.members);

  static const _prefix = 'sealed-family:';

  final String familyName;
  final List<String> members;

  String encode() => '$_prefix${base64Url.encode(utf8.encode(jsonEncode({'n': familyName, 'm': members})))}';

  /// `null` se il testo non è un invito valido.
  static FamilyInvite? tryParse(String raw) {
    final text = raw.trim();
    if (!text.startsWith(_prefix)) return null;
    try {
      final json = jsonDecode(utf8.decode(base64Url.decode(text.substring(_prefix.length))));
      if (json is! Map<String, dynamic> || json['n'] is! String) return null;
      return FamilyInvite(
        json['n'] as String,
        (json['m'] as List<dynamic>? ?? const []).whereType<String>().toList(),
      );
    } on FormatException {
      return null;
    }
  }
}

/// Articolo usato di recente, riproposto in "Crea articolo".
class RecentArticle {
  const RecentArticle({required this.name, this.foodId, this.storageId});

  final String name;
  final String? foodId;
  final String? storageId;

  Map<String, dynamic> toJson() => {
        'name': name,
        if (foodId != null) 'foodId': foodId,
        if (storageId != null) 'storage': storageId,
      };

  static RecentArticle? tryParse(Object? json) => json is Map<String, dynamic> && json['name'] is String
      ? RecentArticle(
          name: json['name'] as String,
          foodId: json['foodId'] as String?,
          storageId: json['storage'] as String?,
        )
      : null;
}
