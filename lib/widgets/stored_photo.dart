import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../state/app_scope.dart';

/// Foto salvata dall'app, letta dall'archivio del telefono o del browser.
/// Mostra [fallback] mentre carica o se la foto non c'è più.
class StoredPhoto extends StatelessWidget {
  const StoredPhoto({super.key, required this.path, required this.fallback});

  final String path;
  final Widget fallback;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.hasBoundedWidth ? constraints.maxWidth : 400.0;
          final pixels = (width * MediaQuery.devicePixelRatioOf(context) * 1.5).ceil();
          final original = _StoredPhotoProvider(path, AppScope.read(context).readPhoto);
          return _image(
            ResizeImage(original, width: pixels < 1 ? 1 : pixels, allowUpscaling: false),
            // Alcune versioni di Safari non sanno ridimensionare: si usa la foto intera.
            onError: kIsWeb ? _image(original, onError: fallback) : fallback,
          );
        },
      );

  Widget _image(ImageProvider image, {required Widget onError}) => Image(
        image: image,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        gaplessPlayback: true,
        frameBuilder: (_, child, frame, _) => frame == null ? fallback : child,
        errorBuilder: (_, _, _) => onError,
      );
}

@immutable
class _StoredPhotoProvider extends ImageProvider<_StoredPhotoProvider> {
  const _StoredPhotoProvider(this.path, this.read);

  final String path;
  final Future<Uint8List?> Function(String path) read;

  @override
  Future<_StoredPhotoProvider> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_StoredPhotoProvider key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final bytes = await read(path);
    if (bytes == null || bytes.isEmpty) throw StateError('Missing photo: $path');
    return decode(await ui.ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(Object other) => other is _StoredPhotoProvider && other.path == path;

  @override
  int get hashCode => path.hashCode;
}
