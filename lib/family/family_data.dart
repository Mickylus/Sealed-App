import 'dart:convert';
import 'dart:math';

/// Versione di un dato condiviso. `content == null` indica un'eliminazione:
/// si conserva perché il dato non ritorni da un telefono rimasto indietro.
class SharedRecord {
  SharedRecord({required this.content, required this.modified, required this.by, this.synced = false});

  String? content;
  int modified;
  String by;
  bool synced;

  /// Vale la modifica più recente; a parità di tempo decide l'autore, così
  /// tutti i telefoni scelgono la stessa.
  static int compare(int modifiedA, String byA, int modifiedB, String byB) =>
      modifiedA != modifiedB ? modifiedA.compareTo(modifiedB) : byA.compareTo(byB);

  Map<String, dynamic> toJson() => {'c': content, 'm': modified, 'b': by, if (synced) 's': true};

  factory SharedRecord.fromJson(Map<String, dynamic> json) => SharedRecord(
        content: json['c'] as String?,
        modified: (json['m'] as num).toInt(),
        by: json['b'] as String,
        synced: json['s'] == true,
      );
}

/// Famiglia di cui fa parte questo dispositivo. Resta sul dispositivo e non
/// entra nei backup: [secret] dà accesso a tutti i dati del gruppo.
class FamilyData {
  FamilyData({
    required this.secret,
    required this.name,
    required this.memberId,
    Map<String, String>? members,
    Map<String, SharedRecord>? records,
    Map<String, String>? photoIds,
    Set<String>? uploaded,
    List<String>? toClose,
    this.rev,
    this.closed = false,
    this.previous,
  })  : members = members ?? {},
        records = records ?? {},
        photoIds = photoIds ?? {},
        uploaded = uploaded ?? {},
        toClose = toClose ?? [];

  final String secret;
  String name;
  final String memberId;

  /// Dispositivi del gruppo, compreso questo: id → nome del profilo.
  final Map<String, String> members;
  final Map<String, SharedRecord> records;

  /// Foto salvata sul dispositivo → identificativo condiviso.
  final Map<String, String> photoIds;

  /// Foto già presenti online.
  final Set<String> uploaded;

  /// Gruppi sostituiti da questo, ancora da cancellare online.
  final List<String> toClose;

  /// Ultima versione del gruppo scaricata.
  String? rev;

  /// Il codice è stato sostituito: serve un nuovo invito.
  bool closed;

  /// Indirizzo del gruppo che questo ha sostituito.
  String? previous;

  /// Durante l'uscita il nome di questo dispositivo non va più pubblicato.
  bool leaving = false;

  int get pending => records.values.where((r) => !r.synced).length;

  Map<String, dynamic> toJson() => {
        'secret': secret,
        'name': name,
        'memberId': memberId,
        'members': members,
        'records': records.map((key, r) => MapEntry(key, r.toJson())),
        'photoIds': photoIds,
        'uploaded': uploaded.toList(),
        'toClose': toClose,
        if (rev != null) 'rev': rev,
        if (closed) 'closed': true,
        if (previous != null) 'previous': previous,
      };

  static FamilyData? tryParse(Object? json) {
    if (json is! Map<String, dynamic> || json['secret'] is! String || json['memberId'] is! String) return null;
    Map<String, String> strings(Object? value) => value is Map ? value.cast<String, String>() : {};
    return FamilyData(
      secret: json['secret'] as String,
      name: json['name'] as String? ?? '',
      memberId: json['memberId'] as String,
      members: {...strings(json['members'])},
      records: (json['records'] as Map<String, dynamic>? ?? const {})
          .map((key, r) => MapEntry(key, SharedRecord.fromJson(r as Map<String, dynamic>))),
      photoIds: {...strings(json['photoIds'])},
      uploaded: {...(json['uploaded'] as List? ?? const []).cast<String>()},
      toClose: [...(json['toClose'] as List? ?? const []).cast<String>()],
      rev: json['rev'] as String?,
      closed: json['closed'] == true,
      previous: json['previous'] as String?,
    );
  }
}

/// Invito contenuto nel QR: il segreto del gruppo e il suo nome.
class FamilyInvite {
  const FamilyInvite(this.name, this.secret);

  static const _prefix = 'sealed-family2:';
  static const _oldPrefix = 'sealed-family:';

  final String name;
  final String secret;

  String encode() => '$_prefix${base64Url.encode(utf8.encode(jsonEncode({'n': name, 's': secret})))}';

  /// Inviti delle versioni senza inventario condiviso: non hanno il segreto.
  static bool isOutdated(String raw) => raw.trim().startsWith(_oldPrefix);

  /// `null` se il testo non è un invito valido.
  static FamilyInvite? tryParse(String raw) {
    final text = raw.trim();
    if (!text.startsWith(_prefix)) return null;
    try {
      final json = jsonDecode(utf8.decode(base64Url.decode(text.substring(_prefix.length))));
      if (json is! Map<String, dynamic>) return null;
      final (name, secret) = (json['n'], json['s']);
      if (name is! String || secret is! String || base64Url.decode(secret).length != 32) return null;
      return FamilyInvite(name, secret);
    } on FormatException {
      return null;
    }
  }
}

final _random = Random.secure();

String randomToken(int bytes) => base64Url.encode([for (var i = 0; i < bytes; i++) _random.nextInt(256)]);

/// Identificativo senza caratteri di riempimento, adatto come chiave del database.
String randomId() => randomToken(16).replaceAll('=', '');
