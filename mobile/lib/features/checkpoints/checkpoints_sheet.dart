import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../core/domain/inventory_math.dart';
import '../../data/local/database.dart';

class CheckpointsScreen extends ConsumerWidget {
  const CheckpointsScreen({super.key, required this.journeyId});
  final String journeyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Travel Checkpoints')),
      body: StreamBuilder<List<Checkpoint>>(
        stream: repo.watchCheckpoints(journeyId),
        builder: (context, snap) {
          final cps = snap.data ?? const <Checkpoint>[];
          if (cps.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.fact_check_outlined, size: 52, color: AppColors.slate),
                    const SizedBox(height: 12),
                    const Text('No checkpoints yet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 6),
                    const Text(
                      'Verify belongings independently before leaving home, checking out of hotels, or boarding trains.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.slate),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => _createCheckpointDialog(context, repo),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Create Checkpoint'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: cps.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, idx) {
              final cp = cps[idx];
              final total = cp.totalExpectedItemsSnapshot ?? 0;
              final verified = cp.verifiedItemsSnapshot ?? 0;
              final missing = cp.missingItemsSnapshot ?? 0;
              final isCompleted = cp.completedAt != null;
              final pct = total == 0 ? 0 : ((verified / total) * 100).round();

              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: Icon(
                    isCompleted ? Icons.verified_rounded : Icons.pending_actions_rounded,
                    color: isCompleted ? AppColors.emerald : AppColors.cyan,
                  ),
                  title: Text(cp.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (cp.location != null && cp.location!.isNotEmpty) Text(cp.location!),
                      Text(
                        '$verified/$total verified ($pct%)${missing > 0 ? ' · $missing missing' : ''}${isCompleted ? ' · Completed ${DateFormat('d MMM HH:mm').format(cp.completedAt!.toLocal())}' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: missing > 0 ? AppColors.crimson : AppColors.slate,
                        ),
                      ),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CheckpointVerifyScreen(checkpoint: cp),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createCheckpointDialog(context, repo),
        icon: const Icon(Icons.add_location_alt_outlined),
        label: const Text('Add Checkpoint'),
      ),
    );
  }

  Future<void> _createCheckpointDialog(BuildContext context, dynamic repo) async {
    final nameCtrl = TextEditingController();
    final locCtrl = TextEditingController();
    var preset = AppConstants.checkpointPresets.first;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Verification Checkpoint'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: preset,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Preset'),
                  items: AppConstants.checkpointPresets
                      .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      setS(() {
                        preset = v;
                        if (nameCtrl.text.isEmpty) nameCtrl.text = v;
                      });
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: nameCtrl,
                  decoration: InputDecoration(
                    labelText: 'Checkpoint name',
                    hintText: preset,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: locCtrl,
                  decoration: const InputDecoration(labelText: 'Hotel / Station / Location (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
          ],
        ),
      ),
    );

    if (ok == true) {
      await repo.createCheckpoint(
        journeyId: journeyId,
        name: nameCtrl.text.trim().isEmpty ? preset : nameCtrl.text.trim(),
        location: locCtrl.text,
      );
    }
  }
}

class CheckpointVerifyScreen extends ConsumerWidget {
  const CheckpointVerifyScreen({super.key, required this.checkpoint});
  final Checkpoint checkpoint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(checkpoint.name),
        actions: [
          if (checkpoint.completedAt == null)
            IconButton(
              tooltip: 'Refresh with newly acquired items',
              icon: const Icon(Icons.sync_rounded),
              onPressed: () => repo.syncPendingCheckpointItems(checkpoint.id),
            ),
        ],
      ),
      body: StreamBuilder<List<CheckpointVerification>>(
        stream: repo.watchCheckpointVerifications(checkpoint.id),
        builder: (context, snap) {
          final verifs = snap.data ?? const <CheckpointVerification>[];
          final verifiedCount = verifs.where((v) => v.status == 'verified').length;
          final missingCount = verifs.where((v) => v.status == 'missing').length;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '$verifiedCount / ${verifs.length} verified',
                                style: AppTheme.tabularNumberStyle.copyWith(fontSize: 18),
                              ),
                              if (missingCount > 0)
                                Text(
                                  '$missingCount marked missing',
                                  style: const TextStyle(color: AppColors.crimson, fontWeight: FontWeight.w600),
                                ),
                              if (checkpoint.completedAt != null)
                                const Text(
                                  'Completed — historical snapshot preserved',
                                  style: TextStyle(fontSize: 12, color: AppColors.emerald),
                                ),
                            ],
                          ),
                        ),
                        if (checkpoint.completedAt == null)
                          FilledButton(
                            onPressed: () async {
                              await repo.completeCheckpoint(checkpoint.id);
                              if (context.mounted) Navigator.pop(context);
                            },
                            child: const Text('Complete'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: verifs.isEmpty
                    ? const Center(child: Text('No active items to verify at this checkpoint.'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                        itemCount: verifs.length,
                        separatorBuilder: (context, index) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final v = verifs[idx];
                          return Card(
                            child: ListTile(
                              title: Text(v.itemNameSnapshot, style: const TextStyle(fontWeight: FontWeight.w600)),
                              subtitle: Text('Expected: ${formatQty(v.expectedQtySnapshot)}'),
                              trailing: SegmentedButton<String>(
                                segments: const [
                                  ButtonSegment(value: 'verified', icon: Icon(Icons.check_rounded, size: 16)),
                                  ButtonSegment(value: 'missing', icon: Icon(Icons.close_rounded, size: 16)),
                                  ButtonSegment(value: 'pending', icon: Icon(Icons.remove_rounded, size: 16)),
                                ],
                                selected: {v.status},
                                onSelectionChanged: checkpoint.completedAt != null
                                    ? null
                                    : (sel) => repo.setCheckpointVerificationStatus(
                                          verificationId: v.id,
                                          status: sel.first,
                                        ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
