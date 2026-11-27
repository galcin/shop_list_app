// ignore_for_file: avoid_print
//
// Shrinks already-generated product WebP photos in place, to reduce overall
// app/asset size without removing any products or images.
//
// The Flux generator (generate_product_image_flux.dart) produces 1024x1024
// lossy WebP images capped at a 50KB-per-file budget. In the app these are
// only ever decoded at small sizes — the largest on-screen use is the
// product detail hero at 140 logical px, with `cacheWidth`/`cacheHeight` set
// to `size * 2` (= 280px) — see
// lib/features/products/presentation/widgets/product_image_widget.dart —
// so the full 1024px source resolution is unused overhead. This script
// re-decodes each image, downscales it to `--max-dim` (preserving aspect
// ratio, skipped if already smaller) and re-encodes as lossy WebP stepping
// quality down until it fits `--budget-kb`, overwriting the file only if the
// result is smaller.
//
// Safe to re-run: already-shrunk files simply get processed again (a no-op
// once they're already at/under the target dimension+budget). Nothing in
// assets/data/products.json needs updating since filenames don't change.
//
// Run from the project root:
//
//   dart run tool/shrink_product_images.dart --dry-run
//   dart run tool/shrink_product_images.dart --max-dim 320 --budget-kb 14
//   dart run tool/shrink_product_images.dart --max-dim 320 --budget-kb 14 --limit 50 --dry-run
import 'dart:io';
import 'dart:isolate';

import 'package:image/image.dart' as img;

const String _imagesDir = 'assets/images/products_ai';

Future<void> main(List<String> arguments) async {
  final args = _Args.parse(arguments);
  if (args.showHelp) {
    _printUsage();
    return;
  }

  final budgetBytes = args.budgetKb * 1024;
  final concurrency = Platform.numberOfProcessors.clamp(1, 16);

  final dir = Directory(_imagesDir);
  if (!dir.existsSync()) {
    stderr.writeln('Directory not found: $_imagesDir');
    exitCode = 1;
    return;
  }

  var files = dir
      .listSync()
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.webp'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  if (args.limit != null && args.limit! < files.length) {
    files = files.take(args.limit!).toList();
  }

  stdout.writeln(
    'Found ${files.length} product image(s). Target: max-dim=${args.maxDim}px, '
    'budget=${args.budgetKb}KB. Using $concurrency worker(s)...\n',
  );

  var totalBefore = 0;
  var totalAfter = 0;
  var shrunk = 0;
  var skipped = 0;
  var failed = 0;

  for (var i = 0; i < files.length; i += concurrency) {
    final chunk = files.skip(i).take(concurrency).toList();
    final results = await Future.wait(chunk.map((file) => Isolate.run(
          () => _worker(
            _WorkerInput(
              path: file.path,
              maxDim: args.maxDim,
              budgetBytes: budgetBytes,
            ),
          ),
        )));

    for (final result in results) {
      if (!result.success) {
        stderr.writeln('Failed: ${result.path} (${result.error})');
        failed++;
        continue;
      }

      totalBefore += result.beforeBytes;

      if (result.afterBytes >= result.beforeBytes) {
        // Already smaller/equal than the target would produce — leave as-is.
        totalAfter += result.beforeBytes;
        skipped++;
        continue;
      }

      totalAfter += result.afterBytes;
      shrunk++;
      if (!args.dryRun) {
        await File(result.path).writeAsBytes(result.newBytes!);
      }
      if (args.verbose) {
        stdout.writeln(
          '${args.dryRun ? '[dry-run] ' : ''}${result.path}: '
          '${_formatBytes(result.beforeBytes)} -> '
          '${_formatBytes(result.afterBytes)}',
        );
      }
    }
  }

  stdout.writeln(
    '\nShrunk: $shrunk, already small enough: $skipped, failed: $failed.',
  );
  stdout.writeln(
    'Total: ${_formatBytes(totalBefore)} -> ${_formatBytes(totalAfter)} '
    '(${_percentSaved(totalBefore, totalAfter)} smaller).',
  );
  if (args.dryRun) {
    stdout.writeln('[dry-run] No files were modified.');
  }
}

class _Args {
  _Args({
    required this.maxDim,
    required this.budgetKb,
    required this.dryRun,
    required this.verbose,
    required this.limit,
    required this.showHelp,
  });

