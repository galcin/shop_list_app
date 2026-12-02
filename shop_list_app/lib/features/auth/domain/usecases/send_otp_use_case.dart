import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/auth/domain/repositories/i_auth_repository.dart';

/// Basic client-side sanity check so we don't fire a network request for an
/// obviously malformed address. Supabase/the email provider is still the
/// source of truth for real validation.
final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Sends a one-time login code to the given email address.
class SendOtpUseCase {
  SendOtpUseCase(this._repository);

  final IAuthRepository _repository;

  Future<Either<Failure, void>> call(String email) async {
    final trimmed = email.trim();
    if (trimmed.isEmpty || !_emailRegex.hasMatch(trimmed)) {
      return const Left(ValidationFailure('Enter a valid email address.'));
    }
    return _repository.sendOtp(trimmed);
  }
}
