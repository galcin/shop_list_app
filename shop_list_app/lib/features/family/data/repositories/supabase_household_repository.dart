import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/entities/household.dart';
import 'package:shop_list_app/features/family/domain/entities/household_invite.dart';
import 'package:shop_list_app/features/family/domain/entities/household_member.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseHouseholdRepository implements IHouseholdRepository {
  SupabaseHouseholdRepository(this._client);

  final SupabaseClient _client;

  User get _currentUser {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('No signed-in user.');
    }
    return user;
  }

  Household _householdFromRow(Map<String, dynamic> row) {
    return Household(
      id: row['id'] as String,
      name: row['name'] as String,
      createdBy: row['created_by'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  HouseholdMember _memberFromRow(Map<String, dynamic> row) {
    return HouseholdMember(
      id: row['id'] as String,
      householdId: row['household_id'] as String,
      userId: row['user_id'] as String,
      email: row['email'] as String,
      role: row['role'] as String,
      joinedAt: DateTime.parse(row['joined_at'] as String),
    );
  }

  HouseholdInvite _inviteFromRow(Map<String, dynamic> row) {
    return HouseholdInvite(
      id: row['id'] as String,
      householdId: row['household_id'] as String,
      email: row['email'] as String,
      invitedBy: row['invited_by'] as String,
      status: row['status'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
    );
  }

  @override
  Future<Either<Failure, Household>> createHousehold(String name) async {
    try {
      final user = _currentUser;
      final email = user.email;
      if (email == null) {
        return const Left(ServerFailure('Signed-in user has no email.'));
      }
      final householdRow = await _client
          .from('households')
          .insert({'name': name, 'created_by': user.id})
          .select()
          .single();
      final household = _householdFromRow(householdRow);
      await _client.from('household_members').insert({
        'household_id': household.id,
        'user_id': user.id,
        'email': email,
        'role': 'owner',
      });
      return Right(household);
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Household?>> getMyHousehold() async {
    try {
      final user = _currentUser;
      final membership = await _client
          .from('household_members')
          .select()
          .eq('user_id', user.id)
          .maybeSingle();
      if (membership == null) {
        return const Right(null);
      }
      final householdRow = await _client
          .from('households')
          .select()
          .eq('id', membership['household_id'] as String)
          .single();
      return Right(_householdFromRow(householdRow));
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<HouseholdMember>>> getMembers(
    String householdId,
  ) async {
    try {
      final rows = await _client
          .from('household_members')
          .select()
          .eq('household_id', householdId)
          .order('joined_at');
      return Right(
        (rows as List)
            .map((row) => _memberFromRow(row as Map<String, dynamic>))
            .toList(),
      );
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> inviteMember({
    required String householdId,
    required String email,
  }) async {
    try {
      final user = _currentUser;
      await _client.from('household_invites').insert({
        'household_id': householdId,
        'email': email.toLowerCase(),
        'invited_by': user.id,
      });
      return const Right(null);
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        return const Left(
          ValidationFailure(
              'There is already a pending invite for that email.'),
        );
      }
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<HouseholdInvite>>> getMyPendingInvites() async {
    try {
      final email = _currentUser.email;
      if (email == null) {
        return const Right([]);
      }
      final rows = await _client
          .from('household_invites')
          .select()
          .eq('email', email.toLowerCase())
          .eq('status', 'pending');
      return Right(
        (rows as List)
            .map((row) => _inviteFromRow(row as Map<String, dynamic>))
            .toList(),
      );
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, List<HouseholdInvite>>> getHouseholdInvites(
    String householdId,
  ) async {
    try {
      final rows = await _client
          .from('household_invites')
          .select()
          .eq('household_id', householdId)
          .eq('status', 'pending')
          .order('created_at');
      return Right(
        (rows as List)
            .map((row) => _inviteFromRow(row as Map<String, dynamic>))
            .toList(),
      );
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> acceptInvite(HouseholdInvite invite) async {
    try {
      final user = _currentUser;
      final email = user.email;
      if (email == null) {
        return const Left(ServerFailure('Signed-in user has no email.'));
      }
      await _client.from('household_members').insert({
        'household_id': invite.householdId,
        'user_id': user.id,
        'email': email,
        'role': 'member',
      });
      await _client
          .from('household_invites')
          .update({'status': 'accepted'}).eq('id', invite.id);
      return const Right(null);
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> revokeInvite(String inviteId) async {
    try {
      await _client
          .from('household_invites')
          .update({'status': 'revoked'}).eq('id', inviteId);
      return const Right(null);
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> leaveHousehold(String householdId) async {
    try {
      final user = _currentUser;
      await _client
          .from('household_members')
          .delete()
          .eq('household_id', householdId)
          .eq('user_id', user.id);
      return const Right(null);
    } on PostgrestException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }
}
