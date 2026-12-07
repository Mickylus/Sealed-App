import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../state/app_state.dart';
import 'family_crypto.dart';
import 'family_data.dart';
import 'family_remote.dart';

enum FamilyConnection { idle, syncing, updated, offline, rejected }

/// L'invito porta a un gruppo che non esiste più.
class FamilyClosedException implements Exception {
  const FamilyClosedException();
}

typedef _RemoteRecord = ({String key, String? content, int modified, String by});

/// Tiene allineati i contenitori di questo dispositivo con quelli della
/// famiglia. Il dispositivo ha sempre la sua copia completa: senza rete le
/// modifiche restano in attesa e partono al collegamento successivo.
class FamilySync {
  FamilySync(this._state, this._remote);

  static const interval = Duration(seconds: 10);

  final AppState _state;
  final FamilyRemote? _remote;
  final connection = ValueNotifier(FamilyConnection.idle);
  Future<void> _queue = Future.value();
  Timer? _timer;
  Timer? _soon;
  bool _running = false;
  FamilyKeys? _keys;
  String? _keysSecret;

  bool get available => _remote != null;

  /// Controlla il gruppo periodicamente mentre l'app è in primo piano.
  void start() {
    if (_remote == null || _timer != null) return;
    _timer = Timer.periodic(interval, (_) {
      final lifecycle = WidgetsBinding.instance.lifecycleState;
      if (lifecycle == null || lifecycle == AppLifecycleState.resumed) unawaited(sync());
    });
    AppLifecycleListener(onResume: () => unawaited(sync()));
    unawaited(sync());
  }

