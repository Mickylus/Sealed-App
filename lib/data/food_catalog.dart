import 'dart:convert';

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

  /// Alimenti che corrispondono a [name], i più vicini prima: chi ha un nome o
  /// un sinonimo che inizia con quello scritto, poi chi lo contiene. Se il nome
  /// intero non trova nulla si cerca ogni parola, così "speck affumicato"
  /// propone comunque lo speck.
  List<Food> similarTo(String name) {
    final key = searchKey(name);
    if (key.length < 2) return const [];
    int rank(Food food) {
      final texts = [food.it, food.en].expand((t) => [t.name, ...t.aliases]).map(searchKey);
      if (texts.any((t) => t == key)) return 0;
      if (texts.any((t) => t.startsWith(key))) return 1;
      if (texts.any((t) => t.contains(key))) return 2;
      return 3;
    }

    var found = foods.where((f) => f.matches(key)).toList();
    if (found.isEmpty) {
      final words = key.split(' ').where((word) => word.length >= 4).toList();
      found = foods.where((f) => words.any(f.matches)).toList();
    }
    final ranks = {for (final food in found) food.id: rank(food)};
    // L'ordinamento di Dart non è stabile: a parità di vicinanza conta l'ordine del catalogo.
    final order = {for (final (i, food) in found.indexed) food.id: i};
    return found
      ..sort((a, b) {
        final byRank = ranks[a.id]!.compareTo(ranks[b.id]!);
        return byRank != 0 ? byRank : order[a.id]!.compareTo(order[b.id]!);
      });
  }

  /// Categoria più adatta a un alimento chiamato [name], se il catalogo ne ha una.
  String? groupFor(String name) => similarTo(name).firstOrNull?.group;

  factory FoodCatalog.fromJson(Map<String, dynamic> json) => FoodCatalog(
        foods: (json['foods'] as List<dynamic>).map((f) => Food.fromJson(f as Map<String, dynamic>)).toList(),
        disclaimerIt: json['disclaimer'] as String? ?? '',
        disclaimerEn: json['disclaimerEn'] as String? ?? '',
        seedVersion: json['seedVersion'] as String? ?? '',
      );

  /// Il file non usa Flutter: l'app lo legge dai suoi asset, `notifier` dal disco.
  factory FoodCatalog.parse(String content) => FoodCatalog.fromJson(jsonDecode(content) as Map<String, dynamic>);
}
