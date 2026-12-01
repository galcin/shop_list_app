// ignore_for_file: avoid_print
//
// Executes an automated merge of near-duplicate recipes in
// assets/data/recipes.json, based on the same similarity scoring as
// find_similar_recipes.dart but with stricter gates (instruction similarity
// floor) and safer "representative-linkage" grouping, so transitive chains
// can't pull in a recipe that isn't directly similar enough to the group's
// anchor (e.g. "Apple Pie" riding in on "Spiced Apple Crumble" despite using
// a very different technique).
//
// For every merged group:
//   * the member with the most ingredients (ties: longest instructions,
//     then alphabetical key) is kept as the "primary" recipe
//   * ingredient differences that are a clean 1-for-1 swap (primary has
//     exactly one product the other member doesn't, and vice versa) become
//     an `alternatives` entry on that ingredient line
//   * ingredient differences that aren't a clean 1-for-1 swap become new
//     `optional: true` lines on the primary recipe (extra add-ins)
//   * tags are unioned; absorbed recipes are removed from recipes.json and
//     their image files deleted
//
// This is destructive — run on a clean git tree so the diff can be reviewed
// (or pass --dry-run first).
//
// Usage:
//   dart run tool/seed/merge_duplicate_recipes.dart --dry-run
//   dart run tool/seed/merge_duplicate_recipes.dart
//   dart run tool/seed/merge_duplicate_recipes.dart --min-ins=0.42 --min-ing=0.5
import 'dart:convert';
import 'dart:io';

String _norm(String s) => s.trim().toLowerCase();

const _stopWords = {
  'a',
  'an',
  'the',
  'and',
  'or',
  'with',
  'in',
  'on',
  'to',
  'of',
  'for',
  'until',
  'then',
  'into',
  'over',
  'low',
  'medium',
  'high',
  'heat',
  'minutes',
  'minute',
  'about',
  'degrees',
  'degree',
  'is',
  'are',
  'it',
  'if',
  'desired',
  'serve',
  'set',
  'aside',
  'well',
  'each',
  'add',
  'stir',
  'mix',
  'bowl',
  'pan',
  'pot',
  'remove',
  'from',
  'once',
  'before',
  'while',
  'you',
  'your',
  'all',
  'just',
  'let',
  'cool',
  'warm',
  'hot',
  'cold',
};

Set<String> _wordSet(String text) {
  final cleaned = text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
      .replaceAll(RegExp(r'\d+'), ' ');
  return cleaned
      .split(RegExp(r'\s+'))
      .where((w) => w.length > 2 && !_stopWords.contains(w))
      .toSet();
}

double _jaccard(Set<String> a, Set<String> b) {
  if (a.isEmpty && b.isEmpty) return 0;
  final inter = a.intersection(b).length;
  final union = a.union(b).length;
  if (union == 0) return 0;
  return inter / union;
}

class RecipeInfo {
  final int index;
  final Map<String, dynamic> raw;
  final String key;
  final String name;
  final String category;
  final List<Map<String, dynamic>> ingredients;
  final Set<String> productSet;
  final Set<String> instructionWords;
  final Set<String> nameWords;
  final int instructionLength;

  RecipeInfo({
    required this.index,
    required this.raw,
    required this.key,
    required this.name,
    required this.category,
    required this.ingredients,
    required this.productSet,
    required this.instructionWords,
    required this.nameWords,
    required this.instructionLength,
  });

  Map<String, dynamic>? ingredientFor(String normalizedProduct) {
    for (final ing in ingredients) {
      if (_norm((ing['product'] as String?) ?? '') == normalizedProduct) {
        return ing;
      }
    }
    return null;
  }
}

class Edge {
  final int a, b;
  final double score, ingScore, insScore;
  Edge(this.a, this.b, this.score, this.ingScore, this.insScore);
}

