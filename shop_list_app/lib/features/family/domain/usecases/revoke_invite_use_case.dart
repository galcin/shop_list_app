import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';

class RevokeInviteUseCase {
  RevokeInviteUseCase(this._repository);

  final IHouseholdRepository _repository;

  Future<Either<Failure, void>> call(String inviteId) {
    return _repository.revokeInvite(inviteId);
  }
}
