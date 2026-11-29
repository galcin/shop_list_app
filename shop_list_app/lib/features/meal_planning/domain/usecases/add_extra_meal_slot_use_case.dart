import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/meal_planning/domain/entities/meal_slot.dart';
import 'package:shop_list_app/features/meal_planning/domain/entities/meal_type.dart';
import 'package:shop_list_app/features/meal_planning/domain/repositories/i_meal_plan_repository.dart';

/// Adds an extra meal slot for a day/meal type that already has one, e.g. a
/// second breakfast. The returned slot is empty and ready to be assigned a
/// recipe via [AssignRecipeToSlotUseCase].
class AddExtraMealSlotUseCase {
  AddExtraMealSlotUseCase(this._repository);

  final IMealPlanRepository _repository;

  Future<Either<Failure, MealSlot>> call({
    required int planId,
    required DateTime date,
    required MealType mealType,
  }) async {
    try {
      final slot = await _repository.addExtraSlot(
        planId: planId,
        date: date,
        mealType: mealType,
      );
      return Right(slot);
    } catch (e) {
      return Left(DatabaseFailure(e.toString()));
    }
  }
}
