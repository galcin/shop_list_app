import 'package:drift/drift.dart';
import 'package:shop_list_app/core/database/app_database.dart';
import 'package:shop_list_app/core/database/tables/app_meta_table.dart';
import 'package:shop_list_app/core/utils/app_logger.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// Push-then-pull poll-based sync of shopping lists/items against the
/// Supabase mirror tables defined in
/// supabase/migrations/0002_shopping_sync.sql, scoped to a single
/// household. Conflict resolution is last-write-wins by `updatedAt`;
/// deletes are soft (tombstones), never hard-deleted locally or remotely.
///
/// Known limitation (first pass): `productId`/`categoryId` on shopping
/// items reference the per-device product catalogue by integer id and are
/// NOT synced — only name/quantity/unit/checked/sort order travel across
/// devices.
class ShoppingListSyncService {
  ShoppingListSyncService(this._db, this._client);

  final AppDatabase _db;
  final SupabaseClient _client;
  static const _uuid = Uuid();

  Future<void> syncForHousehold(String householdId) async {
    try {
      await _push(householdId);
      await _pull(householdId);
      await _db.into(_db.appMeta).insertOnConflictUpdate(
            AppMetaCompanion.insert(
              key: AppMetaKeys.lastShoppingSyncAt,
              value: DateTime.now().toIso8601String(),
            ),
          );
      AppLogger.instance.info('[Sync] shopping lists synced OK');
    } catch (e, stack) {
      AppLogger.instance.error('[Sync] shopping list sync failed',
          error: e, stackTrace: stack);
      rethrow;
    }
  }

  // ── Push: upload local dirty rows ───────────────────────────────────────

  Future<void> _push(String householdId) async {
    // Lists first (items reference a list's remote_id as a foreign key).
    final dirtyLists = await (_db.select(_db.shoppingLists)
          ..where((t) => t.isSynced.equals(false)))
        .get();

    for (final list in dirtyLists) {
      final remoteId = list.remoteId ?? _uuid.v4();
      if (list.remoteId == null) {
        await (_db.update(_db.shoppingLists)
              ..where((t) => t.id.equals(list.id)))
            .write(ShoppingListsCompanion(remoteId: Value(remoteId)));
      }
      await _client.from('shopping_lists').upsert({
        'remote_id': remoteId,
        'household_id': householdId,
        'name': list.name,
        'created_at': list.createdAt.toIso8601String(),
        'updated_at': list.updatedAt.toIso8601String(),
        'is_deleted': list.isDeleted,
      });
      await (_db.update(_db.shoppingLists)..where((t) => t.id.equals(list.id)))
          .write(const ShoppingListsCompanion(isSynced: Value(true)));
    }

    final dirtyItems = await (_db.select(_db.shoppingItems)
          ..where((t) => t.isSynced.equals(false)))
        .get();

    for (final item in dirtyItems) {
      final list = await (_db.select(_db.shoppingLists)
            ..where((t) => t.id.equals(item.listId)))
          .getSingleOrNull();
      // The parent list must have a remoteId by now (either already synced,
      // or pushed earlier in this same loop above).
      final listRemoteId = list?.remoteId;
      if (listRemoteId == null) continue;

      final remoteId = item.remoteId ?? _uuid.v4();
      if (item.remoteId == null) {
        await (_db.update(_db.shoppingItems)
              ..where((t) => t.id.equals(item.id)))
            .write(ShoppingItemsCompanion(remoteId: Value(remoteId)));
      }
      await _client.from('shopping_items').upsert({
        'remote_id': remoteId,
        'list_remote_id': listRemoteId,
        'name': item.name,
        'quantity': item.quantity,
        'unit': item.unit,
        'is_checked': item.isChecked,
        'sort_order': item.sortOrder,
        'created_at': item.createdAt.toIso8601String(),
        'updated_at': item.updatedAt.toIso8601String(),
        'is_deleted': item.isDeleted,
      });
      await (_db.update(_db.shoppingItems)..where((t) => t.id.equals(item.id)))
          .write(const ShoppingItemsCompanion(isSynced: Value(true)));
    }
  }

