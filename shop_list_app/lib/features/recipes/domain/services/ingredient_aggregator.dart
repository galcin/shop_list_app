import 'package:shop_list_app/core/constants/units.dart';
import 'package:shop_list_app/core/database/seeder/seed_data.dart'
    show normalizeSeedName;
import 'package:shop_list_app/features/recipes/domain/entities/recipe.dart';
import 'package:shop_list_app/features/recipes/domain/services/ingredient_density_table.dart';

/// One line of a generated shopping list: the merged ingredients of one or
/// more recipes that refer to the same product (or, for free-text
/// ingredients, the same name) in the same unit.
class AggregatedIngredient {
  const AggregatedIngredient({
    required this.name,
    required this.unit,
    this.productId,
    this.quantity,
    this.note,
  });

  final int? productId;
  final String name;

  /// Null when none of the merged lines had a measurable quantity.
  final double? quantity;
  final String unit;
  final String? note;

  AggregatedIngredient merge(Ingredient other) {
    final a = quantity;
    final b = other.quantity;
    return AggregatedIngredient(
      productId: productId ?? other.productId,
      name: name,
      unit: unit,
      quantity: a == null ? b : (b == null ? a : a + b),
      note: note ?? other.note,
    );
  }
}

/// Merges ingredient lines across recipes.
///
/// Lines are grouped by product id when available, otherwise by normalised
/// name, and (as a first pass) by their exact unit — so the overwhelmingly
/// common case of a single consistent unit is untouched: 200 g flour + 300 g
/// flour -> 500 g flour, displayed exactly as authored.
///
/// Only when the *same* ingredient genuinely shows up with different units
/// across recipes do we reconcile them into one line, by converting into a
/// common unit:
///   - Exact conversions (always safe, regardless of ingredient): mass units
///     reconcile via grams (1 kg flour + 500 g flour -> 1500 g flour), and
///     volume units reconcile via millilitres (1 tbsp vanilla + 3 tsp
///     vanilla -> 29.6 ml vanilla).
///   - Approximate conversions (only for ingredients with a known density in
///     [IngredientDensityTable], e.g. butter, sugar, flour): mass and volume
///     reconcile together via grams (30 g butter + 1 tbsp butter -> ~44 g
///     butter), since otherwise the exact same ingredient would show up as
///     two separate "duplicate" lines just because recipes measured it
///     differently.
/// Units that can't be converted at all (pcs, clove, bunch, pinch, …) still
/// require an exact unit match, same as before.
class IngredientAggregator {
  const IngredientAggregator();

  List<AggregatedIngredient> aggregate(
    Iterable<Recipe> recipes, {
    /// Serving count to scale each recipe to, keyed by recipe id.
    Map<int, int> servingsOverride = const {},
  }) {
    // Pass 1: group by product/name identity, then by the exact unit used —
    // no conversion yet, so a single consistent unit never gets rewritten.
    final byIdentity = <String, Map<String, AggregatedIngredient>>{};
    for (final recipe in recipes) {
      final target = recipe.id != null ? servingsOverride[recipe.id!] : null;
      final scaled = target != null ? recipe.scaleServings(target) : recipe;
      for (final ing in scaled.ingredients) {
        final identity = ing.productId != null
            ? 'p:${ing.productId}'
            : 'n:${normalizeSeedName(ing.name)}';
        final byUnit = byIdentity.putIfAbsent(identity, () => {});
        final existing = byUnit[ing.unit];
        byUnit[ing.unit] = existing == null
            ? AggregatedIngredient(
                productId: ing.productId,
                name: ing.name,
                unit: ing.unit,
                quantity: ing.quantity,
                note: ing.note,
              )
            : existing.merge(ing);
      }
    }

    // Pass 2: only ingredients that ended up with more than one distinct
    // unit need reconciling; everything else is returned untouched.
    final result = <AggregatedIngredient>[];
    for (final lines in byIdentity.values) {
      if (lines.length == 1) {
        result.add(lines.values.single);
      } else {
        result.addAll(_reconcileUnits(lines.values.toList()));
      }
    }
    return result;
  }

  /// Combines lines for the same ingredient that use different (but
  /// convertible) units. Lines whose unit can't be converted at all, or
  /// that are the only line in their conversion class, are kept as-is.
  List<AggregatedIngredient> _reconcileUnits(
    List<AggregatedIngredient> lines,
  ) {
    final density = IngredientDensityTable.gramsPerMillilitre(
        normalizeSeedName(lines.first.name));

    final classes = <String, List<AggregatedIngredient>>{};
    for (final line in lines) {
      final group = Units.conversionGroup(line.unit);
      final classKey =
          group == null ? line.unit : (density != null ? 'density' : group);
      classes.putIfAbsent(classKey, () => []).add(line);
    }

    final result = <AggregatedIngredient>[];
    for (final entry in classes.entries) {
      final classLines = entry.value;
      if (classLines.length == 1) {
        result.add(classLines.single);
        continue;
      }

      final targetUnit =
          entry.key == 'density' ? Units.g : Units.baseUnitFor(entry.key);
      double? totalQty;
      String? note;
      for (final line in classLines) {
        note ??= line.note;
        final qty = line.quantity;
        if (qty == null) continue;
        final group = Units.conversionGroup(line.unit)!;
        final base = Units.toBaseUnit(line.unit, qty)!;
        final converted = (entry.key == 'density' && group == 'volume')
            ? base * density!
            : base;
        totalQty = (totalQty ?? 0) + converted;
      }
      result.add(AggregatedIngredient(
        productId: classLines.first.productId,
        name: classLines.first.name,
        unit: targetUnit,
        quantity: totalQty,
        note: note,
      ));
    }
    return result;
  }
}
