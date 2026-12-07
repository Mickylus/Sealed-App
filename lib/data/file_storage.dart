import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'app_storage.dart';

/// Salva i dati in un file JSON nella cartella documenti dell'app, con
/// scrittura atomica (file temporaneo + rename) per non corrompere i dati.
class FileAppStorage implements AppStorage {
  FileAppStorage({Directory? root}) : _root = root; // ignore: prefer_initializing_formals

  Directory? _root;

  Future<Directory> _dir() async => _root ??= await getApplicationDocumentsDirectory();

  Future<File> _file() async => File('${(await _dir()).path}${Platform.pathSeparator}sealed-data.json');

  @override
  Future<AppData> load() async {
    final file = await _file();
    if (!await file.exists()) return AppData();
    final content = await file.readAsString();
    if (content.trim().isEmpty) return AppData();
    try {
      return AppData.fromJson(jsonDecode(content) as Map<String, dynamic>);
    } catch (_) {
      // Mette da parte il file illeggibile: il prossimo salvataggio lo sovrascriverebbe.
      await file.copy('${file.path}.illeggibile-${DateTime.now().millisecondsSinceEpoch}');
      rethrow;
    }
  }

  @override
  Future<void> save(AppData data) async {
    final file = await _file();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(const JsonEncoder.withIndent('  ').convert(data.toJson()), flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<String> storePhoto(List<int> bytes, {String extension = 'jpg'}) async {
    final photos = Directory('${(await _dir()).path}${Platform.pathSeparator}photos');
    await photos.create(recursive: true);
    final file = File('${photos.path}${Platform.pathSeparator}${DateTime.now().microsecondsSinceEpoch}.$extension');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  @override
  Future<Uint8List?> readPhoto(String path) async {
    final file = File(path);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> deletePhoto(String path) async {
    final file = File(path);
    if (await file.exists()) await file.delete();
  }
}
