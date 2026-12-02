import 'package:equatable/equatable.dart';

/// The currently signed-in user, as far as the app's domain layer is
/// concerned. Deliberately minimal for this first auth pass — just enough
/// to show "signed in as x@y.com" and to key future household/invite rows.
///
/// Named `AppAuthUser` (not `AuthUser`) to avoid colliding with Supabase's
/// own `AuthUser` class from `package:supabase_flutter`.
class AppAuthUser extends Equatable {
  const AppAuthUser({
    required this.id,
    required this.email,
  });

  /// Supabase auth user id (uuid).
  final String id;

  final String email;

  @override
  List<Object?> get props => [id, email];
}
