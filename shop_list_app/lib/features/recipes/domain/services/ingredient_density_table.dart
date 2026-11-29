import 'package:shop_list_app/core/database/seeder/seed_data.dart'
    show normalizeSeedName;

/// Approximate grams-per-millilitre for common kitchen staples.
///
/// Used only to merge shopping-list lines for the *same* ingredient that
/// different recipes happened to measure differently — e.g. one recipe says
/// "1 tbsp butter", another says "30 g butter". Converting volume to mass
/// needs a density, which varies per ingredient (unlike mass<->mass or
/// volume<->volume conversions, which are exact regardless of ingredient).
///
/// These are standard culinary approximations, not laboratory-precise
/// figures, and are intentionally only applied when generating a shopping
/// list — a recipe's own ingredient list is never rewritten or recalculated
/// using this table.
class IngredientDensityTable {
  IngredientDensityTable._();

  static const Map<String, double> _gramsPerMillilitre = {
    'butter': 0.959,
    'margarine': 0.959,
    'sugar': 0.85,
    'brown sugar': 0.93,
    'powdered sugar': 0.56,
    'icing sugar': 0.56,
    'flour': 0.53,
    'all purpose flour': 0.53,
    'honey': 1.42,
    'maple syrup': 1.33,
    'vegetable oil': 0.92,
    'olive oil': 0.92,
    'oil': 0.92,
    'milk': 1.03,
    'water': 1.0,
  };

  /// Grams per millilitre for an already-[normalizeSeedName]d ingredient
  /// name, or `null` when this ingredient has no known density.
  static double? gramsPerMillilitre(String normalizedName) =>
      _gramsPerMillilitre[normalizedName];
}
