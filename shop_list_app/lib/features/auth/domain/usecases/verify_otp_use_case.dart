import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/auth/domain/entities/auth_user.dart';
import 'package:shop_list_app/features/auth/domain/repositories/i_auth_repository.dart';

/// Verifies the one-time code emailed to the user and completes sign-in.
///
/// Doesn't assume a fixed code length — Supabase's email OTP length is a
/// configurable dashboard setting (Authentication → Providers → Email), not
/// something the client can rely on being 6 digits.
class VerifyOtpUseCase {
  VerifyOtpUseCase(this._repository);

  final IAuthRepository _repository;

  Future<Either<Failure, AppAuthUser>> call({
    required String email,
    required String token,
  }) async {
    final trimmedEmail = email.trim();
    final trimmedToken = token.trim();
    if (trimmedEmail.isEmpty) {
      return const Left(ValidationFailure('Email is required.'));
    }
    if (trimmedToken.isEmpty || int.tryParse(trimmedToken) == null) {
      return const Left(ValidationFailure('Enter the code from your email.'));
    }
    return _repository.verifyOtp(email: trimmedEmail, token: trimmedToken);
  }
}
