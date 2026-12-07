import 'dart:convert';

import 'package:flutter/services.dart';

import '../l10n.dart';
import '../models/food.dart';

class FoodCatalog {
  const FoodCatalog({required this.foods, required this.disclaimerIt, required this.disclaimerEn, required this.seedVersion});

  final List<Food> foods;
  final String disclaimerIt;
  final String disclaimerEn;
  final String seedVersion;

  String get disclaimer => tr(disclaimerEn, disclaimerIt);

  FoodCatalog withFoods(Iterable<Food> added) => FoodCatalog(
        foods: [...foods, ...added],
        disclaimerIt: disclaimerIt,
        disclaimerEn: disclaimerEn,
        seedVersion: seedVersion,
      );

  Food? byId(String? id) {
    if (id == null) return null;
    for (final food in foods) {
      if (food.id == id) return food;
    }
    return null;
  }

  /// Gruppi in ordine di apparizione nel seed.
  List<String> get groups => {for (final food in foods) food.group}.toList();

  factory FoodCatalog.fromJson(Map<String, dynamic> json) => FoodCatalog(
        foods: (json['foods'] as List<dynamic>).map((f) => Food.fromJson(f as Map<String, dynamic>)).toList(),
        disclaimerIt: json['disclaimer'] as String? ?? '',
        disclaimerEn: json['disclaimerEn'] as String? ?? '',
        seedVersion: json['seedVersion'] as String? ?? '',
      );

  static Future<FoodCatalog> load([AssetBundle? bundle]) async {
    final content = await (bundle ?? rootBundle).loadString('assets/food.seed.json');
    return FoodCatalog.fromJson(jsonDecode(content) as Map<String, dynamic>);
  }
}
