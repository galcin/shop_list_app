import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_list_app/features/auth/data/repositories/supabase_auth_repository.dart';
import 'package:shop_list_app/features/auth/domain/entities/auth_user.dart'
    show AppAuthUser;
import 'package:shop_list_app/features/auth/domain/repositories/i_auth_repository.dart';
import 'package:shop_list_app/features/auth/domain/usecases/send_otp_use_case.dart';
import 'package:shop_list_app/features/auth/domain/usecases/sign_out_use_case.dart';
import 'package:shop_list_app/features/auth/domain/usecases/verify_otp_use_case.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

final authRepositoryProvider = Provider<IAuthRepository>((ref) {
  return SupabaseAuthRepository(ref.watch(supabaseClientProvider));
});

/// Emits the signed-in [AppAuthUser], or null when signed out. Starts with
/// the repository's current value so UI doesn't flash a "signed out" state
/// on first build while the stream's first event is still in flight.
final authStateProvider = StreamProvider<AppAuthUser?>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  return repository.authStateChanges();
});

final sendOtpUseCaseProvider = Provider<SendOtpUseCase>((ref) {
  return SendOtpUseCase(ref.watch(authRepositoryProvider));
});

final verifyOtpUseCaseProvider = Provider<VerifyOtpUseCase>((ref) {
  return VerifyOtpUseCase(ref.watch(authRepositoryProvider));
});

final signOutUseCaseProvider = Provider<SignOutUseCase>((ref) {
  return SignOutUseCase(ref.watch(authRepositoryProvider));
});
