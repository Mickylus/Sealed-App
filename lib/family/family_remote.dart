import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Indirizzo del Realtime Database. Non è un segreto: senza l'invito i dati
/// non si trovano e non si leggono. Vuoto = condivisione non disponibile.
const familyDatabaseUrl = String.fromEnvironment(
  'FAMILY_DB',
  defaultValue: 'https://sealed-app-family-default-rtdb.europe-west1.firebasedatabase.app',
);

/// Il server ha risposto con un errore.
class FamilyServerException implements Exception {
  const FamilyServerException(this.status);
  final int status;

  @override
  String toString() => 'HTTP $status';
}

/// Stato del gruppo: `s` è "open" o "closed", `r` cambia a ogni modifica.
typedef FamilyMeta = ({bool open, String? rev});

abstract class FamilyRemote {
  Future<FamilyMeta?> meta(String group);
  Future<Map<String, String>> items(String group);
  Future<String?> photo(String group, String id);

  /// Scrive insieme tutti i percorsi; `null` elimina.
  Future<void> patch(String group, Map<String, Object?> values);
}

/// Accesso al Realtime Database tramite HTTP: l'SDK web di Firebase verrebbe
/// scaricato da un altro sito e non funzionerebbe senza rete.
class FirebaseRemote implements FamilyRemote {
  FirebaseRemote(String url, {http.Client? client})
      : _base = Uri.parse(url),
        _client = client ?? http.Client();

  final Uri _base;
  final http.Client _client;

  Uri _uri(List<String> path, [Map<String, String> query = const {}]) => _base.replace(
        pathSegments: ['groups', ...path.take(path.length - 1), '${path.last}.json'],
        queryParameters: {..._base.queryParameters, ...query}.isEmpty ? null : {..._base.queryParameters, ...query},
      );

  Future<Object?> _get(List<String> path, Duration limit) async {
    final response = await _client.get(_uri(path)).timeout(limit);
    if (response.statusCode != 200) throw FamilyServerException(response.statusCode);
    return jsonDecode(utf8.decode(response.bodyBytes));
  }

  @override
  Future<FamilyMeta?> meta(String group) async {
    final json = await _get([group, 'meta'], const Duration(seconds: 15));
    return json is Map ? (open: json['s'] == 'open', rev: json['r'] as String?) : null;
  }

  @override
  Future<Map<String, String>> items(String group) async {
    final json = await _get([group, 'items'], const Duration(seconds: 30));
    return {
      if (json is Map)
        for (final MapEntry(:key, :value) in json.entries)
          if (value is String) key as String: value,
    };
  }

  @override
  Future<String?> photo(String group, String id) async =>
      await _get([group, 'photos', id], const Duration(seconds: 60)) as String?;

  @override
  Future<void> patch(String group, Map<String, Object?> values) async {
    final response = await _client
        .patch(_uri([group], {'print': 'silent'}), body: jsonEncode(values))
        .timeout(const Duration(seconds: 60));
    if (response.statusCode ~/ 100 != 2) throw FamilyServerException(response.statusCode);
  }
}
