import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/family/domain/entities/household.dart';
import 'package:shop_list_app/features/family/domain/repositories/i_household_repository.dart';

class CreateHouseholdUseCase {
  CreateHouseholdUseCase(this._repository);

  final IHouseholdRepository _repository;

  Future<Either<Failure, Household>> call(String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      return const Left(ValidationFailure('Household name must not be empty.'));
    }
    return _repository.createHousehold(trimmed);
  }
}
