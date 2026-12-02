import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:shop_list_app/core/database/app_database.dart';
import 'package:shop_list_app/core/database/tables/app_meta_table.dart';
import 'package:shop_list_app/core/providers/core_providers.dart';
import 'package:shop_list_app/core/sync/sync_providers.dart';
import 'package:shop_list_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:shop_list_app/features/family/domain/entities/household.dart';
import 'package:shop_list_app/features/family/domain/entities/household_invite.dart';
import 'package:shop_list_app/features/family/domain/entities/household_member.dart';
import 'package:shop_list_app/features/family/presentation/providers/family_providers.dart';
import 'package:shop_list_app/shared/extensions/context_extensions.dart';

/// Settings → Family screen.
///
/// Shows, depending on state: a prompt to sign in, pending invites to
/// accept plus a "create a household" form, or (once in a household) the
/// household name, member list, an invite-by-email form, and a leave
/// action. Does not sync any app data yet — household membership only.
class FamilyPage extends ConsumerStatefulWidget {
  const FamilyPage({super.key});

  @override
  ConsumerState<FamilyPage> createState() => _FamilyPageState();
}

class _FamilyPageState extends ConsumerState<FamilyPage> {
  final _householdNameController = TextEditingController();
  final _inviteEmailController = TextEditingController();
  bool _isBusy = false;

  @override
  void dispose() {
    _householdNameController.dispose();
    _inviteEmailController.dispose();
    super.dispose();
  }

  void _refreshHousehold() => ref.invalidate(myHouseholdProvider);

  Future<void> _createHousehold() async {
    final name = _householdNameController.text.trim();
    setState(() => _isBusy = true);
    final result = await ref.read(createHouseholdUseCaseProvider).call(name);
    if (!mounted) return;
    setState(() => _isBusy = false);
    result.fold(
      (failure) => context.showSnackBar(failure.message, isError: true),
      (_) {
        _householdNameController.clear();
        _refreshHousehold();
      },
    );
  }

  Future<void> _inviteMember(String householdId) async {
    final email = _inviteEmailController.text.trim();
    setState(() => _isBusy = true);
    final result = await ref.read(inviteMemberUseCaseProvider).call(
          householdId: householdId,
          email: email,
        );
    if (!mounted) return;
    setState(() => _isBusy = false);
    result.fold(
      (failure) => context.showSnackBar(failure.message, isError: true),
      (_) {
        _inviteEmailController.clear();
        context.showSnackBar('Invited $email');
        setState(() {}); // refresh the invites FutureBuilder below
      },
    );
  }

  Future<void> _acceptInvite(HouseholdInvite invite) async {
    setState(() => _isBusy = true);
    final result = await ref.read(acceptInviteUseCaseProvider).call(invite);
    if (!mounted) return;
    setState(() => _isBusy = false);
    result.fold(
      (failure) => context.showSnackBar(failure.message, isError: true),
      (_) => _refreshHousehold(),
    );
  }

  Future<void> _leaveHousehold(String householdId) async {
    setState(() => _isBusy = true);
    final result =
        await ref.read(leaveHouseholdUseCaseProvider).call(householdId);
    if (!mounted) return;
    setState(() => _isBusy = false);
    result.fold(
      (failure) => context.showSnackBar(failure.message, isError: true),
      (_) => _refreshHousehold(),
    );
  }

