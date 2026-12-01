# Seed data pipeline

The app ships its recipe catalogue inside the APK as JSON under `assets/data/`
and copies it into the local SQLite database once per **seed version**
(`SeedService`, `lib/core/database/seeder/`). Nothing is fetched from the
network.

| File                                  | Purpose                                                                                     |
| ------------------------------------- | ------------------------------------------------------------------------------------------- |
| `assets/data/seed_manifest.json`      | `version` the app compares against `app_meta.seed_version`; counts for reference            |
| `assets/data/product_categories.json` | Category names, emoji, colour, optional image                                               |
| `assets/data/products.json`           | Product catalogue: canonical `name`, `category`, default `unit`, `emoji`/`image`, `aliases` |
| `assets/data/recipes.json`            | Recipes whose ingredients reference products **by name or alias**                           |

## Workflow

1. Edit the JSON files (or drop agent-written batch files in `tool/seed/batches/`
   and run `dart run tool/seed/merge_batches.dart`).
2. `dart run tool/seed/validate_seed.dart` — fails on unknown categories,
   unresolved ingredient products, unknown units, duplicates and missing images.
3. `dart run tool/seed/validate_seed.dart --write-manifest --bump-version` — bump the
   seed version so installed apps re-apply the data on next launch.

Rules the seeder follows at runtime:

- Built-in rows are matched by category/product **name** and recipe **`key`**, never by id.
- Only rows still flagged `is_built_in` are updated; anything the user created or
  edited is left alone.
- The first run on a database created before seed versions existed adopts rows
  that match by name, so old installs are upgraded rather than duplicated.
- Built-in recipes whose `key` is no longer present in `recipes.json` (e.g.
  merged into another recipe, see below) are deleted on the next seed run —
  upgraded installs never keep an orphaned copy.

## Finding & merging near-duplicate recipes

Two tools support periodically sweeping `recipes.json` for recipes that are
"almost the same" (same category, high ingredient overlap, similar
instructions) and combining them, turning the ingredients that differ into
`alternatives`/`optional` lines (see schema below) instead of keeping two
near-identical recipes:

- `dart run tool/seed/find_similar_recipes.dart [--threshold=0.58] [--category=...]`
  — read-only. Writes a Markdown report of candidate duplicate clusters with
  pairwise similarity scores and ingredient diffs, for a human to review.
- `dart run tool/seed/merge_duplicate_recipes.dart [--dry-run]` — recomputes
  similarity with stricter gates (an instruction-similarity floor, so recipes
  with the same ingredients but a genuinely different technique aren't
  merged) and "representative-linkage" grouping (a recipe can only join a
  group if it's _directly_ similar enough to the group's anchor, which blocks
  long transitive chains from pulling in an unrelated recipe). For every
  group it keeps the most detailed member as the primary recipe, folds a
  clean 1-for-1 ingredient swap into that ingredient's `alternatives`,
  everything else only in an absorbed recipe becomes an `optional: true`
  add-in line, unions tags, deletes the absorbed recipes' image files, and
  writes a `tool/seed/merge_report.md` summary. Always run
  `validate_seed.dart` and skim the report afterwards; re-run
  `--write-manifest --bump-version` once satisfied.

## Recipe schema

```json
{
  "key": "chicken-soup",
  "name": "Chicken Soup",
  "category": "Soups",
  "description": "One sentence, under 120 characters.",
  "instructions": ["Step one.", "Step two."],
  "prepTime": 15,
  "cookTime": 45,
  "servings": 4,
  "tags": ["comfort-food", "romanian"],
  "imageUrl": "assets/images/recipes/chicken-soup.jpg",
  "ingredients": [
    {
      "product": "Whole Chicken",
      "name": "Chicken",
      "quantity": 500,
      "unit": "g"
    },
    { "product": "Carrots", "quantity": 2, "unit": "pcs" },
    { "product": "Salt", "note": "to taste" },
    {
      "product": "Chicken Breast",
      "quantity": 400,
      "unit": "g",
      "alternatives": [
        { "product": "Turkey Breast", "quantity": 400, "unit": "g" },
        { "product": "Tofu", "quantity": 400, "unit": "g" }
      ]
    },
    {
      "product": "Fresh Parsley",
      "quantity": 1,
      "unit": "tbsp",
      "optional": true
    }
  ]
}
```

- `product` must match a catalogue `name` or alias (case-insensitive, plural tolerant).
- `name` is an optional display override, e.g. `"Garlic (whole head)"`.
- Omit `quantity` for unmeasured lines and put the wording in `note`.
- `unit` is one of: `pcs g kg ml l tsp tbsp cup clove slice bunch sprig stalk leaf head pinch handful can pack jar bottle sheet`.
- `optional: true` marks a line as skippable (e.g. an extra garnish, or an
  add-in absorbed from a merged recipe variant) even though it has a
  measurable quantity. Lines without a quantity are always treated as
  optional regardless of this flag.
- `alternatives` is an optional list of substitute products for that one
  line (e.g. "Turkey Breast" or "Tofu" instead of "Chicken Breast"). Each
  entry has the same shape as an ingredient (`product`/`name`/`quantity`/
  `unit`/`note`) minus `alternatives` itself (no nesting). The app lets the
  user pick one when adding the recipe to a shopping list; pantry matching
  treats any of them as satisfying that ingredient.
- `imageUrl` is optional. Recipes without one get a category-coloured placeholder in the app;
  `tool/generate_recipe_image_flux.dart` can fill in real photos later.

Recipe categories in use: Breakfast, Soups, Salads, Main Courses, Pasta & Rice,
Side Dishes, Desserts, Snacks & Appetizers, Sauces & Dips.

Tags vocabulary: quick, vegetarian, vegan, gluten-free, dairy-free, kid-friendly,
comfort-food, healthy, budget, romanian, italian, asian, mediterranean, mexican,
french, american, middle-eastern, spicy, one-pot, meal-prep, holiday, summer,
winter, baked, grilled, no-cook, high-protein, low-carb.

## Batch files (`tool/seed/batches/*.json`)

```json
{
  "category": "Soups",
  "recipes": [ ...recipe objects as above... ],
  "newProducts": [
    { "name": "Sorrel", "category": "Vegetables", "unit": "bunch", "emoji": "🌿", "aliases": ["macris"] }
  ]
}
```

`merge_batches.dart` appends recipes (skipping duplicate keys/names) and new
products (skipping names/aliases already in the catalogue), then you run the
validator.
