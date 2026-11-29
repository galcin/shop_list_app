import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/core/utils/app_logger.dart';
import 'package:shop_list_app/features/meal_planning/domain/repositories/i_meal_plan_repository.dart';
import 'package:shop_list_app/features/pantry/domain/repositories/i_pantry_repository.dart';
import 'package:shop_list_app/features/products/domain/repositories/i_product_repository.dart';
import 'package:shop_list_app/features/recipes/domain/repositories/i_recipe_repository.dart';
import 'package:shop_list_app/features/recipes/domain/services/ingredient_aggregator.dart';
import 'package:shop_list_app/features/shopping_lists/domain/entities/shopping_list_entity.dart';
import 'package:shop_list_app/features/shopping_lists/domain/repositories/i_shopping_list_repository.dart';
import 'package:shop_list_app/features/shopping_lists/domain/services/pantry_stock_filter.dart';
import 'package:shop_list_app/features/shopping_lists/domain/services/shopping_item_builder.dart';

/// Result of [GenerateShoppingListFromPlanUseCase]: the new list's id, plus
/// how many ingredient lines were skipped because the pantry already had
/// enough in stock.
class GeneratedShoppingList {
  const GeneratedShoppingList({
    required this.listId,
    required this.itemCount,
    required this.coveredByPantryCount,
  });

  final int listId;
  final int itemCount;
  final int coveredByPantryCount;
}

/// Generates a shopping list from a meal plan by aggregating the ingredients
/// of every assigned recipe. Items keep their product and category links so
/// the list can be grouped by aisle and show product photos. Ingredients
/// already covered by pantry stock are left off the list.
class GenerateShoppingListFromPlanUseCase {
  GenerateShoppingListFromPlanUseCase(
    this._mealPlanRepository,
    this._recipeRepository,
    this._shoppingListRepository,
    this._productRepository,
    this._pantryRepository,
  );

  final IMealPlanRepository _mealPlanRepository;
  final IRecipeRepository _recipeRepository;
  final IShoppingListRepository _shoppingListRepository;
  final IProductRepository _productRepository;
  final IPantryRepository _pantryRepository;

  /// Returns the newly created shopping list's details on [Right], or a
  /// [ValidationFailure]/[DatabaseFailure] on [Left].
  Future<Either<Failure, GeneratedShoppingList>> call({
    required int planId,
    required String listName,
  }) async {
    try {
      final recipeIds = await _mealPlanRepository.getAssignedRecipeIds(planId);
      if (recipeIds.isEmpty) {
        return const Left(
            ValidationFailure('No recipes assigned in this meal plan'));
      }

      final recipes = await _recipeRepository.getRecipesByIds(recipeIds);
      if (recipes.isEmpty) {
        return const Left(DatabaseFailure('Failed to fetch recipe details'));
      }

      // A recipe planned twice should be shopped for twice.
      final expanded = [
        for (final id in recipeIds) ...recipes.where((r) => r.id == id),
      ];
      final aggregated = const IngredientAggregator().aggregate(expanded);

      final pantryItems = await _pantryRepository.getAll();
      final filtered = const PantryStockFilter().apply(aggregated, pantryItems);

      final listId = await _shoppingListRepository.save(
        ShoppingListEntity(
          name: listName.trim().isEmpty ? 'Meal Plan Shopping List' : listName,
          createdAt: DateTime.now(),
        ),
      );
      if (listId <= 0) {
        return const Left(DatabaseFailure('Failed to create shopping list'));
      }

      final items = await ShoppingItemBuilder(_productRepository)
          .build(listId: listId, ingredients: filtered.ingredients);
      if (items.isNotEmpty) {
        await _shoppingListRepository.addItems(items);
      }
      return Right(GeneratedShoppingList(
        listId: listId,
        itemCount: items.length,
        coveredByPantryCount: filtered.coveredCount,
      ));
    } catch (e) {
      AppLogger.instance
          .error('GenerateShoppingListFromPlanUseCase: Error occurred: $e');
      return Left(DatabaseFailure(e.toString()));
    }
  }
}
