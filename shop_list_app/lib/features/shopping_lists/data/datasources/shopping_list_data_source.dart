import 'package:drift/drift.dart';
import 'package:shop_list_app/core/database/app_database.dart';
import 'package:shop_list_app/features/shopping_lists/domain/entities/shopping_item_entity.dart';
import 'package:shop_list_app/features/shopping_lists/domain/entities/shopping_list_entity.dart';
import 'package:uuid/uuid.dart';

/// Drift-backed data source for all shopping list operations.
class ShoppingListDataSource {
  ShoppingListDataSource(this._db);

  final AppDatabase _db;
  static const _uuid = Uuid();

  // ── Lists ──────────────────────────────────────────────────────────────────

  Stream<List<ShoppingListEntity>> watchAll() {
    final listsStream = (_db.select(_db.shoppingLists)
          ..where((t) => t.isDeleted.equals(false))
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();

    return listsStream.asyncMap((rows) async {
      final futures = rows.map((row) async {
        final items = await _itemsForList(row.id);
        return _listFromRow(row, items);
      });
      return Future.wait(futures);
    });
  }

  Stream<ShoppingListEntity?> watchById(int id) {
    final listStream = (_db.select(_db.shoppingLists)
          ..where((t) => t.id.equals(id) & t.isDeleted.equals(false)))
        .watchSingleOrNull();

    return listStream.asyncMap((row) async {
      if (row == null) return null;
      final items = await _itemsForList(row.id);
      return _listFromRow(row, items);
    });
  }

  Future<int> saveList(ShoppingListEntity list) async {
    if (list.id != null) {
      // Update
      await (_db.update(_db.shoppingLists)..where((t) => t.id.equals(list.id!)))
          .write(ShoppingListsCompanion(
        name: Value(list.name),
        updatedAt: Value(DateTime.now()),
        isSynced: const Value(false),
      ));
      return list.id!;
    } else {
      // Insert
      return _db.into(_db.shoppingLists).insert(
            ShoppingListsCompanion.insert(
              name: list.name,
              remoteId: Value(_uuid.v4()),
            ),
          );
    }
  }

  Future<void> softDeleteList(int id) async {
    await (_db.update(_db.shoppingLists)..where((t) => t.id.equals(id)))
        .write(ShoppingListsCompanion(
      isDeleted: const Value(true),
      updatedAt: Value(DateTime.now()),
      isSynced: const Value(false),
    ));
  }

  // ── Items ──────────────────────────────────────────────────────────────────

  Future<int> addItem(ShoppingItemEntity item) async {
    final id = await _db.into(_db.shoppingItems).insert(
          ShoppingItemsCompanion.insert(
            listId: item.listId,
            name: item.name,
            productId: Value(item.productId),
            quantity: Value(item.quantity),
            unit: Value(item.unit),
            categoryId: Value(item.categoryId),
            sortOrder: Value(item.sortOrder),
            remoteId: Value(_uuid.v4()),
          ),
        );
    await _updateListUpdatedAt(item.listId);
    return id;
  }

  Future<void> removeItem(int itemId) async {
    // First get the listId
    final item = await (_db.select(_db.shoppingItems)
          ..where((t) => t.id.equals(itemId)))
        .getSingleOrNull();
    if (item == null) return;
    // Soft-delete (tombstone) rather than hard-delete, so other devices
    // learn about the deletion the next time they sync instead of the row
    // just silently disappearing.
    await (_db.update(_db.shoppingItems)..where((t) => t.id.equals(itemId)))
        .write(ShoppingItemsCompanion(
      isDeleted: const Value(true),
      updatedAt: Value(DateTime.now()),
      isSynced: const Value(false),
    ));
    await _updateListUpdatedAt(item.listId);
  }

  Future<void> updateItem(ShoppingItemEntity item) async {
    if (item.id == null) return;
    await (_db.update(_db.shoppingItems)..where((t) => t.id.equals(item.id!)))
        .write(ShoppingItemsCompanion(
      name: Value(item.name),
      quantity: Value(item.quantity),
      unit: Value(item.unit),
      isChecked: Value(item.isChecked),
      categoryId: Value(item.categoryId),
      sortOrder: Value(item.sortOrder),
      updatedAt: Value(DateTime.now()),
      isSynced: const Value(false),
    ));
    await _updateListUpdatedAt(item.listId);
  }

  Future<void> toggleItemChecked(int itemId) async {
    // Read current value then flip it — optimistic local op.
    final row = await (_db.select(_db.shoppingItems)
          ..where((t) => t.id.equals(itemId)))
        .getSingleOrNull();
    if (row == null) return;
    await (_db.update(_db.shoppingItems)..where((t) => t.id.equals(itemId)))
        .write(ShoppingItemsCompanion(
      isChecked: Value(!row.isChecked),
      updatedAt: Value(DateTime.now()),
      isSynced: const Value(false),
    ));
    await _updateListUpdatedAt(row.listId);
  }

  Future<Map<int?, List<ShoppingItemEntity>>> getItemsGroupedByCategory(
      int listId) async {
    final rows = await _itemsForList(listId);
    final map = <int?, List<ShoppingItemEntity>>{};
    for (final item in rows) {
      map.putIfAbsent(item.categoryId, () => []).add(item);
    }
    return map;
  }

  /// Add multiple items to a shopping list in a single batch transaction.
  Future<void> addItems(List<ShoppingItemEntity> items) async {
    if (items.isEmpty) return;

    await _db.transaction(() async {
      final listId = items.first.listId;

      // Create companions for all items
      final companions = items
          .map((item) => ShoppingItemsCompanion.insert(
                listId: item.listId,
                name: item.name,
                productId: Value(item.productId),
                quantity: Value(item.quantity),
                unit: Value(item.unit),
                categoryId: Value(item.categoryId),
                sortOrder: Value(item.sortOrder),
                remoteId: Value(_uuid.v4()),
              ))
          .toList();

      // Batch insert all items at once
      await _db.batch((batch) {
        batch.insertAll(_db.shoppingItems, companions);
      });

      // Update list's updatedAt once after all inserts
      await _updateListUpdatedAt(listId);
    });
  }

  // ── Private helpers ────────────────────────────────────────────────────────

  Future<void> _updateListUpdatedAt(int listId) async {
    await (_db.update(_db.shoppingLists)..where((t) => t.id.equals(listId)))
        .write(ShoppingListsCompanion(updatedAt: Value(DateTime.now())));
  }

  Future<List<ShoppingItemEntity>> _itemsForList(int listId) async {
    final rows = await (_db.select(_db.shoppingItems)
          ..where((t) => t.listId.equals(listId) & t.isDeleted.equals(false))
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .get();
    return rows.map(_itemFromRow).toList();
  }

  ShoppingListEntity _listFromRow(
          ShoppingList row, List<ShoppingItemEntity> items) =>
      ShoppingListEntity(
        id: row.id,
        name: row.name,
        items: items,
        createdAt: row.createdAt,
      );

  ShoppingItemEntity _itemFromRow(ShoppingItem row) => ShoppingItemEntity(
        id: row.id,
        listId: row.listId,
        productId: row.productId,
        name: row.name,
        quantity: row.quantity,
        unit: row.unit,
        isChecked: row.isChecked,
        categoryId: row.categoryId,
        sortOrder: row.sortOrder,
        createdAt: row.createdAt,
      );
}
