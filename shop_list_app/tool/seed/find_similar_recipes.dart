// ignore_for_file: avoid_print
//
// Scans assets/data/recipes.json for pairs/clusters of recipes that look
// like near-duplicates: same category, a high overlap of ingredient
// products, and similar instruction wording.
//
// This is a *read-only analysis* tool — it never modifies recipes.json. It
// writes a Markdown report (default: tool/seed/duplicate_candidates.md) and
// prints a short summary so a human can decide which clusters are genuine
// duplicates worth merging (with optional/substitute ingredients) before any
// editing happens.
//
// Usage:
//   dart run tool/seed/find_similar_recipes.dart
//   dart run tool/seed/find_similar_recipes.dart --threshold=0.55 --min-common=3
//   dart run tool/seed/find_similar_recipes.dart --category="Main Courses"
//   dart run tool/seed/find_similar_recipes.dart --out=tool/seed/dupes.md
//
// Scoring (0..1 combined):
//   0.55 * ingredient-set Jaccard similarity
// + 0.35 * instruction word-set Jaccard similarity
// + 0.10 * recipe-name word-set Jaccard similarity
//
// Pairs are only considered within the same category, and only kept when
// they share at least --min-common ingredient products (default 3) to avoid
// noise from trivial recipes (e.g. just "salt" + "pepper" in common).

import 'dart:convert';
import 'dart:io';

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

String _norm(String s) => s.trim().toLowerCase();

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
  final String key;
  final String name;
  final String category;
  final int servings;
  final int prepTime;
  final int cookTime;
  final List<Map<String, dynamic>> ingredients;
  final Set<String> productSet;
  final Set<String> instructionWords;
  final Set<String> nameWords;

  RecipeInfo({
    required this.index,
    required this.key,
    required this.name,
    required this.category,
    required this.servings,
    required this.prepTime,
    required this.cookTime,
    required this.ingredients,
    required this.productSet,
    required this.instructionWords,
    required this.nameWords,
  });
}

class Edge {
  final int a;
  final int b;
  final double score;
  final double ingScore;
  final double insScore;
  final double nameScore;
  final int common;
  Edge(this.a, this.b, this.score, this.ingScore, this.insScore, this.nameScore,
      this.common);
}

class UnionFind {
  final Map<int, int> parent = {};
  int find(int x) {
    parent.putIfAbsent(x, () => x);
    if (parent[x] != x) parent[x] = find(parent[x]!);
    return parent[x]!;
  }

  void union(int a, int b) {
    final ra = find(a), rb = find(b);
    if (ra != rb) parent[ra] = rb;
  }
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

  final threshold = double.tryParse(opts['threshold'] ?? '') ?? 0.58;
  final minCommon = int.tryParse(opts['min-common'] ?? '') ?? 3;
  final categoryFilter = opts['category'];
  final outPath = opts['out'] ?? 'tool/seed/duplicate_candidates.md';
  final top = int.tryParse(opts['top'] ?? '') ?? 100000;

  final file = File('assets/data/recipes.json');
  if (!file.existsSync()) {
    stderr.writeln('assets/data/recipes.json not found. Run from repo root.');
    exit(1);
  }
  final raw = jsonDecode(file.readAsStringSync()) as List<dynamic>;

