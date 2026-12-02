import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/entities/household_member.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';

class GetHouseholdMembersUseCase {
  GetHouseholdMembersUseCase(this._repository);

  final IHouseholdRepository _repository;

  Future<Either<Failure, List<HouseholdMember>>> call(String householdId) {
    return _repository.getMembers(householdId);
  }
}
