import 'package:equatable/equatable.dart';

class HouseholdMember extends Equatable {
  const HouseholdMember({
    required this.id,
    required this.householdId,
    required this.userId,
    required this.email,
    required this.role,
    required this.joinedAt,
  });

  final String id;
  final String householdId;
  final String userId;
  final String email;

  /// `'owner'` or `'member'`.
  final String role;
  final DateTime joinedAt;

  bool get isOwner => role == 'owner';

  @override
  List<Object?> get props => [id, householdId, userId, email, role, joinedAt];
}
