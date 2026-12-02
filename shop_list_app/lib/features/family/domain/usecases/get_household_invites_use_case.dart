import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/entities/household_invite.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';

class GetHouseholdInvitesUseCase {
  GetHouseholdInvitesUseCase(this._repository);

  final IHouseholdRepository _repository;

  Future<Either<Failure, List<HouseholdInvite>>> call(String householdId) {
    return _repository.getHouseholdInvites(householdId);
  }
}