  final recipes = <RecipeInfo>[];
  for (var i = 0; i < raw.length; i++) {
    final r = raw[i] as Map<String, dynamic>;
    final category = (r['category'] as String?) ?? '';
    if (categoryFilter != null && category != categoryFilter) continue;
    final ingredients =
        (r['ingredients'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
    final productSet = ingredients
        .map((ing) => _norm((ing['product'] as String?) ?? ''))
        .where((p) => p.isNotEmpty)
        .toSet();
    final instructions = (r['instructions'] as List<dynamic>? ?? [])
        .map((e) => e.toString())
        .join(' ');
    recipes.add(RecipeInfo(
      index: i,
      key: (r['key'] as String?) ?? '',
      name: (r['name'] as String?) ?? '',
      category: category,
      servings: (r['servings'] as num?)?.toInt() ?? 0,
      prepTime: (r['prepTime'] as num?)?.toInt() ?? 0,
      cookTime: (r['cookTime'] as num?)?.toInt() ?? 0,
      ingredients: ingredients,
      productSet: productSet,
      instructionWords: _wordSet(instructions),
      nameWords: _wordSet(r['name'] as String? ?? ''),
    ));
  }

  print('Loaded ${recipes.length} recipes'
      '${categoryFilter != null ? ' in category "$categoryFilter"' : ''}.');

  // Group by category to limit pairwise comparisons.
  final byCategory = <String, List<RecipeInfo>>{};
  for (final r in recipes) {
    byCategory.putIfAbsent(r.category, () => []).add(r);
  }

  final edges = <Edge>[];
  var pairsChecked = 0;
  for (final group in byCategory.values) {
    for (var i = 0; i < group.length; i++) {
      for (var j = i + 1; j < group.length; j++) {
        pairsChecked++;
        final a = group[i], b = group[j];
        final common = a.productSet.intersection(b.productSet).length;
        if (common < minCommon) continue;
        final ingScore = _jaccard(a.productSet, b.productSet);
        if (ingScore < 0.35) continue; // cheap early-out
        final insScore = _jaccard(a.instructionWords, b.instructionWords);
        final nameScore = _jaccard(a.nameWords, b.nameWords);
        final combined = 0.55 * ingScore + 0.35 * insScore + 0.10 * nameScore;
        if (combined >= threshold) {
          edges.add(Edge(a.index, b.index, combined, ingScore, insScore,
              nameScore, common));
        }
      }
    }
  }

  print('Checked $pairsChecked same-category pairs, found ${edges.length} '
      'candidate edges >= threshold $threshold (min-common=$minCommon).');

  final byIndex = {for (final r in recipes) r.index: r};

  final uf = UnionFind();
  for (final e in edges) {
    uf.union(e.a, e.b);
  }
  final clusters = <int, List<int>>{};
  for (final r in recipes) {
    if (!edges.any((e) => e.a == r.index || e.b == r.index)) continue;
    clusters.putIfAbsent(uf.find(r.index), () => []).add(r.index);
  }

  final edgesByPair = {for (final e in edges) '${e.a}-${e.b}': e};

  final clusterList = clusters.values.toList()
    ..sort((a, b) {
      double avgScore(List<int> members) {
        var sum = 0.0;
        var n = 0;
        for (var i = 0; i < members.length; i++) {
          for (var j = i + 1; j < members.length; j++) {
            final key1 = '${members[i]}-${members[j]}';
            final key2 = '${members[j]}-${members[i]}';
            final e = edgesByPair[key1] ?? edgesByPair[key2];
            if (e != null) {
              sum += e.score;
              n++;
            }
          }
        }
        return n == 0 ? 0 : sum / n;
      }

      return avgScore(b).compareTo(avgScore(a));
    });

  print('Formed ${clusterList.length} candidate clusters '
      '(connected components).');

  // Quick histogram of max pairwise score per cluster, to help pick a
  // merge-confidence threshold.
  final bands = <String, int>{
    '>=0.90': 0,
    '0.80-0.90': 0,
    '0.70-0.80': 0,
    '0.58-0.70': 0,
  };
  var pairCount2 = 0;
  var pairCount3plus = 0;
  for (final cluster in clusterList) {
    var maxScore = 0.0;
    for (var i = 0; i < cluster.length; i++) {
      for (var j = i + 1; j < cluster.length; j++) {
        final key1 = '${cluster[i]}-${cluster[j]}';
        final key2 = '${cluster[j]}-${cluster[i]}';
        final e = edgesByPair[key1] ?? edgesByPair[key2];
        if (e != null && e.score > maxScore) maxScore = e.score;
      }
    }
    if (maxScore >= 0.90) {
      bands['>=0.90'] = bands['>=0.90']! + 1;
    } else if (maxScore >= 0.80) {
      bands['0.80-0.90'] = bands['0.80-0.90']! + 1;
    } else if (maxScore >= 0.70) {
      bands['0.70-0.80'] = bands['0.70-0.80']! + 1;
    } else {
      bands['0.58-0.70'] = bands['0.58-0.70']! + 1;
    }
    if (cluster.length == 2) {
      pairCount2++;
    } else {
      pairCount3plus++;
    }
  }
  print('Cluster size: $pairCount2 pairs, $pairCount3plus with 3+ members.');
  print('Best-pair-score histogram: $bands');

  final buf = StringBuffer();
  buf.writeln('# Candidate duplicate recipe clusters');
  buf.writeln();
  buf.writeln(
      'Generated by `tool/seed/find_similar_recipes.dart` — threshold=$threshold, '
      'min-common=$minCommon${categoryFilter != null ? ', category=$categoryFilter' : ''}.');
  buf.writeln();
  buf.writeln('${clusterList.length} clusters found across '
      '${recipes.length} recipes scanned.');
  buf.writeln();

  var shown = 0;
  for (final cluster in clusterList) {
    if (shown >= top) break;
    shown++;
    final members = cluster.map((i) => byIndex[i]!).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    buf.writeln('## Cluster $shown — ${members.first.category} '
        '(${members.length} recipes)');
    buf.writeln();
    for (final m in members) {
      buf.writeln('- **${m.name}** (`${m.key}`) — ${m.servings} servings, '
          'prep ${m.prepTime}m / cook ${m.cookTime}m, '
          '${m.ingredients.length} ingredients');
    }
    buf.writeln();
    buf.writeln('Pairwise similarity:');
    buf.writeln();
    buf.writeln('| A | B | combined | ingredients | instructions | common |');
    buf.writeln('|---|---|---|---|---|---|');
    for (var i = 0; i < members.length; i++) {
      for (var j = i + 1; j < members.length; j++) {
        final key1 = '${members[i].index}-${members[j].index}';
        final key2 = '${members[j].index}-${members[i].index}';
        final e = edgesByPair[key1] ?? edgesByPair[key2];
        if (e == null) continue;
        buf.writeln('| ${members[i].name} | ${members[j].name} | '
            '${e.score.toStringAsFixed(2)} | ${e.ingScore.toStringAsFixed(2)} | '
            '${e.insScore.toStringAsFixed(2)} | ${e.common} |');
      }
    }
    buf.writeln();
    // Ingredient diff for the first pair as a representative sample.
    if (members.length >= 2) {
      final a = members[0], b = members[1];
      final onlyA = a.productSet.difference(b.productSet);
      final onlyB = b.productSet.difference(a.productSet);
      final common = a.productSet.intersection(b.productSet);
      buf.writeln('Ingredient diff (**${a.name}** vs **${b.name}**):');
      buf.writeln('- Common (${common.length}): ${common.join(', ')}');
      buf.writeln('- Only in ${a.name} (${onlyA.length}): ${onlyA.join(', ')}');
      buf.writeln('- Only in ${b.name} (${onlyB.length}): ${onlyB.join(', ')}');
      buf.writeln();
    }
  }

  File(outPath).writeAsStringSync(buf.toString());
  print('Report written to $outPath ($shown clusters shown).');
}