void main(List<String> args) {
  final opts = <String, String>{};
  for (final a in args) {
    if (a.startsWith('--')) {
      final idx = a.indexOf('=');
      if (idx == -1) {
        opts[a.substring(2)] = 'true';
      } else {
        opts[a.substring(2, idx)] = a.substring(idx + 1);
      }
    }
  }
  final dryRun = opts.containsKey('dry-run');
  final threshold = double.tryParse(opts['threshold'] ?? '') ?? 0.58;
  final minIng = double.tryParse(opts['min-ing'] ?? '') ?? 0.50;
  final minIns = double.tryParse(opts['min-ins'] ?? '') ?? 0.42;
  final minCommon = int.tryParse(opts['min-common'] ?? '') ?? 3;

  final recipesFile = File('assets/data/recipes.json');
  final raw = (jsonDecode(recipesFile.readAsStringSync()) as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .map((e) => Map<String, dynamic>.from(e))
      .toList();

  final recipes = <RecipeInfo>[];
  for (var i = 0; i < raw.length; i++) {
    final r = raw[i];
    final ingredients = (r['ingredients'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final productSet = ingredients
        .map((ing) => _norm((ing['product'] as String?) ?? ''))
        .where((p) => p.isNotEmpty)
        .toSet();
    final instructions = (r['instructions'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .join(' ');
    recipes.add(RecipeInfo(
      index: i,
      raw: r,
      key: (r['key'] as String?) ?? '',
      name: (r['name'] as String?) ?? '',
      category: (r['category'] as String?) ?? '',
      ingredients: ingredients,
      productSet: productSet,
      instructionWords: _wordSet(instructions),
      nameWords: _wordSet(r['name'] as String? ?? ''),
      instructionLength: instructions.length,
    ));
  }
  print('Loaded ${recipes.length} recipes.');

  final byCategory = <String, List<RecipeInfo>>{};
  for (final r in recipes) {
    byCategory.putIfAbsent(r.category, () => []).add(r);
  }

  final edges = <Edge>[];
  for (final group in byCategory.values) {
    for (var i = 0; i < group.length; i++) {
      for (var j = i + 1; j < group.length; j++) {
        final a = group[i], b = group[j];
        final common = a.productSet.intersection(b.productSet).length;
        if (common < minCommon) continue;
        final ingScore = _jaccard(a.productSet, b.productSet);
        if (ingScore < 0.35) continue;
        final insScore = _jaccard(a.instructionWords, b.instructionWords);
        final nameScore = _jaccard(a.nameWords, b.nameWords);
        final combined = 0.55 * ingScore + 0.35 * insScore + 0.10 * nameScore;
        if (combined >= threshold && ingScore >= minIng && insScore >= minIns) {
          edges.add(Edge(a.index, b.index, combined, ingScore, insScore));
        }
      }
    }
  }
  edges.sort((x, y) => y.score.compareTo(x.score));
  print('Found ${edges.length} candidate edges passing execution gates '
      '(combined>=$threshold, ingredients>=$minIng, instructions>=$minIns).');

  final edgeScore = <String, Edge>{};
  for (final e in edges) {
    edgeScore['${e.a}-${e.b}'] = e;
    edgeScore['${e.b}-${e.a}'] = e;
  }

  // Representative-linkage grouping: each group has a fixed "anchor" (the
  // first member added). A new recipe may only join if it is *directly*
  // connected to the anchor above the gates above — this blocks the classic
  // transitive-chain problem (X~Y~Z strongly linked pairwise, but X and Z
  // not actually alike).
  final groupOfIndex = <int, int>{};
  final anchorOfGroup = <int, int>{};
  final membersOfGroup = <int, Set<int>>{};
  var nextGroupId = 0;

  for (final e in edges) {
    final ga = groupOfIndex[e.a];
    final gb = groupOfIndex[e.b];
    if (ga == null && gb == null) {
      final id = nextGroupId++;
      anchorOfGroup[id] = e.a;
      membersOfGroup[id] = {e.a, e.b};
      groupOfIndex[e.a] = id;
      groupOfIndex[e.b] = id;
    } else if (ga != null && gb == null) {
      final anchor = anchorOfGroup[ga]!;
      final linkEdge = edgeScore['$anchor-${e.b}'];
      if (linkEdge != null) {
        membersOfGroup[ga]!.add(e.b);
        groupOfIndex[e.b] = ga;
      }
    } else if (gb != null && ga == null) {
      final anchor = anchorOfGroup[gb]!;
      final linkEdge = edgeScore['$anchor-${e.a}'];
      if (linkEdge != null) {
        membersOfGroup[gb]!.add(e.a);
        groupOfIndex[e.a] = gb;
      }
    }
    // Both already grouped (same or different group): no-op, keeps groups
    // from merging into long chains.
  }

  final byIndex = {for (final r in recipes) r.index: r};
  final groups = membersOfGroup.values.where((m) => m.length >= 2).toList();
  print('Formed ${groups.length} validated merge groups.');

  final reportBuf = StringBuffer();
  reportBuf.writeln('# Recipe merge execution report');
  reportBuf.writeln();
  reportBuf.writeln(
      'threshold=$threshold min-ing=$minIng min-ins=$minIns min-common=$minCommon '
      '${dryRun ? "(DRY RUN — no files were changed)" : ""}');
  reportBuf.writeln();

  final absorbedIndices = <int>{};
  final absorbedImages = <String>[];
  var mergedGroupCount = 0;
  var alternativesAdded = 0;
  var optionalLinesAdded = 0;

  for (final group in groups) {
    final members = group.map((i) => byIndex[i]!).toList();
    // Pick primary: most ingredients, then longest instructions, then name.
    members.sort((a, b) {
      final byIng = b.ingredients.length.compareTo(a.ingredients.length);
      if (byIng != 0) return byIng;
      final byIns = b.instructionLength.compareTo(a.instructionLength);
      if (byIns != 0) return byIns;
      return a.name.compareTo(b.name);
    });
    final primary = members.first;
    final others = members.sublist(1);

    reportBuf.writeln('## ${primary.name} (`${primary.key}`) '
        '— absorbs ${others.length} recipe(s)');

    final primaryIngredients = (primary.raw['ingredients'] as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final tags = <String>{
      for (final t in (primary.raw['tags'] as List<dynamic>? ?? []))
        t.toString(),
    };

    for (final member in others) {
      final onlyPrimary =
          primary.productSet.difference(member.productSet).toList();
      final onlyMember =
          member.productSet.difference(primary.productSet).toList();

      reportBuf.writeln('- absorbed **${member.name}** (`${member.key}`): '
          'only-in-primary=${onlyPrimary.join(", ")} ; '
          'only-in-absorbed=${onlyMember.join(", ")}');

      if (onlyPrimary.length == 1 && onlyMember.length == 1) {
        final primaryIng = primary.ingredientFor(onlyPrimary.first);
        final memberIng = member.ingredientFor(onlyMember.first);
        if (primaryIng != null && memberIng != null) {
          final target = primaryIngredients.firstWhere(
              (i) =>
                  identical(i, primaryIng) ||
                  _norm((i['product'] as String?) ?? '') == onlyPrimary.first,
              orElse: () => const {});
          if (target.isNotEmpty) {
            final alt = <String, dynamic>{
              'product': memberIng['product'],
              if (memberIng['name'] != null) 'name': memberIng['name'],
              if (memberIng['quantity'] != null)
                'quantity': memberIng['quantity'],
              if ((memberIng['unit'] as String?)?.isNotEmpty == true)
                'unit': memberIng['unit'],
              if (memberIng['note'] != null) 'note': memberIng['note'],
            };
            final existingAlts =
                (target['alternatives'] as List<dynamic>?) ?? [];
            final already = existingAlts.any((a) =>
                _norm(((a as Map)['product'] as String?) ?? '') ==
                onlyMember.first);
            if (!already) {
              target['alternatives'] = [...existingAlts, alt];
              alternativesAdded++;
            }
          }
        }
      } else {
        for (final productKey in onlyMember) {
          final memberIng = member.ingredientFor(productKey);
          if (memberIng == null) continue;
          final alreadyPresent = primaryIngredients
              .any((i) => _norm((i['product'] as String?) ?? '') == productKey);
          if (alreadyPresent) continue;
          primaryIngredients.add({
            'product': memberIng['product'],
            if (memberIng['name'] != null) 'name': memberIng['name'],
            if (memberIng['quantity'] != null)
              'quantity': memberIng['quantity'],
            if ((memberIng['unit'] as String?)?.isNotEmpty == true)
              'unit': memberIng['unit'],
            if (memberIng['note'] != null) 'note': memberIng['note'],
            'optional': true,
          });
          optionalLinesAdded++;
        }
      }

      for (final t in (member.raw['tags'] as List<dynamic>? ?? [])) {
        tags.add(t.toString());
      }
      absorbedIndices.add(member.index);
      final img = member.raw['imageUrl'] as String?;
      if (img != null && img.isNotEmpty) absorbedImages.add(img);
    }

    primary.raw['ingredients'] = primaryIngredients;
    if (tags.isNotEmpty) primary.raw['tags'] = tags.toList();
    mergedGroupCount++;
  }

  reportBuf.writeln();
  reportBuf.writeln('## Summary');
  reportBuf.writeln('- Groups merged: $mergedGroupCount');
  reportBuf.writeln('- Recipes absorbed/removed: ${absorbedIndices.length}');
  reportBuf.writeln('- Alternatives added: $alternativesAdded');
  reportBuf.writeln('- Optional add-in lines added: $optionalLinesAdded');
  reportBuf.writeln(
      '- Recipes before: ${recipes.length}, after: ${recipes.length - absorbedIndices.length}');

  File('tool/seed/merge_report.md').writeAsStringSync(reportBuf.toString());
  print('Groups merged: $mergedGroupCount');
  print('Recipes absorbed: ${absorbedIndices.length}');
  print('Alternatives added: $alternativesAdded');
  print('Optional lines added: $optionalLinesAdded');
  print('Report written to tool/seed/merge_report.md');

  if (dryRun) {
    print('Dry run — no files changed.');
    return;
  }

  final newRaw = [
    for (var i = 0; i < raw.length; i++)
      if (!absorbedIndices.contains(i)) raw[i],
  ];
  const encoder = JsonEncoder.withIndent('  ');
  recipesFile.writeAsStringSync('${encoder.convert(newRaw)}\n');
  print('Wrote ${newRaw.length} recipes to ${recipesFile.path}.');

  var deletedImages = 0;
  for (final img in absorbedImages) {
    final f = File(img);
    if (f.existsSync()) {
      f.deleteSync();
      deletedImages++;
    }
  }
  print('Deleted $deletedImages orphaned recipe image(s).');
}
