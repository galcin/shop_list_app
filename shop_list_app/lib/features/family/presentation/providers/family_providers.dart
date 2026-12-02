import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_list_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:shop_list_app/features/family/data/repositories/supabase_household_repository.dart';
import 'package:shop_list_app/features/family/domain/entities/household.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';
import 'package:shop_list_app/features/family/domain/usecases/accept_invite_use_case.dart';
import 'package:shop_list_app/features/family/domain/usecases/create_household_use_case.dart';
import 'package:shop_list_app/features/family/domain/usecases/get_household_invites_use_case.dart';
import 'package:shop_list_app/features/family/domain/usecases/get_household_members_use_case.dart';
import 'package:shop_list_app/features/family/domain/usecases/get_my_household_use_case.dart';
import 'package:shop_list_app/features/family/domain/usecases/get_my_pending_invites_use_case.dart';
import 'package:shop_list_app/features/family/domain/usecases/invite_member_use_case.dart';
import 'package:shop_list_app/features/family/domain/usecases/leave_household_use_case.dart';
import 'package:shop_list_app/features/family/domain/usecases/revoke_invite_use_case.dart';

final householdRepositoryProvider = Provider<IHouseholdRepository>((ref) {
  return SupabaseHouseholdRepository(ref.watch(supabaseClientProvider));
});

final createHouseholdUseCaseProvider = Provider<CreateHouseholdUseCase>((ref) {
  return CreateHouseholdUseCase(ref.watch(householdRepositoryProvider));
});

final getMyHouseholdUseCaseProvider = Provider<GetMyHouseholdUseCase>((ref) {
  return GetMyHouseholdUseCase(ref.watch(householdRepositoryProvider));
});

final getHouseholdMembersUseCaseProvider =
    Provider<GetHouseholdMembersUseCase>((ref) {
  return GetHouseholdMembersUseCase(ref.watch(householdRepositoryProvider));
});

final inviteMemberUseCaseProvider = Provider<InviteMemberUseCase>((ref) {
  return InviteMemberUseCase(ref.watch(householdRepositoryProvider));
});

final getMyPendingInvitesUseCaseProvider =
    Provider<GetMyPendingInvitesUseCase>((ref) {
  return GetMyPendingInvitesUseCase(ref.watch(householdRepositoryProvider));
});

final getHouseholdInvitesUseCaseProvider =
    Provider<GetHouseholdInvitesUseCase>((ref) {
  return GetHouseholdInvitesUseCase(ref.watch(householdRepositoryProvider));
});

final acceptInviteUseCaseProvider = Provider<AcceptInviteUseCase>((ref) {
  return AcceptInviteUseCase(ref.watch(householdRepositoryProvider));
});

final revokeInviteUseCaseProvider = Provider<RevokeInviteUseCase>((ref) {
  return RevokeInviteUseCase(ref.watch(householdRepositoryProvider));
});

final leaveHouseholdUseCaseProvider = Provider<LeaveHouseholdUseCase>((ref) {
  return LeaveHouseholdUseCase(ref.watch(householdRepositoryProvider));
});

/// The current user's household, or `null` if they aren't in one.
/// Re-fetch after any create/join/leave action via `ref.invalidate`.
final myHouseholdProvider = FutureProvider.autoDispose<Household?>((ref) async {
  // Only query once signed in; otherwise there is no household to fetch.
  final authUser = await ref.watch(authStateProvider.future);
  if (authUser == null) return null;
  final result = await ref.watch(getMyHouseholdUseCaseProvider).call();
  return result.fold((failure) => throw failure, (household) => household);
});
