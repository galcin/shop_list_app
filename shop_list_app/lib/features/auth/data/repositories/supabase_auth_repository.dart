import 'package:dartz/dartz.dart';
import 'package:shop_list_app/core/error/failures.dart';
import 'package:shop_list_app/features/auth/domain/entities/auth_user.dart';
import 'package:shop_list_app/features/auth/domain/repositories/i_auth_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseAuthRepository implements IAuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  AppAuthUser? _toAuthUser(User? user) {
    if (user == null) return null;
    final email = user.email;
    if (email == null) return null;
    return AppAuthUser(id: user.id, email: email);
  }

  @override
  AppAuthUser? get currentUser => _toAuthUser(_client.auth.currentUser);

  @override
  Stream<AppAuthUser?> authStateChanges() {
    return _client.auth.onAuthStateChange.map(
      (data) => _toAuthUser(data.session?.user),
    );
  }

  @override
  Future<Either<Failure, void>> sendOtp(String email) async {
    try {
      await _client.auth.signInWithOtp(email: email);
      return const Right(null);
    } on AuthException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, AppAuthUser>> verifyOtp({
    required String email,
    required String token,
  }) async {
    try {
      final response = await _client.auth.verifyOTP(
        type: OtpType.email,
        email: email,
        token: token,
      );
      final authUser = _toAuthUser(response.user);
      if (authUser == null) {
        return const Left(
            ServerFailure('Verification failed. Please try again.'));
      }
      return Right(authUser);
    } on AuthException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> signOut() async {
    try {
      await _client.auth.signOut();
      return const Right(null);
    } on AuthException catch (e) {
      return Left(ServerFailure(e.message));
    } catch (e) {
      return Left(NetworkFailure(e.toString()));
    }
  }
}
