import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n.dart';
import '../models/food.dart';
import '../theme.dart';
import 'stored_photo.dart';

/// Foto dell'articolo se presente, altrimenti il coperchio visto dall'alto.
class ContainerThumbnail extends StatelessWidget {
  const ContainerThumbnail({super.key, this.photoPath, this.quantity = 3});

  final String? photoPath;
  final int quantity;

  @override
  Widget build(BuildContext context) {
    final drawing = CustomPaint(painter: LidPainter(quantity: quantity), size: Size.infinite);
    final photo = photoPath;
    return photo == null ? drawing : StoredPhoto(path: photo, fallback: drawing);
  }
}

/// Segno grafico dell'app: un coperchio quadrato con la valvola al centro.
/// L'anello attorno alla valvola indica quanto è pieno il contenitore.
class LidPainter extends CustomPainter {
  const LidPainter({this.quantity = 3, this.background = SealedColors.dust});

  final int quantity;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final side = size.shortestSide;
    final center = size.center(Offset.zero);
    RRect square(double scale, double radius) => RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: side * scale, height: side * scale),
          Radius.circular(side * radius),
        );
    canvas.drawRRect(square(0.72, 0.2), Paint()..color = SealedColors.cream);
    canvas.drawRRect(
      square(0.6, 0.14),
      Paint()
        ..color = SealedColors.line
        ..style = PaintingStyle.stroke
        ..strokeWidth = side * 0.02,
    );
    final ring = Paint()
      ..color = SealedColors.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = side * 0.055
      ..strokeCap = StrokeCap.round;
    final circle = Rect.fromCircle(center: center, radius: side * 0.185);
    canvas.drawArc(circle, 0, math.pi * 2, false, ring);
    if (quantity > 0) {
      canvas.drawArc(circle, -math.pi / 2, math.pi * 2 * quantity / 3, false, ring..color = SealedColors.charcoal);
    }
    canvas.drawCircle(center, side * 0.085, Paint()..color = SealedColors.accent);
  }

  @override
  bool shouldRepaint(LidPainter old) => old.quantity != quantity || old.background != background;
}

/// Invito ad aggiungere una foto.
class PhotoPlaceholder extends StatelessWidget {
  const PhotoPlaceholder({super.key});

  @override
  Widget build(BuildContext context) => ColoredBox(
        color: SealedColors.dust,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircleAvatar(
                radius: 36,
                backgroundColor: SealedColors.cream,
                child: Icon(Icons.add_a_photo_outlined, size: 32, color: SealedColors.charcoal),
              ),
              const SizedBox(height: 12),
              Text(
                tr('Add a photo', 'Aggiungi una foto'),
                style: const TextStyle(color: SealedColors.charcoal, fontWeight: FontWeight.w500, fontSize: 16),
              ),
            ],
          ),
        ),
      );
}

/// Foto del profilo, iniziale del nome o sagoma.
class Avatar extends StatelessWidget {
  const Avatar({super.key, this.photoPath, this.name = '', this.size = 72});

  final String? photoPath;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final letters = name.trim().characters;
    final placeholder = ColoredBox(
      color: SealedColors.charcoal,
      child: Center(
        child: letters.isEmpty
            ? Icon(Icons.person, size: size * 0.55, color: SealedColors.dust)
            : Text(
                letters.first.toUpperCase(),
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: size * 0.45, color: SealedColors.cream, fontWeight: FontWeight.w600),
              ),
      ),
    );
    final photo = photoPath;
    return ClipOval(
      child: SizedBox.square(
        dimension: size,
        child: photo == null ? placeholder : StoredPhoto(path: photo, fallback: placeholder),
      ),
    );
  }
}

IconData storageIcon(StorageMode storage) => switch (storage) {
      StorageMode.pantry => Icons.shelves,
      StorageMode.freezer => Icons.severe_cold,
      StorageMode.fridge => Icons.kitchen_outlined,
      StorageMode.zero => Icons.thermostat,
    };

/// Tre tacche che mostrano quanto è pieno il contenitore.
class QuantityBar extends StatelessWidget {
  const QuantityBar({super.key, required this.quantity, this.width = 54, this.height = 6});

  final int quantity;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: height,
        child: Row(
          children: [
            for (var i = 0; i < 3; i++)
              Expanded(
                child: Container(
                  margin: EdgeInsets.only(left: i == 0 ? 0 : 3),
                  decoration: BoxDecoration(
                    color: i < quantity ? SealedColors.charcoal : SealedColors.line,
                    borderRadius: BorderRadius.circular(height),
                  ),
                ),
              ),
          ],
        ),
      );
}