  // ── Pull: apply remote rows that are newer than our local copy ─────────

  Future<void> _pull(String householdId) async {
    final remoteLists = await _client
        .from('shopping_lists')
        .select()
        .eq('household_id', householdId) as List;

    for (final row in remoteLists) {
      final map = row as Map<String, dynamic>;
      final remoteId = map['remote_id'] as String;
      final remoteUpdatedAt = DateTime.parse(map['updated_at'] as String);

      final local = await (_db.select(_db.shoppingLists)
            ..where((t) => t.remoteId.equals(remoteId)))
          .getSingleOrNull();

      if (local == null) {
        await _db.into(_db.shoppingLists).insert(
              ShoppingListsCompanion.insert(
                name: map['name'] as String,
                remoteId: Value(remoteId),
                createdAt: Value(DateTime.parse(map['created_at'] as String)),
                updatedAt: Value(remoteUpdatedAt),
                isDeleted: Value(map['is_deleted'] as bool),
                isSynced: const Value(true),
              ),
            );
      } else if (remoteUpdatedAt.isAfter(local.updatedAt)) {
        await (_db.update(_db.shoppingLists)
              ..where((t) => t.id.equals(local.id)))
            .write(ShoppingListsCompanion(
          name: Value(map['name'] as String),
          updatedAt: Value(remoteUpdatedAt),
          isDeleted: Value(map['is_deleted'] as bool),
          isSynced: const Value(true),
        ));
      }
    }

    // Re-read local lists so newly-inserted-from-remote rows have a local id
    // to attach pulled items to.
    final remoteItems = await _client
        .from('shopping_items')
        .select('*, shopping_lists!inner(household_id)')
        .eq('shopping_lists.household_id', householdId) as List;

    for (final row in remoteItems) {
      final map = row as Map<String, dynamic>;
      final remoteId = map['remote_id'] as String;
      final listRemoteId = map['list_remote_id'] as String;
      final remoteUpdatedAt = DateTime.parse(map['updated_at'] as String);

      final localList = await (_db.select(_db.shoppingLists)
            ..where((t) => t.remoteId.equals(listRemoteId)))
          .getSingleOrNull();
      if (localList == null) continue; // shouldn't happen — lists synced above

      final local = await (_db.select(_db.shoppingItems)
            ..where((t) => t.remoteId.equals(remoteId)))
          .getSingleOrNull();

      if (local == null) {
        await _db.into(_db.shoppingItems).insert(
              ShoppingItemsCompanion.insert(
                listId: localList.id,
                name: map['name'] as String,
                quantity: Value((map['quantity'] as num).toDouble()),
                unit: Value(map['unit'] as String),
                isChecked: Value(map['is_checked'] as bool),
                sortOrder: Value(map['sort_order'] as int),
                remoteId: Value(remoteId),
                createdAt: Value(DateTime.parse(map['created_at'] as String)),
                updatedAt: Value(remoteUpdatedAt),
                isDeleted: Value(map['is_deleted'] as bool),
                isSynced: const Value(true),
              ),
            );
      } else if (remoteUpdatedAt.isAfter(local.updatedAt)) {
        await (_db.update(_db.shoppingItems)
              ..where((t) => t.id.equals(local.id)))
            .write(ShoppingItemsCompanion(
          name: Value(map['name'] as String),
          quantity: Value((map['quantity'] as num).toDouble()),
          unit: Value(map['unit'] as String),
          isChecked: Value(map['is_checked'] as bool),
          sortOrder: Value(map['sort_order'] as int),
          updatedAt: Value(remoteUpdatedAt),
          isDeleted: Value(map['is_deleted'] as bool),
          isSynced: const Value(true),
        ));
      }
    }
  }
}
