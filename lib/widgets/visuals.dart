import 'package:flutter/material.dart';

import '../models/food.dart';
import 'stored_photo.dart';

/// Emoji predefinita per un alimento (stessa euristica della web app).
String defaultFoodIcon(Food? food) {
  if (food == null) return '🍽️';
  bool has(String pattern, String value) => RegExp(pattern, caseSensitive: false).hasMatch(value);
  final category = food.it.category;
  if (has('uova|uovo', food.id)) return '🥚';
  if (has('pane', food.id)) return '🍞';
  if (has('burro|formaggi', food.id)) return '🧀';
  if (has('pesce|crostacei', category)) return '🐟';
  if (has('frutta|verdur|insalata|pomodor', category)) return '🥦';
  if (has('pasta|riso|zuppe|sughi|cotti', category)) return '🍲';
  if (has('carne|salumi', category)) return '🥩';
  return switch (food.state) { 'raw' => '🥩', 'cooked' => '🍲', _ => '🧀' };
}

class FoodVisual extends StatelessWidget {
  const FoodVisual({super.key, required this.food, this.custom, this.size = 40});

  final Food? food;
  final FoodOverride? custom;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = Center(
      child: Text(
        custom?.icon ?? defaultFoodIcon(food),
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: size * 0.7),
      ),
    );
    final photo = custom?.photoPath;
    return SizedBox.square(
      dimension: size,
      child: photo == null
          ? icon
          : ClipRRect(
              borderRadius: BorderRadius.circular(size * 0.25),
              child: StoredPhoto(path: photo, fallback: icon),
            ),
    );
  }
}
