import 'package:flutter/material.dart';
import 'package:shop_list_app/features/recipes/domain/entities/recipe.dart';

/// `true` when [recipe] has at least one ingredient line that needs a user
/// decision — a substitution choice (`alternatives`) or an include/exclude
/// toggle (explicit `optional` flag on a measured line) — before its
/// ingredients can be added to a shopping list. Plain lines, and lines whose
/// only "optional" signal is a missing quantity ("salt to taste"), never need
/// a decision and are always included as-is.
bool recipeNeedsIngredientChoices(Recipe recipe) => recipe.ingredients
    .any((i) => i.hasAlternatives || (i.optional && i.quantity != null));

/// Shows a bottom sheet letting the user pick a substitute product for
/// ingredient lines that have [Ingredient.alternatives], and include/exclude
/// lines explicitly marked [Ingredient.optional]. Returns the resolved,
/// flattened ingredient list to add to the shopping list, or `null` if the
/// user cancelled.
Future<List<Ingredient>?> showIngredientSubstitutionSheet(
  BuildContext context,
  Recipe recipe,
) {
  return showModalBottomSheet<List<Ingredient>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _IngredientSubstitutionSheet(recipe: recipe),
  );
}

class _IngredientSubstitutionSheet extends StatefulWidget {
  const _IngredientSubstitutionSheet({required this.recipe});
  final Recipe recipe;

  @override
  State<_IngredientSubstitutionSheet> createState() =>
      _IngredientSubstitutionSheetState();
}

class _IngredientSubstitutionSheetState
    extends State<_IngredientSubstitutionSheet> {
  /// Per ingredient index: -1 = excluded, 0 = primary product, 1..n =
  /// `alternatives[choice - 1]`.
  late final List<int> _choices;

  @override
  void initState() {
    super.initState();
    _choices = List<int>.filled(widget.recipe.ingredients.length, 0);
  }

  void _submit() {
    final ingredients = widget.recipe.ingredients;
    final resolved = <Ingredient>[];
    for (var i = 0; i < ingredients.length; i++) {
      final choice = _choices[i];
      if (choice == -1) continue;
      final ing = ingredients[i];
      resolved.add(choice == 0
          ? ing
          : ing.alternatives[choice - 1].toIngredient(optional: ing.optional));
    }
    Navigator.of(context).pop(resolved);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ingredients = widget.recipe.ingredients;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: colors.onSurfaceVariant.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Customize ingredients',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Swap a product or skip an optional add-in before this '
                  'recipe goes on your list.',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 13,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: ingredients.length,
                itemBuilder: (_, i) =>
                    _buildRow(context, colors, i, ingredients[i]),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 8, 20, MediaQuery.of(context).padding.bottom + 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel',
                          style: TextStyle(fontFamily: 'Poppins')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _submit,
                      child: const Text('Add to list',
                          style: TextStyle(fontFamily: 'Poppins')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(
      BuildContext context, ColorScheme colors, int i, Ingredient ing) {
    final hasAlternatives = ing.hasAlternatives;
    final isOptionalOnly = !hasAlternatives && ing.optional;
    if (!hasAlternatives && !isOptionalOnly) return const SizedBox.shrink();

    if (isOptionalOnly) {
      return CheckboxListTile(
        value: _choices[i] != -1,
        onChanged: (v) => setState(() => _choices[i] = (v ?? true) ? 0 : -1),
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(ing.name,
            style: const TextStyle(
                fontFamily: 'Poppins', fontWeight: FontWeight.w600)),
        subtitle: Text(ing.quantityLabel,
            style: TextStyle(
                fontFamily: 'Poppins', color: colors.onSurfaceVariant)),
      );
    }

    final options = <Widget>[
      RadioListTile<int>(
        value: 0,
        groupValue: _choices[i],
        onChanged: (v) => setState(() => _choices[i] = v!),
        dense: true,
        title: Text(ing.name, style: const TextStyle(fontFamily: 'Poppins')),
        subtitle: Text(ing.quantityLabel,
            style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 12,
                color: colors.onSurfaceVariant)),
      ),
      for (var j = 0; j < ing.alternatives.length; j++)
        RadioListTile<int>(
          value: j + 1,
          groupValue: _choices[i],
          onChanged: (v) => setState(() => _choices[i] = v!),
          dense: true,
          title: Text(ing.alternatives[j].name,
              style: const TextStyle(fontFamily: 'Poppins')),
          subtitle: Text(ing.alternatives[j].quantityLabel,
              style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 12,
                  color: colors.onSurfaceVariant)),
        ),
      if (ing.optional)
        RadioListTile<int>(
          value: -1,
          groupValue: _choices[i],
          onChanged: (v) => setState(() => _choices[i] = v!),
          dense: true,
          title: Text('Skip this ingredient',
              style: TextStyle(
                  fontFamily: 'Poppins', color: colors.onSurfaceVariant)),
        ),
    ];

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 6, 20, 6),
      decoration: BoxDecoration(
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Text(
              'Choose one',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                color: colors.primary,
              ),
            ),
          ),
          ...options,
        ],
      ),
    );
  }
}
