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
      appBar: AppBar(title: const Text('Settings & Security')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 48),
        children: [
          // Zero-Knowledge E2EE & Google Cloud Sync Card
          FutureBuilder(
            future: sync.getSessionInfo(),
            builder: (context, snap) {
              final info = snap.data;
              final signedIn = info?.token != null;
              final hasPassphrase = info?.savedPassphrase != null && info!.savedPassphrase!.length >= 6;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: Image.asset('assets/repack_logo.png', width: 38, height: 38),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Repack Zero-Knowledge Sync',
                                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                                ),
                                Text(
                                  signedIn
                                      ? '${info?.email ?? 'Signed in'}${hasPassphrase ? ' · E2EE Unlocked' : ' · Passphrase Required'}'
                                      : 'Offline guest mode · Optional E2EE Cloud Vault',
                                  style: const TextStyle(fontSize: 12, color: AppColors.slate),
                                ),
                              ],
                            ),
                          ),
                          if (_syncSnapshot != null)
                            Chip(
                              label: Text(
                                _syncSnapshot!.e2eeActive ? 'E2EE' : _syncSnapshot!.status.name.toUpperCase(),
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.emerald.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.emerald.withValues(alpha: 0.25)),
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.verified_user_outlined, size: 16, color: AppColors.emerald),
                                SizedBox(width: 6),
                                Text(
                                  'Privacy Guarantee (Server-Operator Unreadable)',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.emerald),
                                ),
                              ],
                            ),
                            SizedBox(height: 4),
                            Text(
                              '• End-to-End Encrypted locally with AES-256-GCM + PBKDF2-SHA256.\n'
                              '• Your encryption passphrase never leaves your device.\n'
                              '• Neon PostgreSQL stores only opaque ciphertext—neither the server operator nor other users can read your trips.\n'
                              '• Google Sign-In uses only basic profile (openid, email, profile).',
                              style: TextStyle(fontSize: 11, color: AppColors.slate, height: 1.4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (!signedIn) ...[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: () => _handleGoogleSignIn(context, sync),
                            icon: const Icon(Icons.g_mobiledata_rounded, size: 24),
                            label: const Text('Continue with Google'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => _showAuthDialog(context, sync),
                            icon: const Icon(Icons.email_outlined, size: 18),
                            label: const Text('Sign In / Register with Email'),
                          ),
                        ),
                      ] else ...[
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.icon(
                                onPressed: _syncing
                                    ? null
                                    : () => _syncWithPassphrase(context, sync, info?.savedPassphrase),
                                icon: const Icon(Icons.lock_outline_rounded, size: 18),
                                label: Text(_syncing ? 'Encrypting & Syncing...' : 'Sync E2EE Vault'),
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
                        if (hasPassphrase)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () => _syncWithPassphrase(context, sync, null),
                              child: const Text('Change / Re-enter Encryption Passphrase', style: TextStyle(fontSize: 12)),
                            ),
                          ),
                      ],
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
                    final file = await backup.writeExportFile('repack_backup.json', utf8.encode(encoded));
                    await Share.shareXFiles([XFile(file.path)], text: 'Repack Full Backup');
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

  Future<void> _handleGoogleSignIn(BuildContext context, SyncService sync) async {
    try {
      final info = await sync.getSessionInfo();
      await sync.signInWithGoogle(serverUrl: info.serverUrl ?? SyncService.defaultServerUrl);
      if (!context.mounted) return;
      await _syncWithPassphrase(context, sync, info.savedPassphrase);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Google sign-in failed: $e'), backgroundColor: AppColors.crimson),
        );
      }
    }
  }

  Future<void> _syncWithPassphrase(
    BuildContext context,
    SyncService sync,
    String? existingPassphrase,
  ) async {
    var passphrase = existingPassphrase;
    var remember = true;

    if (passphrase == null || passphrase.length < 6) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => StatefulBuilder(
          builder: (ctx, setS) => AlertDialog(
            title: const Text('End-to-End Encryption Key'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Enter your personal encryption passphrase (min 6 chars). Your AES-256-GCM key is derived strictly on this device so the server operator cannot read your data.',
                  style: TextStyle(fontSize: 12, color: AppColors.slate),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Encryption Passphrase *'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Remember on this device', style: TextStyle(fontSize: 13)),
                  value: remember,
                  onChanged: (v) => setS(() => remember = v ?? true),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Unlock & Sync')),
            ],
          ),
        ),
      );
      if (ok != true) return;
      passphrase = ctrl.text;
    }

    setState(() => _syncing = true);
    try {
      final res = await sync.syncEncryptedVault(
        passphrase: passphrase,
        rememberPassphraseOnDevice: remember,
      );
      if (mounted) {
        setState(() {
          _syncSnapshot = res;
          _syncing = false;
        });
        ScaffoldMessenger.of(this.context).showSnackBar(
          SnackBar(content: Text('Encrypted Vault Synced (v${res.vaultVersion ?? 1})')),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _syncing = false);
        ScaffoldMessenger.of(this.context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppColors.crimson),
        );
      }
    }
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
      text: session.serverUrl ?? SyncService.defaultServerUrl,
    );
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    var isSignUp = false;

    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(isSignUp ? 'Create Repack Account' : 'Sign In to Repack'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: urlCtrl, decoration: const InputDecoration(labelText: 'Server URL')),
                const SizedBox(height: 10),
                TextField(controller: emailCtrl, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email')),
                const SizedBox(height: 10),
                TextField(controller: passCtrl, obscureText: true, decoration: const InputDecoration(labelText: 'Account Password')),
                const SizedBox(height: 8),
                const Text(
                  'After signing in, you will set/enter your Zero-Knowledge E2EE passphrase (stored only on your device).',
                  style: TextStyle(fontSize: 11, color: AppColors.slate),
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
        if (context.mounted) {
          await _syncWithPassphrase(context, sync, session.savedPassphrase);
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
