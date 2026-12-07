import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_storage.dart';
import '../data/file_storage.dart';
import 'types.dart';

AppStorage createStorage() => FileAppStorage();

final webAppStatus = ValueNotifier(const WebAppStatus());

Future<void> startWebApp() async {}

void applyWebAppUpdate() {}

EdgeInsets browserSafeArea() => EdgeInsets.zero;

Future<SaveOutcome> saveBackupFile(String name, Uint8List bytes) async {
  if (Platform.isAndroid || Platform.isIOS) {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$name');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path, mimeType: 'application/json')], subject: name),
    );
    return SaveOutcome.shared;
  }
  final uri = await FilePicker.saveFile(fileName: name, bytes: bytes, mimeType: 'application/json');
  return uri == null ? SaveOutcome.cancelled : SaveOutcome.saved;
}

Future<String?> pickBackupText() async {
  final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['json']);
  return files.isEmpty ? null : files.first.xFile.readAsString();
}

Future<Uint8List?> pickPhotoBytes({required bool camera, double maxWidth = 1600}) async {
  final image = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    maxWidth: maxWidth,
    imageQuality: 80,
  );
  return image?.readAsBytes();
}

/// Sceglie una foto e vi cerca un QR: `null` se si annulla, stringa vuota se non ce ne sono.
Future<String?> readQrFromPhoto(MobileScannerController controller) async {
  final image = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (image == null) return null;
  final capture = await controller.analyzeImage(image.path, formats: const [BarcodeFormat.qrCode]);
  return capture?.barcodes.map((b) => b.rawValue).nonNulls.firstOrNull ?? '';
}
