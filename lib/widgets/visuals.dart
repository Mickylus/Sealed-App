import 'package:flutter/material.dart';

import '../models/food.dart';
import 'food_icons.dart';
import 'stored_photo.dart';

/// Icona predefinita: dal nome dell'alimento, altrimenti dalla categoria.
String defaultFoodIcon(Food? food) {
  if (food == null) return 'cloche';
  const byName = {
    'uova|uovo|egg': 'egg',
    'burro|butter': 'butter',
    'formagg|cheese': 'cheese',
    'crostace|gamber|cozze|shrimp': 'shrimp',
    'pesce|salmon|tonno|baccal|trota|sgombro|fish': 'fish',
    'pollo|tacchino|chicken|turkey': 'drumstick',
    'pancetta|bacon': 'bacon',
    'salum|salam': 'salami',
    'insalata|salad': 'leaf',
    'pomodor|tomato': 'tomato',
    'verdure-dure|carot|carrot': 'carrot',
    'verdur|broccol': 'broccoli',
    'frutti-bosco|fragol|mirtill|strawberr': 'strawberry',
    'frutta-nocciolo|ciliegi|cherr': 'cherries',
    r'\buva\b|grape': 'grapes',
    'agrum|citrus': 'citrus',
    r'olio|\boil\b': 'oil',
    'caffe|coffee': 'coffee',
    'vino|wine': 'wine',
    'succhi|juice': 'bottle',
    'frutta|mela|mele|apple': 'apple',
    'zupp|minestr|soup': 'pot',
    'pizza': 'pizza',
    'gnocchi|tortellini|pasta|lasagn': 'pasta',
    r'\briso|\brice': 'rice',
    r'\bpane\b|\bbread': 'bread',
    r'\blatte\b|\bmilk': 'milk',
    'yogurt|kefir': 'yogurt',
    'gelato|ice cream': 'icecream',
    'dolci|tiramisu|budin': 'popsicle',
  };
  const byCategory = {
    'pesce': 'fish',
    'carne|salumi': 'steak',
    'formaggi|latticini': 'cheese',
    'verdur|frutta': 'carrot',
    'pane|panificati': 'bread',
    'cotti': 'pot',
    'pasta|riso|cereali': 'rice',
    'sughi|salse|conserve': 'bottle',
    'dispensa': 'cloche',
    'dolci': 'icecream',
  };
  String? find(Map<String, String> icons, String value) {
    for (final MapEntry(key: pattern, value: icon) in icons.entries) {
      if (RegExp(pattern, caseSensitive: false).hasMatch(value)) return icon;
    }
    return null;
  }

  return find(byName, food.isCustom ? food.name : food.id) ?? find(byCategory, food.it.category) ?? 'cloche';
}

class FoodVisual extends StatelessWidget {
  const FoodVisual({super.key, required this.food, this.custom, this.size = 40});

  final Food? food;
  final FoodOverride? custom;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = Center(child: FoodIcon(foodIconId(custom?.icon) ?? defaultFoodIcon(food), size: size));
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
