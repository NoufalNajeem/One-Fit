import 'dart:convert';
import 'dart:io';

import 'package:fit_one/core/models/diet_models.dart';
import 'package:fit_one/core/models/fitness_models.dart';

/// The real food and diet catalogues, read from disk.
List<DietFood> loadDietCatalog() {
  final foods = {
    for (final m in (jsonDecode(
      File('assets/data/foods.json').readAsStringSync(),
    ) as List).whereType<Map>())
      m['id'] as String: FoodItem.fromMap(m),
  };
  return [
    for (final m in (jsonDecode(
      File('assets/data/diet_catalog.json').readAsStringSync(),
    ) as List).whereType<Map>())
      if (foods[m['id']] != null)
        DietFood(food: foods[m['id']]!, entry: DietCatalogEntry.fromMap(m)),
  ];
}
