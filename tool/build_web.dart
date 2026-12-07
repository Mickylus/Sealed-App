import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// Compila la web app in `build/web` e genera il service worker con l'elenco
/// dei file da salvare per l'uso offline.
///
/// `dart run tool/build_web.dart --base-href /Sealed-App/`
Future<void> main(List<String> args) async {
  final index = args.indexOf('--base-href');
  final baseHref = index >= 0 && index + 1 < args.length ? args[index + 1] : '/';

  final build = await Process.start(
    'flutter',
    [
      'build', 'web', '--release', '--no-web-resources-cdn', '--base-href', baseHref, //
      ...args.where((arg) => arg.startsWith('--dart-define=')),
    ],
    mode: ProcessStartMode.inheritStdio,
    runInShell: true,
  );
  final code = await build.exitCode;
  if (code != 0) exit(code);

  final root = Directory('build/web');
  String relative(File file) => file.path.substring(root.path.length + 1).replaceAll(r'\', '/');

  // Varianti del motore grafico non usate (vedi web/flutter_bootstrap.js).
  const engine = {'canvaskit/canvaskit.js', 'canvaskit/canvaskit.wasm'};
  final unused = {'flutter_service_worker.js', '.last_build_id'};
  final hashes = <String, String>{};
  final files = root.listSync(recursive: true).whereType<File>().toList()
    ..sort((a, b) => relative(a).compareTo(relative(b)));
  for (final file in files) {
    final path = relative(file);
    if (unused.contains(path) || path.startsWith('canvaskit/') && !engine.contains(path)) {
      file.deleteSync();
    } else if (path != 'sw.js') {
      hashes[path] = sha256.convert(file.readAsBytesSync()).toString();
    }
  }
  for (final path in [...engine, 'index.html', 'main.dart.js', 'vendor/zxing/zxing_reader.wasm']) {
    if (!hashes.containsKey(path)) {
      stderr.writeln('Manca $path nella build.');
      exit(1);
    }
  }

  final template = File('tool/sw.template.js').readAsStringSync();
  final version = sha256.convert(utf8.encode(jsonEncode(hashes) + template)).toString().substring(0, 12);
  File('build/web/sw.js').writeAsStringSync(
    template
        .replaceFirst('__FILES__', const JsonEncoder.withIndent('  ').convert(hashes))
        .replaceFirst('__VERSION__', version),
  );
  final size = hashes.keys.fold<int>(0, (total, path) => total + File('build/web/$path').lengthSync());
  stdout.writeln('Versione $version: ${hashes.length} file, ${(size / 1e6).toStringAsFixed(1)} MB.');
}
