import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shop_list_app/features/backup/presentation/widgets/backup_section.dart';
import 'package:shop_list_app/features/pantry/presentation/providers/pantry_providers.dart';

/// Settings sub-page grouping everything that isn't core app configuration:
/// backup/restore, destructive data actions, and diagnostics. Kept separate
/// from [SettingsView] so that page only shows Appearance + Catalogue.
class DataManagementPage extends ConsumerWidget {
  const DataManagementPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Data')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ── Backup ───────────────────────────────────────────────────────
          const BackupSection(),
          const Divider(),
          const SizedBox(height: 8),
          // ── Data management ─────────────────────────────────────────────
          const Text(
            'Data',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 4),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.delete_sweep_outlined, color: Colors.red),
            title: const Text('Clear Pantry'),
            subtitle: const Text('Remove all items from your pantry'),
            onTap: () async {
              final confirm = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Clear Pantry'),
                  content: const Text(
                      'This will permanently delete all pantry items. This cannot be undone.'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      style: TextButton.styleFrom(foregroundColor: Colors.red),
                      child: const Text('Clear All'),
                    ),
                  ],
                ),
              );
              if (confirm == true && context.mounted) {
                await ref.read(pantryItemsProvider.notifier).clearAll();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Pantry cleared'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              }
            },
          ),
          const Divider(),
          const SizedBox(height: 8),
          // ── Diagnostics ──────────────────────────────────────────────────
          const Text('Diagnostics',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.bug_report_outlined),
            title: const Text('View Logs'),
            subtitle: const Text('Application diagnostics and logs'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/settings/diagnostics'),
          ),
        ],
      ),
    );
  }
}
