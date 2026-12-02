import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_list_app/core/providers/core_providers.dart';
import 'package:shop_list_app/core/sync/shopping_list_sync_service.dart';
import 'package:shop_list_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:shop_list_app/features/family/presentation/providers/family_providers.dart';

final shoppingListSyncServiceProvider =
    Provider<ShoppingListSyncService>((ref) {
  return ShoppingListSyncService(
    ref.watch(databaseProvider),
    ref.watch(supabaseClientProvider),
  );
});

/// A callable that runs one push+pull sync cycle for shopping lists, if
/// (and only if) the user is signed in and belongs to a household — no-op
/// otherwise, since there's nothing to sync for a user not in a household
/// yet. Exposed as a provider (rather than a bare top-level function) so it
/// can be invoked uniformly from both other providers and from widgets
/// (`ref.read(shoppingListSyncRunnerProvider)()`).
final shoppingListSyncRunnerProvider = Provider<Future<void> Function()>((ref) {
  return () async {
    final authUser = ref.read(authStateProvider).valueOrNull;
    if (authUser == null) return;

    final householdResult =
        await ref.read(getMyHouseholdUseCaseProvider).call();
    final household = householdResult.fold((failure) => null, (h) => h);
    if (household == null) return;

    await ref
        .read(shoppingListSyncServiceProvider)
        .syncForHousehold(household.id);
  };
});
