import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:math';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import '../l10n.dart';
import 'app_storage.dart';

/// Persistenza nel browser: dati e foto in IndexedDB, in due archivi separati
/// così salvare un articolo non riscrive tutte le immagini.
class IndexedDbStorage implements AppStorage {
  IndexedDbStorage({this.databaseName = 'sealed'});

  static const _data = 'data';
  static const _photos = 'photos';
  static const _stateKey = 'state';

  final String databaseName;
  final _random = Random();
  Future<web.IDBDatabase>? _opening;
  int _counter = 0;

  /// Dopo una lettura fallita il contenuto precedente viene messo da parte
  /// prima di essere sovrascritto.
  bool _keepPrevious = false;

  @override
  Future<AppData> load() async {
    try {
      final content = (await _run('readonly', (tx) => tx.objectStore(_data).get(_stateKey.toJS)) as JSString?)?.toDart;
      if (content == null) return AppData();
      return AppData.fromJson(jsonDecode(content) as Map<String, dynamic>);
    } catch (_) {
      _keepPrevious = true;
      rethrow;
    }
  }

  @override
  Future<void> save(AppData data) async {
    final content = jsonEncode(data.toJson()).toJS;
    final keep = _keepPrevious;
    await _run('readwrite', (tx) {
      final store = tx.objectStore(_data);
      if (!keep) return store.put(content, _stateKey.toJS);
      final previous = store.get(_stateKey.toJS);
      previous.onsuccess = (web.Event _) {
        if (previous.result != null) {
          store.put(previous.result, 'unreadable-${DateTime.now().millisecondsSinceEpoch}'.toJS);
        }
        store.put(content, _stateKey.toJS);
      }.toJS;
      return null;
    });
    _keepPrevious = false;
  }

  @override
  Future<String> storePhoto(List<int> bytes, {String extension = 'jpg'}) async {
    // L'orologio del browser ha una precisione di un millisecondo: il contatore evita doppioni.
    final key = 'idb:${DateTime.now().millisecondsSinceEpoch}-${_counter++}-${_random.nextInt(1 << 30)}.$extension';
    // Copia: un buffer condiviso verrebbe salvato per intero.
    final value = Uint8List.fromList(bytes).toJS;
    await _run('readwrite', (tx) => tx.objectStore(_photos).put(value, key.toJS));
    return key;
  }

  @override
  Future<Uint8List?> readPhoto(String path) async =>
      (await _run('readonly', (tx) => tx.objectStore(_photos).get(path.toJS)) as JSUint8Array?)?.toDart;

  @override
  Future<void> deletePhoto(String path) => _run('readwrite', (tx) => tx.objectStore(_photos).delete(path.toJS));

  /// Chiavi presenti, per i test.
  Future<List<String>> debugKeys({required bool photos}) async {
    final keys = await _run('readonly', (tx) => tx.objectStore(photos ? _photos : _data).getAllKeys());
    return (keys! as JSArray<JSString>).toDart.map((key) => key.toDart).toList();
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) (await opening).close();
  }

  /// Simula la chiusura improvvisa della connessione, per i test.
  Future<void> debugDropConnection() async => (await _opening!).close();

  // ---- IndexedDB -----------------------------------------------------------

  /// Esegue [body] in una transazione e attende che sia davvero conclusa.
  /// Safari può chiudere la connessione mentre l'app è in secondo piano: in
  /// quel caso si riapre il database e si riprova una volta.
  Future<JSAny?> _run(String mode, web.IDBRequest? Function(web.IDBTransaction tx) body) async {
    try {
      return await _attempt(mode, body);
    } on StorageFullException {
      rethrow;
    } catch (_) {
      _opening = null;
      return _attempt(mode, body);
    }
  }

  Future<JSAny?> _attempt(String mode, web.IDBRequest? Function(web.IDBTransaction tx) body) async {
    final db = await (_opening ??= _open());
    final tx = db.transaction([_data.toJS, _photos.toJS].toJS, mode);
    final done = Completer<void>();
    tx.oncomplete = (web.Event _) {
      if (!done.isCompleted) done.complete();
    }.toJS;
    tx.onabort = (web.Event _) {
      if (!done.isCompleted) done.completeError(_failure(tx.error));
    }.toJS;
    final request = body(tx);
    await done.future;
    return request?.result;
  }

  Future<web.IDBDatabase> _open() {
    final opened = Completer<web.IDBDatabase>();
    final request = web.window.indexedDB.open(databaseName, 1);
    request.onupgradeneeded = (web.Event _) {
      final db = request.result! as web.IDBDatabase;
      db.createObjectStore(_data);
      db.createObjectStore(_photos);
    }.toJS;
    request.onsuccess = (web.Event _) {
      final db = request.result! as web.IDBDatabase;
      db.onclose = (web.Event _) {
        _opening = null;
      }.toJS;
      db.onversionchange = (web.Event _) {
        db.close();
        _opening = null;
      }.toJS;
      opened.complete(db);
    }.toJS;
    request.onerror = (web.Event _) {
      opened.completeError(_failure(request.error));
    }.toJS;
    return opened.future;
  }

  static Exception _failure(web.DOMException? error) => error?.name == 'QuotaExceededError'
      ? const StorageFullException()
      : Exception(error == null ? 'IndexedDB' : '${error.name}: ${error.message}');
}

class StorageFullException implements Exception {
  const StorageFullException();

  @override
  String toString() => tr('the storage space for this app is full', 'lo spazio disponibile per l\'app è esaurito');
}
