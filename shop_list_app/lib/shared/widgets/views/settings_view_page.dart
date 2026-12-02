import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shop_list_app/core/theme/app_theme.dart';
import 'package:shop_list_app/core/theme/theme_simple.dart';

class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  @override
  Widget build(BuildContext context) {
    final selectedTheme = ref.watch(appThemeProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Appearance',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 4),
          SegmentedButton<AppThemeType>(
            segments: const [
              ButtonSegment<AppThemeType>(
                value: AppThemeType.dark,
                icon: Icon(Icons.dark_mode_outlined),
                label: Text('Dark'),
              ),
              ButtonSegment<AppThemeType>(
                value: AppThemeType.light,
                icon: Icon(Icons.light_mode_outlined),
                label: Text('Light'),
              ),
              ButtonSegment<AppThemeType>(
                value: AppThemeType.green,
                icon: Icon(Icons.eco_outlined),
                label: Text('Green'),
              ),
            ],
            selected: {selectedTheme},
            onSelectionChanged: (selection) {
              final themeType = selection.first;
              ref.read(appThemeProvider.notifier).setTheme(themeType);
            },
          ),
          const Divider(),
          const SizedBox(height: 8),
          // ── Catalogue ──────────────────────────────────────────────────
          const Text(
            'Catalogue',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.category_outlined),
            title: const Text('Product Categories'),
            subtitle: const Text('Manage categories and products'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go('/settings/categories'),
          ),
          const Divider(),
          const SizedBox(height: 8),
          // ── Backup & Data ───────────────────────────────────────────────
          const Text(
            'Advanced',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.storage_outlined),
            title: const Text('Backup & Data'),
            subtitle: const Text('Export/import, clear data, diagnostics'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/data'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.person_outline),
            title: const Text('Account'),
            subtitle: const Text('Sign in to prepare for family sync'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/account'),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.family_restroom_outlined),
            title: const Text('Family'),
            subtitle: const Text('Create or join a household'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/family'),
          ),
        ],
      ),
    );
  }
}