  final int maxDim;
  final int budgetKb;
  final bool dryRun;
  final bool verbose;
  final int? limit;
  final bool showHelp;

  factory _Args.parse(List<String> arguments) {
    var maxDim = 320;
    var budgetKb = 14;
    var dryRun = false;
    var verbose = false;
    int? limit;
    var showHelp = false;

    for (var i = 0; i < arguments.length; i++) {
      final arg = arguments[i];
      switch (arg) {
        case '--max-dim':
          maxDim = int.parse(arguments[++i]);
          break;
        case '--budget-kb':
          budgetKb = int.parse(arguments[++i]);
          break;
        case '--dry-run':
          dryRun = true;
          break;
        case '--verbose':
          verbose = true;
          break;
        case '--limit':
          limit = int.parse(arguments[++i]);
          break;
        case '--help':
        case '-h':
          showHelp = true;
          break;
      }
    }

    return _Args(
      maxDim: maxDim,
      budgetKb: budgetKb,
      dryRun: dryRun,
      verbose: verbose,
      limit: limit,
      showHelp: showHelp,
    );
  }
}

void _printUsage() {
  stdout.writeln('''
Shrinks product WebP images in place (downscale + re-compress).

Usage:
  dart run tool/shrink_product_images.dart [options]

Options:
  --max-dim <px>     Max width/height, aspect preserved (default: 320)
  --budget-kb <kb>    Per-file size budget in KB (default: 14)
  --limit <n>         Only process the first n files (for testing)
  --dry-run           Compute and report savings without writing files
  --verbose           Print a line per file
  --help, -h          Show this help
''');
}

class _WorkerInput {
  _WorkerInput({
    required this.path,
    required this.maxDim,
    required this.budgetBytes,
  });

  final String path;
  final int maxDim;
  final int budgetBytes;
}

class _WorkerResult {
  _WorkerResult.ok(this.path, this.beforeBytes, this.newBytes)
      : success = true,
        afterBytes = newBytes!.length,
        error = null;

  _WorkerResult.failure(this.path, this.error)
      : success = false,
        beforeBytes = 0,
        afterBytes = 0,
        newBytes = null;

  final String path;
  final bool success;
  final int beforeBytes;
  final int afterBytes;
  final List<int>? newBytes;
  final String? error;
}

Future<_WorkerResult> _worker(_WorkerInput input) async {
  try {
    final file = File(input.path);
    final beforeBytes = await file.length();
    final rawBytes = await file.readAsBytes();
    final image = img.decodeImage(rawBytes);
    if (image == null) {
      return _WorkerResult.failure(input.path, 'could not decode');
    }

    final resized = _capDimensions(image, maxDimension: input.maxDim);
    final webpBytes = _compressToBudget(resized, maxBytes: input.budgetBytes);
    return _WorkerResult.ok(input.path, beforeBytes, webpBytes);
  } catch (e) {
    return _WorkerResult.failure(input.path, e.toString());
  }
}

img.Image _capDimensions(img.Image image, {required int maxDimension}) {
  if (image.width <= maxDimension && image.height <= maxDimension) {
    return image;
  }
  if (image.width >= image.height) {
    return img.copyResize(image, width: maxDimension);
  }
  return img.copyResize(image, height: maxDimension);
}

List<int> _compressToBudget(img.Image image, {required int maxBytes}) {
  const qualities = [85, 78, 70, 62, 54, 46, 38, 30, 22, 15];
  var current = image;

  for (var pass = 0; pass < 4; pass++) {
    for (final quality in qualities) {
      final bytes = img.encodeWebP(
        current,
        lossless: false,
        quality: quality,
        method: 4,
      );
      if (bytes.length <= maxBytes) {
        return bytes;
      }
    }

    final newWidth = (current.width * 0.85).round();
    final newHeight = (current.height * 0.85).round();
    if (newWidth < 120 || newHeight < 90) break;
    current = img.copyResize(current, width: newWidth, height: newHeight);
  }

  return img.encodeWebP(current, lossless: false, quality: 10, method: 4);
}

String _formatBytes(int bytes) {
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
  return '${(bytes / 1024).toStringAsFixed(1)} KB';
}

String _percentSaved(int before, int after) {
  if (before == 0) return '0%';
  final pct = (1 - (after / before)) * 100;
  return '${pct.toStringAsFixed(1)}%';
}
