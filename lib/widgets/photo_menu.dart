import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../platform/platform.dart';
import 'common.dart';

enum PhotoChoice { camera, gallery, remove }

Future<PhotoChoice?> showPhotoMenu(BuildContext context, {required bool canRemove}) =>
    showModalBottomSheet<PhotoChoice>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MenuRow(
              icon: Icons.photo_camera_outlined,
              label: tr('Take a photo', 'Scatta una foto'),
              onTap: () => Navigator.pop(context, PhotoChoice.camera),
            ),
            MenuRow(
              icon: Icons.photo_library_outlined,
              label: tr('Choose from library', 'Scegli dalla galleria'),
              onTap: () => Navigator.pop(context, PhotoChoice.gallery),
            ),
            if (canRemove)
              MenuRow(
                icon: Icons.delete_outline,
                label: tr('Remove photo', 'Rimuovi foto'),
                onTap: () => Navigator.pop(context, PhotoChoice.remove),
              ),
          ],
        ),
      ),
    );

/// Scatta o sceglie una foto; `null` se si annulla o non è possibile.
Future<Uint8List?> pickPhoto(BuildContext context, PhotoChoice choice, {double maxWidth = 1600}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    return await pickPhotoBytes(camera: choice == PhotoChoice.camera, maxWidth: maxWidth);
  } catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(tr('Could not open the photo: $error', 'Impossibile aprire la foto: $error'))),
    );
    return null;
  }
}
