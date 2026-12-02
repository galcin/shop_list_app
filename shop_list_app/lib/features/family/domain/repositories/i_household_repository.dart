import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/entities/household.dart';
import 'package:shop_list_app/features/family/domain/entities/household_invite.dart';
import 'package:shop_list_app/features/family/domain/entities/household_member.dart';

/// Abstraction over the household/family-sharing backend (Supabase), so the
/// rest of the app never imports `supabase_flutter` directly.
///
/// First-cut model: a signed-in user belongs to at most one household.
abstract class IHouseholdRepository {
  /// Creates a new household and makes the current user its owner member.
  Future<Either<Failure, Household>> createHousehold(String name);

  /// Returns the household the current user belongs to, or `null` if they
  /// aren't in one yet.
  Future<Either<Failure, Household?>> getMyHousehold();

  Future<Either<Failure, List<HouseholdMember>>> getMembers(String householdId);

  /// Invites [email] to join [householdId]. Fails with [ValidationFailure]
  /// if an invite is already pending for that email.
  Future<Either<Failure, void>> inviteMember({
    required String householdId,
    required String email,
  });

  /// Pending invites addressed to the current user's (verified) email.
  Future<Either<Failure, List<HouseholdInvite>>> getMyPendingInvites();

  Future<Either<Failure, List<HouseholdInvite>>> getHouseholdInvites(
    String householdId,
  );

  /// Accepts [invite]: creates a membership row for the current user and
  /// marks the invite accepted.
  Future<Either<Failure, void>> acceptInvite(HouseholdInvite invite);

  Future<Either<Failure, void>> revokeInvite(String inviteId);

  Future<Either<Failure, void>> leaveHousehold(String householdId);
}
