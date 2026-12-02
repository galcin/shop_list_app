import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';

class LeaveHouseholdUseCase {
  LeaveHouseholdUseCase(this._repository);

  final IHouseholdRepository _repository;

  Future<Either<Failure, void>> call(String householdId) {
    return _repository.leaveHousehold(householdId);
  }
}
