import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/entities/household.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';

class GetMyHouseholdUseCase {
  GetMyHouseholdUseCase(this._repository);

  final IHouseholdRepository _repository;

  Future<Either<Failure, Household?>> call() => _repository.getMyHousehold();
}
