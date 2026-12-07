import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:web/web.dart' as web;

import '../data/app_storage.dart';
import '../data/indexed_db_storage.dart';
import 'types.dart';

AppStorage createStorage() => IndexedDbStorage();

// ---- Stato della web app (vedi web/app.js) --------------------------------

extension type _SealedPage._(JSObject _) implements JSObject {
  external bool get offlineReady;
  external bool get updateReady;
  external void applyUpdate();
  external JSArray<JSNumber> safeArea();
}

@JS('sealedPage')
external _SealedPage? get _page;

final webAppStatus = ValueNotifier(const WebAppStatus());
bool _persistent = false;

Future<void> startWebApp() async {
  // Decodificatore incluso nell'app: quello nativo manca in Safari e quello
  // predefinito del plugin verrebbe scaricato da un sito esterno.
  MobileScannerPlatform.instance.setWebBarcodeReader(WebBarcodeReader.zxingWasm);
  web.window.addEventListener('sealed-status', ((web.Event _) => _refreshStatus()).toJS);
  _refreshStatus();
  try {
    final storage = web.window.navigator.storage;
    _persistent = (await storage.persisted().toDart).toDart || (await storage.persist().toDart).toDart;
  } catch (_) {
    // Browser senza questa funzione: i dati si salvano comunque.
  }
  _refreshStatus();
}

void _refreshStatus() => webAppStatus.value = WebAppStatus(
      persistent: _persistent,
      offlineReady: _page?.offlineReady ?? false,
      updateReady: _page?.updateReady ?? false,
    );

void applyWebAppUpdate() => _page?.applyUpdate();

/// Margini di tacca e barra inferiore: Flutter sul web non li fornisce.
EdgeInsets browserSafeArea() {
  final values = _page?.safeArea().toDart.map((v) => v.toDartDouble).toList();
  return values == null || values.length != 4
      ? EdgeInsets.zero
      : EdgeInsets.fromLTRB(values[0], values[1], values[2], values[3]);
}

// ---- File e foto ----------------------------------------------------------

Future<SaveOutcome> saveBackupFile(String name, Uint8List bytes) async {
  const type = 'application/json';
  final file = web.File([bytes.toJS].toJS, name, web.FilePropertyBag(type: type));
  final navigator = web.window.navigator;
  final data = web.ShareData(files: [file].toJS);
  // Sull'iPhone il foglio di condivisione permette "Salva su File"; i browser
  // che non accettano file JSON usano il normale download.
  if (navigator.has('canShare') && navigator.canShare(data)) {
    try {
      await navigator.share(data).toDart;
      return SaveOutcome.shared;
    } catch (error) {
      final text = error.toString();
      if (text.contains('AbortError')) return SaveOutcome.cancelled;
      if (text.contains('NotAllowedError')) return SaveOutcome.needsTap;
    }
  }
  final url = web.URL.createObjectURL(file);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  web.document.body!.append(link);
  link
    ..click()
    ..remove();
  // Safari legge il file dopo il clic: l'indirizzo va liberato più tardi.
  Timer(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
  return SaveOutcome.saved;
}

Future<String?> pickBackupText() async {
  final file = await _pickFile('.json,application/json,text/plain');
  return file == null ? null : (await file.text().toDart).toDart;
}

/// Converte sempre in JPEG: le foto dell'iPhone possono essere HEIC.
Future<Uint8List?> pickPhotoBytes({required bool camera, double maxWidth = 1600}) async {
  final file = await _pickFile('image/*', camera: camera);
  if (file == null) return null;
  final canvas = await _draw(file, maxWidth);
  final blob = Completer<web.Blob?>();
  canvas.toBlob(((web.Blob? value) => blob.complete(value)).toJS, 'image/jpeg', 0.8.toJS);
  final result = await blob.future;
  if (result == null) throw Exception('JPEG');
  return (await result.arrayBuffer().toDart).toDart.asUint8List();
}

@JS('ZXingWASM.readBarcodes')
external JSPromise<JSArray<_QrResult>> _readBarcodes(web.ImageData image, _QrOptions options);

extension type _QrOptions._(JSObject _) implements JSObject {
  external factory _QrOptions({JSArray<JSString> formats, bool tryHarder});
}

extension type _QrResult._(JSObject _) implements JSObject {
  external bool get isValid;
  external String get text;
}

/// Sceglie una foto e vi cerca un QR: `null` se si annulla, stringa vuota se non ce ne sono.
Future<String?> readQrFromPhoto(MobileScannerController controller) async {
  final file = await _pickFile('image/*');
  if (file == null) return null;
  final canvas = await _draw(file, 2000);
  final context = canvas.getContext('2d')! as web.CanvasRenderingContext2D;
  final pixels = context.getImageData(0, 0, canvas.width, canvas.height);
  final results = await _readBarcodes(
    pixels,
    _QrOptions(formats: ['QRCode'.toJS].toJS, tryHarder: true),
  ).toDart;
  return results.toDart.where((r) => r.isValid).map((r) => r.text).firstOrNull ?? '';
}

/// Disegna la foto ridotta a [maxSide] pixel sul lato lungo, già raddrizzata.
Future<web.HTMLCanvasElement> _draw(web.File file, double maxSide) async {
  final url = web.URL.createObjectURL(file);
  try {
    final image = web.HTMLImageElement()..src = url;
    await image.decode().toDart;
    final longest = image.naturalWidth > image.naturalHeight ? image.naturalWidth : image.naturalHeight;
    final scale = longest > maxSide ? maxSide / longest : 1.0;
    final canvas = web.HTMLCanvasElement()
      ..width = (image.naturalWidth * scale).round()
      ..height = (image.naturalHeight * scale).round();
    (canvas.getContext('2d')! as web.CanvasRenderingContext2D)
        .drawImage(image, 0, 0, canvas.width, canvas.height);
    return canvas;
  } finally {
    web.URL.revokeObjectURL(url);
  }
}

web.HTMLInputElement? _input;

/// Apre il selettore del sistema. L'elemento resta nella pagina fino alla
/// scelta: Safari ignora quelli staccati.
Future<web.File?> _pickFile(String accept, {bool camera = false}) {
  _input?.remove();
  final picked = Completer<web.File?>();
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = accept;
  input.style.display = 'none';
  if (camera) input.setAttribute('capture', 'environment');
  void finish(web.File? file) {
    input.remove();
    if (!picked.isCompleted) picked.complete(file);
  }

  input
    ..onchange = ((web.Event _) => finish(input.files?.item(0))).toJS
    ..addEventListener('cancel', ((web.Event _) => finish(null)).toJS);
  _input = input;
  web.document.body!.append(input);
  input.click();
  return picked.future;
}
