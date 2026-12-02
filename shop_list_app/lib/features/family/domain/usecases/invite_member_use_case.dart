import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';

final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

class InviteMemberUseCase {
  InviteMemberUseCase(this._repository);

  final IHouseholdRepository _repository;

  Future<Either<Failure, void>> call({
    required String householdId,
    required String email,
  }) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty || !_emailRegex.hasMatch(trimmed)) {
      return const Left(ValidationFailure('Enter a valid email address.'));
    }
    return _repository.inviteMember(householdId: householdId, email: trimmed);
  }
}
