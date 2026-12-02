import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/auth/domain/repositories/i_auth_repository.dart';

/// Signs the current user out of Supabase Auth.
class SignOutUseCase {
  SignOutUseCase(this._repository);

  final IAuthRepository _repository;

  Future<Either<Failure, void>> call() => _repository.signOut();
}