  /// Chiamato dopo ogni salvataggio.
  void localChange() {
    if (_timer == null || (_state.family?.pending ?? 0) == 0) return;
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 600), () => unawaited(sync()));
  }

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<FamilyKeys> _keysFor(String secret) async {
    if (_keysSecret != secret) {
      _keys = await FamilyKeys.derive(secret);
      _keysSecret = secret;
    }
    return _keys!;
  }

  /// Scambia le modifiche con il gruppo. Restituisce `false` se non è riuscito.
  Future<bool> sync() async {
    final family = _state.family;
    if (_remote == null || family == null || family.closed || _running) return false;
    _running = true;
    try {
      return await _exclusive(() async {
        if (connection.value != FamilyConnection.updated) connection.value = FamilyConnection.syncing;
        try {
          await _exchange();
          connection.value = FamilyConnection.updated;
          return true;
        } on FamilyServerException catch (error) {
          debugPrint('Family sync: $error');
          connection.value = error.status < 500 ? FamilyConnection.rejected : FamilyConnection.offline;
        } catch (error) {
          debugPrint('Family sync: $error');
          connection.value = FamilyConnection.offline;
        }
        return false;
      });
    } finally {
      _running = false;
    }
  }

  Future<void> _exchange() async {
    final remote = _remote!;
    final family = _state.family;
    if (family == null || family.closed) return;
    final keys = await _keysFor(family.secret);

    final meta = await remote.meta(keys.groupId);
    if (meta == null || !meta.open) {
      family.closed = true;
      return _state.commitFamily();
    }
    if (meta.rev != family.rev || family.pending > 0) {
      final received = await _download(keys);
      // Da qui alla fine dell'unione nessuna attesa: l'utente non può modificare nel mezzo.
      final upload = _state.mergeFamily(family, received);
      family.rev = meta.rev;
      await _state.commitFamily();
      if (upload.isNotEmpty) await _upload(family, keys, upload, received);
    }
    await _downloadPhotos(family, keys);
    while (family.toClose.isNotEmpty && family.pending == 0) {
      await _close((await FamilyKeys.derive(family.toClose.first)).groupId);
      family.toClose.removeAt(0);
      await _state.commitFamily();
    }
  }

  Future<Map<String, _RemoteRecord>> _download(FamilyKeys keys) async {
    final result = <String, _RemoteRecord>{};
    for (final MapEntry(key: name, :value) in (await _remote!.items(keys.groupId)).entries) {
      final bytes = await keys.decrypt(value, name);
      if (bytes == null) continue;
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final key = json['k'] as String;
      result[key] = (
        key: key,
        content: json['c'] as String?,
        modified: (json['m'] as num).toInt(),
        by: json['b'] as String,
      );
    }
    return result;
  }

  Future<void> _upload(
    FamilyData family,
    FamilyKeys keys,
    List<String> changed,
    Map<String, _RemoteRecord> received,
  ) async {
    final values = <String, Object?>{};
    final sent = <String, (int, String)>{};
    final sentPhotos = <String>{};
    for (final key in changed) {
      final record = family.records[key];
      if (record == null) continue;
      final (content, modified, by) = (record.content, record.modified, record.by);
      final photos = photosOf(content);
      for (final photo in photos) {
        await _uploadPhoto(family, keys, photo);
      }
      final name = await keys.remoteName(key);
      final body = jsonEncode({'k': key, 'm': modified, 'b': by, 'c': content});
      values['items/$name'] = await keys.encrypt(utf8.encode(body), name);
      sent[key] = (modified, by);
      sentPhotos.addAll(photos);
      for (final old in photosOf(received[key]?.content).difference(photos)) {
        values['photos/$old'] = null;
      }
    }
    values.removeWhere((path, value) => value == null && sentPhotos.contains(path.substring('photos/'.length)));
    // `family.rev` resta quella letta prima: il prossimo controllo riscarica e
    // trova anche le modifiche arrivate da altri nel frattempo.
    values['meta/r'] = randomId();
    await _remote!.patch(keys.groupId, values);
    for (final MapEntry(:key, value: version) in sent.entries) {
      final record = family.records[key];
      if (record != null && (record.modified, record.by) == version) record.synced = true;
    }
    await _state.commitFamily();
  }

  /// Campi con una foto: nome nei dati del dispositivo → nome nei dati condivisi.
  static const photoFields = {'photoPath': 'photo', 'containerPhotoPath': 'containerPhoto'};

  /// Identificativi delle foto contenute in un dato condiviso.
  static Set<String> photosOf(String? content) {
    if (content == null) return {};
    final json = jsonDecode(content);
    return json is Map ? {for (final field in photoFields.values) ?json[field] as String?} : {};
  }

  Future<void> _uploadPhoto(FamilyData family, FamilyKeys keys, String id) async {
    if (family.uploaded.contains(id)) return;
    final path = family.photoIds.entries.where((e) => e.value == id).firstOrNull?.key;
    final bytes = path == null ? null : await _state.readPhoto(path);
    if (bytes == null) return;
    await _remote!.patch(keys.groupId, {'photos/$id': await keys.encrypt(bytes, id)});
    family.uploaded.add(id);
  }

  Future<void> _downloadPhotos(FamilyData family, FamilyKeys keys) async {
    for (final id in _state.missingPhotos()) {
      final value = await _remote!.photo(keys.groupId, id);
      final bytes = value == null ? null : await keys.decrypt(value, id);
      if (bytes != null && identical(family, _state.family)) await _state.storeFamilyPhoto(id, bytes);
    }
  }

  Future<void> _close(String group) async {
    final meta = await _remote!.meta(group);
    if (meta == null || !meta.open) return;
    await _remote.patch(group, {'meta/s': 'closed', 'items': null, 'photos': null});
  }

  Future<void> _open(FamilyData family) async {
    final keys = await _keysFor(family.secret);
    await _remote!.patch(keys.groupId, {
      'meta': {'s': 'open', 'r': randomId()},
    });
  }

  /// Crea una famiglia con i contenitori di questo dispositivo.
  Future<void> create(String name) async {
    await _exclusive(() async {
      final family = FamilyData(secret: randomToken(32), name: name, memberId: randomId());
      await _open(family);
      await _state.setFamily(family);
    });
    await sync();
  }

  /// Entra nel gruppo unendo gli inventari; per i contenitori presenti in
  /// entrambi vale la versione della famiglia.
  Future<void> join(FamilyInvite invite) async {
    await _exclusive(() async {
      final keys = await _keysFor(invite.secret);
      final meta = await _remote!.meta(keys.groupId);
      if (meta == null || !meta.open) throw const FamilyClosedException();
      final received = await _download(keys);

      final old = _state.family;
      final previous = received['i:previous']?.content;
      // Nuovo codice della stessa famiglia: le modifiche non ancora inviate valgono ancora.
      final sameFamily = old != null &&
          previous != null &&
          (jsonDecode(previous) as Map)['id'] == (await FamilyKeys.derive(old.secret)).groupId;
      final family = FamilyData(
        secret: invite.secret,
        name: invite.name,
        memberId: randomId(),
        photoIds: {...?old?.photoIds},
        records: {
          if (sameFamily)
            for (final MapEntry(:key, :value) in old.records.entries)
              if (const ['c:', 'o:', 'f:'].any(key.startsWith))
                key: SharedRecord(content: value.content, modified: value.modified, by: value.by),
        },
      );
      await _state.setFamily(family, yieldTo: {
        'i:name',
        if (!sameFamily)
          for (final record in received.values)
            if (record.content != null) record.key,
      });
    });
    await sync();
  }

  /// Esce dalla famiglia conservando una copia dei contenitori. L'ultimo che
  /// esce cancella i dati online.
  Future<void> leave() => _exclusive(() async {
        final family = _state.family;
        if (family == null) return;
        if (_remote != null && !family.closed) {
          try {
            await _farewell(family).timeout(const Duration(seconds: 20));
          } catch (error) {
            debugPrint('Family leave: $error'); // Senza rete si esce comunque.
          }
        }
        await _state.setFamily(null);
        connection.value = FamilyConnection.idle;
      });

  Future<void> _farewell(FamilyData family) async {
    await _exchange();
    if (family.closed) return;
    family.leaving = true;
    family.members.remove(family.memberId);
    await _state.commitFamily();
    if (family.members.isEmpty) {
      await _close((await _keysFor(family.secret)).groupId);
    } else {
      await _exchange();
    }
  }

  /// Sposta la famiglia su un nuovo codice: chi ha solo quello vecchio resta fuori.
  Future<bool> renewCode() async {
    final ready = await _exclusive(() async {
      final old = _state.family!;
      await _exchange();
      if (old.closed) return false;
      final family = FamilyData(
        secret: randomToken(32),
        name: old.name,
        memberId: old.memberId,
        photoIds: {...old.photoIds},
        previous: (await _keysFor(old.secret)).groupId,
        toClose: [...old.toClose, old.secret],
        records: {
          for (final MapEntry(:key, :value) in old.records.entries)
            if (const ['c:', 'o:', 'f:'].any(key.startsWith))
              key: SharedRecord(content: value.content, modified: value.modified, by: value.by),
        },
      );
      await _open(family);
      await _state.setFamily(family);
      return true;
    });
    if (ready) await sync();
    return ready;
  }
}
