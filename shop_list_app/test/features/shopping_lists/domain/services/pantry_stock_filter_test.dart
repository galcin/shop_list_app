import 'package:flutter_test/flutter_test.dart';
import 'package:shop_list_app/features/pantry/domain/entities/pantry_item.dart';
import 'package:shop_list_app/features/recipes/domain/services/ingredient_aggregator.dart';
import 'package:shop_list_app/features/shopping_lists/domain/services/pantry_stock_filter.dart';

PantryItem _pantryItem({
  int? productId,
  required String name,
  required double quantity,
  required String unit,
  bool isDeleted = false,
}) {
  final now = DateTime.now();
  return PantryItem(
    productId: productId,
    name: name,
    quantity: quantity,
    unit: unit,
    categoryId: 1,
    purchasedDate: now,
    createdAt: now,
    updatedAt: now,
    isDeleted: isDeleted,
  );
}

void main() {
  group('PantryStockFilter', () {
    const filter = PantryStockFilter();

    test('drops an ingredient fully covered by pantry stock', () {
      final ingredients = [
        const AggregatedIngredient(
            productId: 1, name: 'Eggs', unit: 'pcs', quantity: 1),
      ];
      final pantry = [
        _pantryItem(productId: 1, name: 'Eggs', quantity: 10, unit: 'pcs'),
      ];

      final result = filter.apply(ingredients, pantry);

      expect(result.ingredients, isEmpty);
      expect(result.coveredCount, 1);
    });

    test(
        'reduces quantity to the shortfall when pantry only partially covers it',
        () {
      final ingredients = [
        const AggregatedIngredient(
            productId: 1, name: 'Flour', unit: 'g', quantity: 500),
      ];
      final pantry = [
        _pantryItem(productId: 1, name: 'Flour', quantity: 200, unit: 'g'),
      ];

      final result = filter.apply(ingredients, pantry);

      expect(result.ingredients, hasLength(1));
      expect(result.ingredients.single.quantity, 300);
      expect(result.coveredCount, 0);
    });

    test('keeps the ingredient unchanged when units differ', () {
      final ingredients = [
        const AggregatedIngredient(
            productId: 1, name: 'Flour', unit: 'kg', quantity: 1),
      ];
      final pantry = [
        _pantryItem(productId: 1, name: 'Flour', quantity: 500, unit: 'g'),
      ];

      final result = filter.apply(ingredients, pantry);

      expect(result.ingredients, hasLength(1));
      expect(result.ingredients.single.quantity, 1);
      expect(result.coveredCount, 0);
    });

    test('falls back to normalised name matching when there is no product id',
        () {
      final ingredients = [
        const AggregatedIngredient(
            productId: null, name: 'Fresh Basil', unit: 'bunch', quantity: 1),
      ];
      final pantry = [
        _pantryItem(
            productId: null, name: 'fresh   BASIL', quantity: 2, unit: 'bunch'),
      ];

      final result = filter.apply(ingredients, pantry);

      expect(result.ingredients, isEmpty);
      expect(result.coveredCount, 1);
    });

    test('ignores deleted or empty pantry items', () {
      final ingredients = [
        const AggregatedIngredient(
            productId: 1, name: 'Eggs', unit: 'pcs', quantity: 1),
      ];
      final pantry = [
        _pantryItem(
            productId: 1,
            name: 'Eggs',
            quantity: 10,
            unit: 'pcs',
            isDeleted: true),
        _pantryItem(productId: 1, name: 'Eggs', quantity: 0, unit: 'pcs'),
      ];

      final result = filter.apply(ingredients, pantry);

      expect(result.ingredients, hasLength(1));
      expect(result.coveredCount, 0);
    });

    test('keeps unmeasured ingredients ("to taste") untouched', () {
      final ingredients = [
        const AggregatedIngredient(
            productId: 1, name: 'Salt', unit: '', note: 'to taste'),
      ];
      final pantry = [
        _pantryItem(productId: 1, name: 'Salt', quantity: 1, unit: 'kg'),
      ];

      final result = filter.apply(ingredients, pantry);

      expect(result.ingredients, hasLength(1));
      expect(result.coveredCount, 0);
    });

    test('returns ingredients unchanged when the pantry is empty', () {
      final ingredients = [
        const AggregatedIngredient(
            productId: 1, name: 'Eggs', unit: 'pcs', quantity: 1),
      ];

      final result = filter.apply(ingredients, const []);

      expect(result.ingredients, same(ingredients));
      expect(result.coveredCount, 0);
    });
  });
}
