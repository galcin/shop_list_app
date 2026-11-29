import 'package:shop_list_app/core/database/seeder/seed_data.dart'
    show normalizeSeedName;
import 'package:shop_list_app/features/pantry/domain/entities/pantry_item.dart';
import 'package:shop_list_app/features/recipes/domain/services/ingredient_aggregator.dart';

/// Reduces aggregated shopping-list quantities by what's already in stock in
/// the pantry, so e.g. a recipe that needs 1 egg doesn't add "Eggs" to the
/// list when the pantry already has 10.
///
/// Matching mirrors [IngredientAggregator]: by catalogue product id when
/// available, otherwise by normalised name — and always by unit, so a
/// mismatched unit (which we can't safely convert) never causes the wrong
/// quantity to be subtracted. Ingredients fully covered by pantry stock are
/// dropped entirely instead of being kept as a zero-quantity line.
class PantryStockFilter {
  const PantryStockFilter();

  /// Returns the ingredients still needed after subtracting pantry stock,
  /// along with how many lines were removed because the pantry already had
  /// enough.
  PantryStockFilterResult apply(
    List<AggregatedIngredient> ingredients,
    List<PantryItem> pantryItems,
  ) {
    if (pantryItems.isEmpty) {
      return PantryStockFilterResult(ingredients: ingredients, coveredCount: 0);
    }

    final stockByKey = <String, double>{};
    for (final item in pantryItems) {
      if (item.isDeleted || item.quantity <= 0) continue;
      final key = _key(item.productId, item.name, item.unit);
      stockByKey[key] = (stockByKey[key] ?? 0) + item.quantity;
    }

    final result = <AggregatedIngredient>[];
    var coveredCount = 0;
    for (final ingredient in ingredients) {
      final needed = ingredient.quantity;
      if (needed == null) {
        // Unmeasured staples ("salt to taste") can't be compared against a
        // pantry quantity — always keep them.
        result.add(ingredient);
        continue;
      }

      final key = _key(ingredient.productId, ingredient.name, ingredient.unit);
      final inStock = stockByKey[key] ?? 0;
      if (inStock <= 0) {
        result.add(ingredient);
        continue;
      }

      final remaining = needed - inStock;
      if (remaining <= 0) {
        coveredCount++;
        continue; // Fully covered by what's already in the pantry.
      }
      result.add(AggregatedIngredient(
        productId: ingredient.productId,
        name: ingredient.name,
        unit: ingredient.unit,
        quantity: remaining,
        note: ingredient.note,
      ));
    }
    return PantryStockFilterResult(
        ingredients: result, coveredCount: coveredCount);
  }

  String _key(int? productId, String name, String unit) {
    final identity =
        productId != null ? 'p:$productId' : 'n:${normalizeSeedName(name)}';
    return '$identity|$unit';
  }
}

class PantryStockFilterResult {
  const PantryStockFilterResult({
    required this.ingredients,
    required this.coveredCount,
  });

  final List<AggregatedIngredient> ingredients;

  /// Number of ingredient lines dropped because the pantry already had
  /// enough in stock.
  final int coveredCount;
}
