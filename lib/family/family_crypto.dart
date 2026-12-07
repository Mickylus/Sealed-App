import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// Chiavi ricavate dal segreto dell'invito. Al server arrivano solo
/// l'indirizzo del gruppo, nomi opachi e contenuti cifrati.
class FamilyKeys {
  FamilyKeys._(this.groupId, this._dataKey, this._nameKey);

  final String groupId;
  final SecretKey _dataKey;
  final SecretKey _nameKey;
  static final _aes = AesGcm.with256bits();
  static final _hmac = Hmac.sha256();
  final _names = <String, String>{};

  static Future<FamilyKeys> derive(String secret) async {
    final hkdf = Hkdf(hmac: Hmac.sha256(), outputLength: 32);
    Future<List<int>> key(String purpose) async => (await hkdf.deriveKey(
          secretKey: SecretKey(base64Url.decode(secret)),
          nonce: utf8.encode('sealed-family'),
          info: utf8.encode(purpose),
        ))
            .extractBytes();
    return FamilyKeys._(_encode(await key('group')), SecretKey(await key('data')), SecretKey(await key('names')));
  }

  static String _encode(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

  /// Nome opaco con cui [key] compare nel database.
  Future<String> remoteName(String key) async =>
      _names[key] ??= _encode((await _hmac.calculateMac(utf8.encode(key), secretKey: _nameKey)).bytes.sublist(0, 16));

  /// [place] lega il contenuto alla sua posizione: spostato altrove non si apre.
  Future<String> encrypt(List<int> bytes, String place) async {
    final box = await _aes.encrypt(bytes, secretKey: _dataKey, aad: utf8.encode(place));
    return base64.encode(box.concatenation());
  }

  /// `null` se il contenuto è danneggiato o cifrato con un'altra chiave.
  Future<Uint8List?> decrypt(String value, String place) async {
    try {
      final box = SecretBox.fromConcatenation(base64.decode(value), nonceLength: 12, macLength: 16);
      return Uint8List.fromList(await _aes.decrypt(box, secretKey: _dataKey, aad: utf8.encode(place)));
    } on Object {
      return null;
    }
  }
}
