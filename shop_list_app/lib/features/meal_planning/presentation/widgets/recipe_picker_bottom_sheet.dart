import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_list_app/features/meal_planning/domain/entities/meal_slot.dart';
import 'package:shop_list_app/features/meal_planning/domain/entities/meal_type.dart';
import 'package:shop_list_app/features/meal_planning/presentation/providers/meal_plan_providers.dart';
import 'package:shop_list_app/features/recipes/presentation/providers/recipe_providers.dart';
import 'package:shop_list_app/features/recipes/presentation/widgets/recipe_image.dart';

const String _kAllCategories = 'All Categories';

/// Default recipe category to pre-select based on the meal slot being
/// filled, so e.g. picking a breakfast slot starts filtered to breakfast
/// recipes. The user can still change or clear the filter.
const Map<MealType, String> _defaultCategoryByMealType = {
  MealType.breakfast: 'Breakfast',
};

/// Bottom sheet for picking a recipe to assign to a meal slot.
class RecipePickerBottomSheet extends ConsumerStatefulWidget {
  const RecipePickerBottomSheet({
    super.key,
    required this.slot,
    this.excludedRecipeIds = const {},
  });

  final MealSlot slot;

  /// Recipe ids already assigned to another slot of the same meal type on
  /// this day — shown but disabled, since re-adding the same recipe is
  /// pointless (increase its servings instead of planning it twice).
  final Set<int> excludedRecipeIds;

  @override
  ConsumerState<RecipePickerBottomSheet> createState() =>
      _RecipePickerBottomSheetState();
}

class _RecipePickerBottomSheetState
    extends ConsumerState<RecipePickerBottomSheet> {
  String _searchQuery = '';
  String? _selectedCategory;
  bool _categoryDefaultApplied = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final recipesAsync = ref.watch(recipeListProvider);
    final categoriesAsync = ref.watch(recipeCategoriesProvider);

    final defaultCategory = _defaultCategoryByMealType[widget.slot.mealType];
    if (!_categoryDefaultApplied &&
        defaultCategory != null &&
        (categoriesAsync.asData?.value.contains(defaultCategory) ?? false)) {
      _categoryDefaultApplied = true;
      _selectedCategory = defaultCategory;
    }

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag handle
          Container(
            margin: const EdgeInsets.symmetric(vertical: 8),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[600],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'Select — ${_getMealLabel(widget.slot.mealType)}',
              style: TextStyle(
                color: colors.onSurface,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          // Search bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              style: TextStyle(color: colors.onSurface),
              decoration: InputDecoration(
                hintText: 'Search recipes...',
                hintStyle:
                    TextStyle(color: colors.onSurface.withValues(alpha: 0.6)),
                prefixIcon: Icon(Icons.search,
                    color: colors.onSurface.withValues(alpha: 0.6)),
                filled: true,
                fillColor: colors.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (value) {
                setState(() {
                  _searchQuery = value.toLowerCase();
                });
              },
            ),
          ),
          // Category filter
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(30),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedCategory != null &&
                          (categoriesAsync.asData?.value
                                  .contains(_selectedCategory) ??
                              false)
                      ? _selectedCategory
                      : _kAllCategories,
                  isExpanded: true,
                  icon: Icon(Icons.arrow_drop_down, color: colors.onSurface),
                  style: TextStyle(color: colors.onSurface, fontSize: 14),
                  dropdownColor: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  items: [
                    _kAllCategories,
                    ...?categoriesAsync.asData?.value,
                  ]
                      .map((c) =>
                          DropdownMenuItem<String>(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (newValue) {
                    setState(() {
                      _selectedCategory =
                          newValue == null || newValue == _kAllCategories
                              ? null
                              : newValue;
                    });
                  },
                ),
              ),
            ),
          ),
          // Recipe list
          Expanded(
            child: recipesAsync.when(
              data: (recipes) {
                final filteredRecipes = recipes.where((recipe) {
                  final matchesSearch = _searchQuery.isEmpty ||
                      (recipe.name ?? '').toLowerCase().contains(_searchQuery);
                  final matchesCategory = _selectedCategory == null ||
                      recipe.category == _selectedCategory;
                  return matchesSearch && matchesCategory;
                }).toList();

                if (filteredRecipes.isEmpty) {
                  return const Center(
                    child: Text(
                      'No recipes found',
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: filteredRecipes.length,
                  itemBuilder: (context, index) {
                    final recipe = filteredRecipes[index];
                    final alreadyPlanned = recipe.id != null &&
                        widget.excludedRecipeIds.contains(recipe.id);
                    return Card(
                      color: colors.surfaceContainerHighest,
                      margin: const EdgeInsets.only(bottom: 8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Opacity(
                        opacity: alreadyPlanned ? 0.5 : 1,
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(12),
                          leading: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: RecipeImage(
                              recipe: recipe,
                              width: 60,
                              height: 60,
                              cacheSize: 120,
                            ),
                          ),
                          title: Text(
                            recipe.name ?? 'Untitled Recipe',
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: alreadyPlanned
                              ? Text(
                                  'Already added — increase its servings instead',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color:
                                        colors.onSurface.withValues(alpha: 0.7),
                                    fontSize: 12,
                                    fontStyle: FontStyle.italic,
                                  ),
                                )
                              : recipe.description != null
                                  ? Text(
                                      recipe.description!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.onSurface
                                            .withValues(alpha: 0.7),
                                        fontSize: 12,
                                      ),
                                    )
                                  : null,
                          trailing: Icon(
                            alreadyPlanned
                                ? Icons.check_circle
                                : Icons.add_circle_outline,
                            color: alreadyPlanned
                                ? colors.onSurface.withValues(alpha: 0.4)
                                : const Color(0xFFFF6B35),
                          ),
                          onTap: alreadyPlanned
                              ? () =>
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                          'This recipe is already planned here — edit it to increase servings instead of adding it again.'),
                                    ),
                                  )
                              : () async {
                                  if (recipe.id != null) {
                                    try {
                                      await ref
                                          .read(weeklyMealPlanProvider.notifier)
                                          .assignRecipe(
                                            slotId: widget.slot.id!,
                                            recipeId: recipe.id!,
                                          );
                                      if (context.mounted) {
                                        Navigator.pop(context, true);
                                      }
                                    } catch (e) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                              content: Text(
                                                  'Could not assign recipe: $e')),
                                        );
                                      }
                                    }
                                  }
                                },
                        ),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(
                child: CircularProgressIndicator(color: Color(0xFFFF6B35)),
              ),
              error: (error, stack) => Center(
                child: Text(
                  'Error loading recipes: $error',
                  style: const TextStyle(color: Colors.red),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getMealLabel(dynamic mealType) {
    final typeStr = mealType.toString().split('.').last;
    return typeStr[0].toUpperCase() + typeStr.substring(1);
  }
}
