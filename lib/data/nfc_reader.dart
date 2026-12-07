import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum NfcStatus { ready, disabled, unavailable }

/// Lettura dei tag NFC tramite il codice nativo in `MainActivity.kt`.
abstract final class NfcReader {
  static const _channel = MethodChannel('sealed/nfc');

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<NfcStatus> status() async {
    try {
      return switch (await _channel.invokeMethod<String>('status')) {
        'ready' => NfcStatus.ready,
        'disabled' => NfcStatus.disabled,
        _ => NfcStatus.unavailable,
      };
    } on MissingPluginException {
      return NfcStatus.unavailable;
    }
  }

  /// Attende un tag e ne restituisce il testo; `null` se la lettura è annullata.
  static Future<String?> read() => _channel.invokeMethod<String>('read');

  static Future<void> cancel() => _channel.invokeMethod<void>('cancel');
}
