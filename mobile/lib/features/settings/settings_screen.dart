import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/sync/sync_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  SyncStateSnapshot? _syncSnapshot;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _refreshSyncStatus();
  }

  Future<void> _refreshSyncStatus() async {
    final snap = await ref.read(syncServiceProvider).syncNow();
    if (mounted) setState(() => _syncSnapshot = snap);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final settingsNotifier = ref.read(appSettingsProvider.notifier);
    final backup = ref.read(backupServiceProvider);
    final repo = ref.read(travelRepositoryProvider);
    final sync = ref.read(syncServiceProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Backup')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
        children: [
          // Phase 2 Cloud Sync Card
          FutureBuilder(
            future: sync.getSessionInfo(),
            builder: (context, snap) {
              final info = snap.data;
              final signedIn = info?.token != null;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            signedIn ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
                            color: signedIn ? AppColors.emerald : AppColors.slate,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Cloud Sync (Phase 2)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                                Text(
                                  signedIn
                                      ? 'Signed in as ${info?.email ?? 'User'}'
                                      : 'Offline guest mode — optional account for Neon sync',
                                  style: const TextStyle(fontSize: 12, color: AppColors.slate),
                                ),
                              ],
                            ),
                          ),
                          if (_syncSnapshot != null)
                            Chip(label: Text(_syncSnapshot!.status.name.toUpperCase(), style: const TextStyle(fontSize: 11))),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (!signedIn)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _showAuthDialog(context, sync),
                            icon: const Icon(Icons.login_rounded),
                            label: const Text('Connect Web & Neon Sync Account'),
                          ),
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _syncing
                                    ? null
                                    : () async {
                                        setState(() => _syncing = true);
                                        final res = await sync.syncNow(uploadLocalSnapshot: true);
                                        if (mounted) {
                                          setState(() {
                                            _syncSnapshot = res;
                                            _syncing = false;
                                          });
                                        }
                                      },
                                icon: const Icon(Icons.sync_rounded),
                                label: Text(_syncing ? 'Syncing...' : 'Sync Now'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              onPressed: () async {
                                await sync.signOut();
                                await _refreshSyncStatus();
                              },
                              child: const Text('Sign Out'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 14),

          // Local Backup & Restore
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.backup_outlined),
                  title: const Text('Export Full Local Backup (JSON)'),
                  subtitle: const Text('Includes all journeys, items, bags, checkpoints & templates'),
                  onTap: () async {
                    final map = await backup.buildJsonBackup();
                    final encoded = const JsonEncoder.withIndent('  ').convert(map);
                    final file = await backup.writeExportFile('travel_checklist_backup.json', utf8.encode(encoded));
                    await Share.shareXFiles([XFile(file.path)], text: 'Travel Checklist Full Backup');
                  },
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.restore_page_outlined),
                  title: const Text('Restore from JSON Backup'),
                  subtitle: const Text('Validates schema and previews duplicates before importing'),
                  onTap: () => _importBackupFlow(context, backup),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Cross-Trip Statistics
          Card(
            child: FutureBuilder<Map<String, dynamic>>(
              future: repo.buildCrossTripAnalytics(),
              builder: (context, snap) {
                if (!snap.hasData) return const SizedBox.shrink();
                final topPacked = snap.data!['topPacked'] as List<MapEntry<String, num>>;
                final topForgotten = snap.data!['topForgottenOrLost'] as List<MapEntry<String, num>>;
                return ExpansionTile(
                  leading: const Icon(Icons.insights_rounded),
                  title: const Text('Cross-Trip Insights'),
                  subtitle: const Text('Frequently packed & forgotten items'),
                  children: [
                    if (topPacked.isEmpty && topForgotten.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Complete a journey to see multi-trip statistics.'),
                      ),
                    if (topPacked.isNotEmpty)
                      ListTile(
                        title: const Text('Most Frequently Packed', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        subtitle: Text(topPacked.map((e) => '${e.key} (${e.value}x)').join(', ')),
                      ),
                    if (topForgotten.isNotEmpty)
                      ListTile(
                        title: const Text('Frequently Unpacked / Lost', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                        subtitle: Text(topForgotten.map((e) => '${e.key} (${e.value}x)').join(', ')),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),

          // Preferences & Privacy
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Theme'),
                  trailing: DropdownButton<ThemeMode>(
                    value: settings.themeMode,
                    underline: const SizedBox.shrink(),
                    onChanged: (m) {
                      if (m != null) settingsNotifier.setThemeMode(m);
                    },
                    items: const [
                      DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                      DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                      DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                    ],
                  ),
                ),
                const Divider(),
                SwitchListTile(
                  secondary: const Icon(Icons.vibration_rounded),
                  title: const Text('Haptic feedback on packing'),
                  value: settings.hapticFeedback,
                  onChanged: settingsNotifier.setHapticFeedback,
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.currency_exchange_rounded),
                  title: const Text('Default currency'),
                  trailing: DropdownButton<String>(
                    value: settings.defaultCurrency,
                    underline: const SizedBox.shrink(),
                    onChanged: (c) {
                      if (c != null) settingsNotifier.setDefaultCurrency(c);
                    },
                    items: const [
                      DropdownMenuItem(value: 'INR', child: Text('INR (₹)')),
                      DropdownMenuItem(value: 'USD', child: Text('USD (\$)')),
                      DropdownMenuItem(value: 'EUR', child: Text('EUR (€)')),
                      DropdownMenuItem(value: 'GBP', child: Text('GBP (£)')),
                    ],
                  ),
                ),
                const Divider(),
                ListTile(
                  leading: const Icon(Icons.pin_outlined),
                  title: const Text('App PIN Lock (Privacy)'),
                  subtitle: Text(settings.appPinCode != null ? 'Enabled' : 'Disabled'),
                  onTap: () => _configurePinDialog(context, settingsNotifier, settings.appPinCode != null),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _importBackupFlow(BuildContext context, dynamic backup) async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['json']);
    if (picked == null || picked.files.single.path == null) return;
    try {
      final raw = await File(picked.files.single.path!).readAsString();
      final preview = await backup.validateAndPreviewBackup(raw);
      if (!context.mounted) return;
      final choice = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
          title: const Text('Restore Preview'),
          content: Text(
            'Found ${preview.journeyCount} journey(s), ${preview.itemCount} item(s), ${preview.templateCount} custom template(s).\n'
            '${preview.duplicateJourneyNames.isNotEmpty ? '\nMatching IDs already exist for: ${preview.duplicateJourneyNames.join(', ')}' : ''}',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, 'skip'),
              child: const Text('Import New Only'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'merge'),
              child: const Text('Overwrite Matching'),
            ),
          ],
        ),
      );
      if (choice != null) {
        final count = await backup.restoreFromPreview(preview, skipExisting: choice == 'skip');
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Restored $count journey(s) safely.')),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: $e'), backgroundColor: AppColors.crimson),
        );
      }
    }
  }

  Future<void> _configurePinDialog(
    BuildContext context,
    AppSettingsNotifier notifier,
    bool hasPin,
  ) async {
    final ctrl = TextEditingController();
    final action = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('App PIN Lock'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          obscureText: true,
          maxLength: 6,
          decoration: const InputDecoration(labelText: 'Enter 4-6 digit PIN'),
        ),
        actions: [
          if (hasPin)
            TextButton(
              onPressed: () => Navigator.pop(context, 'clear'),
              child: const Text('Disable PIN'),
            ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, 'set'), child: const Text('Save')),
        ],
      ),
    );
    if (action == 'clear') {
      await notifier.setPinCode(null);
    } else if (action == 'set' && ctrl.text.trim().length >= 4) {
      await notifier.setPinCode(ctrl.text.trim());
    }
  }

  Future<void> _showAuthDialog(BuildContext context, SyncService sync) async {
    final session = await sync.getSessionInfo();
    final urlCtrl = TextEditingController(
      text: session.serverUrl ?? 'https://travel-checklist-livid.vercel.app',
    );
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var isSignUp = false;
    var uploadLocal = true;

    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(isSignUp ? 'Create Sync Account' : 'Sign In to Sync'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'Web App Server URL')),
                const SizedBox(height: 10),
                TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
                const SizedBox(height: 10),
                TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Password')),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Upload existing offline journeys'),
                  value: uploadLocal,
                  onChanged: (v) => setS(() => uploadLocal = v ?? true),
                ),
                TextButton(
                  onPressed: () => setS(() => isSignUp = !isSignUp),
                  child: Text(isSignUp ? 'Already have an account? Sign in' : 'Need an account? Sign up'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(isSignUp ? 'Register' : 'Sign In')),
          ],
        ),
      ),
    );

    if (ok == true) {
      try {
        await sync.authenticate(
          serverUrl: urlCtrl.text,
          email: emailCtrl.text,
          password: passCtrl.text,
          isSignUp: isSignUp,
        );
        final res = await sync.syncNow(uploadLocalSnapshot: uploadLocal);
        if (mounted) {
          setState(() => _syncSnapshot = res);
          ScaffoldMessenger.of(this.context).showSnackBar(
            SnackBar(content: Text('Sync status: ${res.status.name}')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$e'), backgroundColor: AppColors.crimson),
          );
        }
      }
    }
  }
}
