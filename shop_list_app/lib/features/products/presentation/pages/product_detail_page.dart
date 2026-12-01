// product_detail_page.dart
//
// Displays the full details of a single product. Follows the same
// `SliverAppBar` hero convention as `RecipeDetailPage` /
// `ProductCategoryDetailPage`: a pinned app bar over an image hero that
// fades into the content surface, a title + icon-badge row (no raw numeric
// IDs), themed via `Theme.of(context).colorScheme` so it follows
// Dark/Light/Green.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_list_app/features/product_category/domain/entities/product_category.dart';
import 'package:shop_list_app/features/products/domain/entities/product.dart';
import 'package:shop_list_app/features/products/presentation/providers/product_providers.dart';
import 'package:shop_list_app/features/products/presentation/widgets/create_product_bottom_sheet.dart';

class ProductDetailPage extends ConsumerStatefulWidget {
  final Product product;
  final ProductCategory? category;

  const ProductDetailPage({
    super.key,
    required this.product,
    this.category,
  });

  @override
  ConsumerState<ProductDetailPage> createState() => _ProductDetailPageState();
}

class _ProductDetailPageState extends ConsumerState<ProductDetailPage> {
  late Product _product;
  late ProductCategory? _category;

  @override
  void initState() {
    super.initState();
    _product = widget.product;
    _category = widget.category;
  }

  Color _accentColor(ThemeData theme) =>
      _parseColor(_category?.colorHex) ?? theme.colorScheme.primary;

  Color? _parseColor(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    try {
      return Color(int.parse('FF${hex.replaceAll('#', '')}', radix: 16));
    } catch (_) {
      return null;
    }
  }

  Future<void> _openEditSheet() async {
    await showEditProductSheet(context, _product);
    if (mounted) {
      final updated = ref
          .read(productListProvider)
          .asData
          ?.value
          .where((p) => p.id == _product.id)
          .firstOrNull;
      if (updated != null) setState(() => _product = updated);
    }
  }

  void _confirmDelete() {
    final theme = Theme.of(context);
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: theme.colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Product',
          style: TextStyle(
              fontFamily: 'Poppins',
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface),
        ),
        content: Text(
          'Are you sure you want to delete "${_product.name}"?\nThis action cannot be undone.',
          style: TextStyle(
              fontFamily: 'Poppins', color: theme.colorScheme.onSurface),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel',
                style: TextStyle(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontFamily: 'Poppins')),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              if (_product.id != null) {
                final result = await ref
                    .read(productListProvider.notifier)
                    .deleteProduct(_product.id!);
                if (!mounted) return;
                result.fold(
                  (f) => ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(f.message))),
                  (_) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Product deleted')),
                    );
                    Navigator.pop(context);
                  },
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
              textStyle: const TextStyle(fontFamily: 'Poppins'),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      body: CustomScrollView(
        slivers: [
          _buildSliverAppBar(theme),
          SliverToBoxAdapter(child: _buildContent(theme)),
        ],
      ),
    );
  }

  // ── Hero header ──────────────────────────────────────────────────────────

  Widget _buildSliverAppBar(ThemeData theme) {
    final accentColor = _accentColor(theme);

    return SliverAppBar(
      expandedHeight: 240,
      pinned: true,
      backgroundColor: theme.colorScheme.surface,
      leading: _heroIconButton(
        icon: Icons.arrow_back_ios_new,
        onPressed: () => Navigator.pop(context),
      ),
      actions: [
        _heroIconButton(
          icon: Icons.edit_outlined,
          tooltip: 'Edit',
          onPressed: _openEditSheet,
        ),
        _heroIconButton(
          icon: Icons.delete_outline,
          tooltip: 'Delete',
          onPressed: _confirmDelete,
        ),
        const SizedBox(width: 8),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Stack(
          fit: StackFit.expand,
          children: [
            _heroImage(accentColor),
            // Fades the hero band into the content surface below it.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, theme.colorScheme.surface],
                  stops: const [0.6, 1.0],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A circular, semi-transparent dark button with a white icon so the
  /// back/edit/delete controls stay visible over hero photos regardless of
  /// how light/white the underlying image is.
  Widget _heroIconButton({
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
  }) {
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Material(
        color: Colors.black.withValues(alpha: 0.35),
        shape: const CircleBorder(),
        child: IconButton(
          icon: Icon(icon, color: Colors.white, size: 20),
          tooltip: tooltip,
          onPressed: onPressed,
        ),
      ),
    );
  }

  Widget _heroImage(Color accentColor) {
    final photo = _product.photo;
    if (photo == null || photo.isEmpty) return _heroPlaceholder(accentColor);

    if (photo.startsWith('assets/')) {
      return Image.asset(
        photo,
        fit: BoxFit.cover,
        cacheWidth: 800,
        errorBuilder: (_, __, ___) => _heroPlaceholder(accentColor),
      );
    }

    if (photo.startsWith('/') || photo.startsWith('file://')) {
      final file = File(photo.replaceFirst('file://', ''));
      if (file.existsSync()) {
        return Image.file(
          file,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _heroPlaceholder(accentColor),
        );
      }
      return _heroPlaceholder(accentColor);
    }

    // Emoji / text icon.
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accentColor.withValues(alpha: 0.9),
            accentColor.withValues(alpha: 0.5),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Text(photo, style: const TextStyle(fontSize: 72)),
    );
  }

  Widget _heroPlaceholder(Color accentColor) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accentColor.withValues(alpha: 0.9),
            accentColor.withValues(alpha: 0.5),
          ],
        ),
      ),
      alignment: Alignment.center,
      child: Icon(Icons.shopping_bag_outlined,
          size: 72, color: Colors.white.withValues(alpha: 0.9)),
    );
  }

  // ── Content ────────────────────────────────────────────────────────────────

  Widget _buildContent(ThemeData theme) {
    final accentColor = _accentColor(theme);
    return Container(
      color: theme.colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _product.name ?? 'Unnamed product',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.w700,
                fontSize: 22,
                color: theme.colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (_category != null)
                  _badge(theme, accentColor, Icons.category_outlined,
                      _category!.name),
                _badge(theme, accentColor, Icons.inventory_2_outlined,
                    'Sold by ${_product.defaultUnit}'),
                if (_product.aliases.isNotEmpty)
                  _badge(theme, accentColor, Icons.label_outline,
                      _product.aliases.join(', ')),
                if (_product.isBuiltIn)
                  _badge(theme, accentColor, Icons.verified_outlined,
                      'Catalogue product'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _badge(ThemeData theme, Color accentColor, IconData icon, String label,
      {int maxChars = 32}) {
    final text =
        label.length > maxChars ? '${label.substring(0, maxChars)}…' : label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        border: Border.all(color: accentColor),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accentColor),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