  Future<void> _syncNow() async {
    setState(() => _isBusy = true);
    try {
      await ref.read(shoppingListSyncRunnerProvider)();
      if (!mounted) return;
      context.showSnackBar('Shopping lists synced');
      setState(() {}); // refresh the "last synced" FutureBuilder below
    } catch (e) {
      if (!mounted) return;
      context.showSnackBar('Sync failed: $e', isError: true);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Family')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: authState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Text('Could not load account: $error'),
          data: (user) {
            if (user == null) {
              return _buildSignInPrompt(context);
            }
            final householdAsync = ref.watch(myHouseholdProvider);
            return householdAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Text(
                'Could not load household: $error',
                style: TextStyle(color: context.colorScheme.error),
              ),
              data: (household) {
                if (household == null) {
                  return _buildNoHousehold(context);
                }
                return _buildHousehold(context, household);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildSignInPrompt(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Sign in to create or join a family household.',
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => GoRouter.of(context).push('/settings/account'),
          child: const Text('Go to Account'),
        ),
      ],
    );
  }

  Widget _buildNoHousehold(BuildContext context) {
    return ListView(
      children: [
        Text(
          'Pending invites',
          style: context.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        FutureBuilder(
          future: ref.read(getMyPendingInvitesUseCaseProvider).call(),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              );
            }
            final invites = snapshot.data!.fold<List<HouseholdInvite>>(
              (failure) => [],
              (invites) => invites,
            );
            if (invites.isEmpty) {
              return Text(
                'No pending invites.',
                style: TextStyle(color: context.colorScheme.onSurfaceVariant),
              );
            }
            return Column(
              children: invites
                  .map(
                    (invite) => Card(
                      child: ListTile(
                        title: Text('Invite for ${invite.email}'),
                        trailing: FilledButton(
                          onPressed:
                              _isBusy ? null : () => _acceptInvite(invite),
                          child: const Text('Accept'),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 8),
        Text('Create a household', style: context.textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: _householdNameController,
          decoration: const InputDecoration(
            labelText: 'Household name',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _isBusy ? null : _createHousehold,
          child: const Text('Create'),
        ),
      ],
    );
  }

  Widget _buildHousehold(BuildContext context, Household household) {
    return ListView(
      children: [
        Text(household.name, style: context.textTheme.titleLarge),
        const SizedBox(height: 16),
        Text('Members', style: context.textTheme.titleMedium),
        const SizedBox(height: 8),
        FutureBuilder(
          future:
              ref.read(getHouseholdMembersUseCaseProvider).call(household.id),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              );
            }
            final members = snapshot.data!.fold<List<HouseholdMember>>(
              (failure) => [],
              (members) => members,
            );
            return Column(
              children: members
                  .map(
                    (member) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        member.isOwner ? Icons.star : Icons.person_outline,
                      ),
                      title: Text(member.email),
                      subtitle: Text(member.role),
                    ),
                  )
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        const Divider(),
        const SizedBox(height: 8),
        Text('Invite a member', style: context.textTheme.titleMedium),
        const SizedBox(height: 8),
        TextField(
          controller: _inviteEmailController,
          keyboardType: TextInputType.emailAddress,
          decoration: const InputDecoration(
            labelText: 'Email',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: _isBusy ? null : () => _inviteMember(household.id),
          child: const Text('Send invite'),
        ),
        const SizedBox(height: 24),
        const Divider(),
        const SizedBox(height: 8),
        Text('Shopping list sync', style: context.textTheme.titleMedium),
        const SizedBox(height: 8),
        FutureBuilder<AppMetaEntry?>(
          future: (ref
                  .read(databaseProvider)
                  .select(ref.read(databaseProvider).appMeta)
                ..where((t) => t.key.equals(AppMetaKeys.lastShoppingSyncAt)))
              .getSingleOrNull(),
          builder: (context, snapshot) {
            final lastSynced = snapshot.data?.value;
            return Text(
              lastSynced == null
                  ? 'Never synced yet'
                  : 'Last synced: ${DateTime.parse(lastSynced).toLocal()}',
              style: TextStyle(color: context.colorScheme.onSurfaceVariant),
            );
          },
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _isBusy ? null : _syncNow,
          icon: const Icon(Icons.sync),
          label: const Text('Sync now'),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: _isBusy ? null : () => _leaveHousehold(household.id),
          icon: const Icon(Icons.exit_to_app),
          label: const Text('Leave household'),
        ),
      ],
    );
  }
}
