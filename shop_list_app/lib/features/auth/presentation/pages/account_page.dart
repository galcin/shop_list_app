import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_list_app/features/auth/presentation/providers/auth_providers.dart';
import 'package:shop_list_app/shared/extensions/context_extensions.dart';

/// Account sign-in screen.
///
/// Flow: enter email → Supabase emails a 6-digit one-time code → enter the
/// code → signed in. Signing in here just establishes "who you are" for the
/// upcoming family-sync feature; it does not gate or sync any app data yet.
class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});

  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

enum _AccountStep { enterEmail, enterCode }

class _AccountPageState extends ConsumerState<AccountPage> {
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  _AccountStep _step = _AccountStep.enterEmail;
  bool _isLoading = false;
  String? _pendingEmail;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _emailController.text.trim();
    setState(() => _isLoading = true);
    final result = await ref.read(sendOtpUseCaseProvider).call(email);
    if (!mounted) return;
    setState(() => _isLoading = false);
    result.fold(
      (failure) => context.showSnackBar(failure.message, isError: true),
      (_) {
        setState(() {
          _pendingEmail = email;
          _step = _AccountStep.enterCode;
        });
        context.showSnackBar('Code sent to $email');
      },
    );
  }

  Future<void> _verifyCode() async {
    final email = _pendingEmail;
    if (email == null) return;
    setState(() => _isLoading = true);
    final result = await ref.read(verifyOtpUseCaseProvider).call(
          email: email,
          token: _codeController.text.trim(),
        );
    if (!mounted) return;
    setState(() => _isLoading = false);
    result.fold(
      (failure) => context.showSnackBar(failure.message, isError: true),
      (user) {
        context.showSnackBar('Signed in as ${user.email}');
        setState(() {
          _step = _AccountStep.enterEmail;
          _pendingEmail = null;
          _emailController.clear();
          _codeController.clear();
        });
      },
    );
  }

  Future<void> _signOut() async {
    setState(() => _isLoading = true);
    final result = await ref.read(signOutUseCaseProvider).call();
    if (!mounted) return;
    setState(() => _isLoading = false);
    result.fold(
      (failure) => context.showSnackBar(failure.message, isError: true),
      (_) => context.showSnackBar('Signed out'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: authState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Text(
            'Could not load account: $error',
            style: TextStyle(color: context.colorScheme.error),
          ),
          data: (user) {
            if (user != null) {
              return _buildSignedIn(context, user.email);
            }
            return _step == _AccountStep.enterEmail
                ? _buildEnterEmail(context)
                : _buildEnterCode(context);
          },
        ),
      ),
    );
  }

  Widget _buildSignedIn(BuildContext context, String email) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.check_circle_outline,
            color: context.colorScheme.primary, size: 32),
        const SizedBox(height: 12),
        Text(
          'Signed in as',
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(email, style: context.textTheme.titleMedium),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: _isLoading ? null : _signOut,
          icon: const Icon(Icons.logout),
          label: const Text('Sign out'),
        ),
      ],
    );
  }

  Widget _buildEnterEmail(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Sign in with a one-time code to prepare for family sync. '
          'This does not change how the app works yet.',
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(
            labelText: 'Email',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _isLoading ? null : _sendCode(),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _isLoading ? null : _sendCode,
          child: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Send code'),
        ),
      ],
    );
  }

  Widget _buildEnterCode(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Enter the code sent to $_pendingEmail',
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _codeController,
          keyboardType: TextInputType.number,
          maxLength: 10,
          decoration: const InputDecoration(
            labelText: 'Code',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _isLoading ? null : _verifyCode(),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _isLoading ? null : _verifyCode,
          child: _isLoading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Verify'),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _isLoading
              ? null
              : () => setState(() {
                    _step = _AccountStep.enterEmail;
                    _pendingEmail = null;
                  }),
          child: const Text('Use a different email'),
        ),
      ],
    );
  }
}
