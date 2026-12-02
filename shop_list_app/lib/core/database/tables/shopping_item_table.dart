import 'package:drift/drift.dart';

import 'product_category_table.dart';
import 'product_table.dart';
import 'shopping_list_table.dart';

/// Stores items belonging to a shopping list.
class ShoppingItems extends Table {
  IntColumn get id => integer().autoIncrement()();

  /// FK to the parent shopping list.
  IntColumn get listId =>
      integer().references(ShoppingLists, #id, onDelete: KeyAction.cascade)();

  /// Optional FK to a product in the catalogue.
  IntColumn get productId => integer()
      .nullable()
      .references(Products, #id, onDelete: KeyAction.setNull)();
  TextColumn get name => text()();
  RealColumn get quantity => real().withDefault(const Constant(1.0))();
  TextColumn get unit => text().withDefault(const Constant('pcs'))();
  BoolColumn get isChecked => boolean().withDefault(const Constant(false))();

  /// Optional FK to a product category.
  IntColumn get categoryId => integer()
      .nullable()
      .references(ProductCategories, #id, onDelete: KeyAction.setNull)();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  // ── Family sync bookkeeping ────────────────────────────────────────────
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();

  /// Soft-delete flag: items are tombstoned (kept, marked deleted) rather
  /// than hard-deleted once sync is in play, so other devices learn about
  /// the deletion instead of the row silently disappearing.
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// Stable UUID used to identify this item across devices once it's
  /// synced to the family-sync backend (Supabase). Null until first synced.
  TextColumn get remoteId => text().nullable()();
}
