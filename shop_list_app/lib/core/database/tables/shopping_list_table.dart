import 'package:drift/drift.dart';

/// Stores user-created shopping lists.
class ShoppingLists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  BoolColumn get isSynced => boolean().withDefault(const Constant(false))();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();

  /// Stable UUID used to identify this list across devices once it's
  /// synced to the family-sync backend (Supabase). Null until first synced.
  TextColumn get remoteId => text().nullable()();
}
