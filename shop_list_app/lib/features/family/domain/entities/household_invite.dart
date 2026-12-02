import 'package:equatable/equatable.dart';

class HouseholdInvite extends Equatable {
  const HouseholdInvite({
    required this.id,
    required this.householdId,
    required this.email,
    required this.invitedBy,
    required this.status,
    required this.createdAt,
  });

  final String id;
  final String householdId;
  final String email;
  final String invitedBy;

  /// `'pending'`, `'accepted'`, or `'revoked'`.
  final String status;
  final DateTime createdAt;

  bool get isPending => status == 'pending';

  @override
  List<Object?> get props =>
      [id, householdId, email, invitedBy, status, createdAt];
}
