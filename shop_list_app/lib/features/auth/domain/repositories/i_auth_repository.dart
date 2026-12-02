import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/auth/domain/entities/auth_user.dart';

/// Abstraction over the auth backend (Supabase), so the rest of the app
/// never imports `supabase_flutter` directly.
abstract class IAuthRepository {
  /// Emits the current user whenever the auth session changes (sign in,
  /// sign out, token refresh), starting with the current value.
  Stream<AppAuthUser?> authStateChanges();

  AppAuthUser? get currentUser;

  /// Sends a 6-digit one-time code to [email] via Supabase Auth.
  Future<Either<Failure, void>> sendOtp(String email);

  /// Verifies the [token] sent to [email]. On success the user is signed in
  /// and [authStateChanges] emits the new [AppAuthUser].
  Future<Either<Failure, AppAuthUser>> verifyOtp({
    required String email,
    required String token,
  });

  Future<Either<Failure, void>> signOut();
}
