import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../core/domain/inventory_math.dart';
import '../../data/local/database.dart';
import '../../data/repositories/travel_repository.dart';

class CheckpointsScreen extends ConsumerWidget {
  const CheckpointsScreen({super.key, required this.journeyId});
  final String journeyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Repack Checkpoints')),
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
                      'Add hotel checkout or transit stops so every move checks items packed from home plus items purchased up to that stop.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.slate),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => _showCheckpointDialog(context, repo, cps),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Create Checkpoint'),
                    ),
                  ],
                ),
              ),
            );
          }

          return ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            header: const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: Text(
                'Hold & drag any stop to reorder · Tap Edit to rename or switch Selective Repack',
                style: TextStyle(fontSize: 11, color: AppColors.slate),
                textAlign: TextAlign.center,
              ),
            ),
            itemCount: cps.length,
            onReorderItem: (oldIndex, newIndex) async {
              if (oldIndex == newIndex) return;
              final next = List<Checkpoint>.from(cps);
              final moved = next.removeAt(oldIndex);
              next.insert(newIndex, moved);
              await repo.reorderCheckpoints(journeyId, next.map((c) => c.id).toList());
            },
            itemBuilder: (context, idx) {
              final cp = cps[idx];
              final total = cp.totalExpectedItemsSnapshot ?? 0;
              final verified = cp.verifiedItemsSnapshot ?? 0;
              final missing = cp.missingItemsSnapshot ?? 0;
              final isCompleted = cp.completedAt != null;
              final pct = total == 0 ? 0 : ((verified / total) * 100).round();
              final scope = SelectiveCheckpointScope.parse(cp.notes);

              return Column(
                key: ValueKey(cp.id),
                children: [
                  ReorderableDelayedDragStartListener(
                    index: idx,
                    child: Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ReorderableDragStartListener(
                              index: idx,
                              child: const Padding(
                                padding: EdgeInsets.only(right: 6),
                                child: Icon(Icons.drag_indicator_rounded, size: 18, color: AppColors.slate),
                              ),
                            ),
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: (isCompleted ? AppColors.emerald : (scope.isSelective ? AppColors.amber : AppColors.cyan)).withValues(alpha: 0.16),
                              child: isCompleted
                                  ? const Icon(Icons.verified_rounded, color: AppColors.emerald, size: 18)
                                  : Text(
                                      '${idx + 1}',
                                      style: AppTheme.tabularNumberStyle.copyWith(
                                        color: scope.isSelective ? AppColors.amber : AppColors.cyan,
                                        fontSize: 13,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                        title: Row(
                          children: [
                            Expanded(child: Text(cp.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                            if (scope.isSelective)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.amber.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'Fresh-up / Selective',
                                  style: TextStyle(fontSize: 10, color: AppColors.amber, fontWeight: FontWeight.w700),
                                ),
                              ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (cp.location != null && cp.location!.isNotEmpty) Text(cp.location!),
                            if (scope.isSelective)
                              Text(
                                'Selective: ${scope.bagIds.length} bag(s)${scope.itemIds.isNotEmpty ? ' + ${scope.itemIds.length} item(s)' : ''}',
                                style: const TextStyle(fontSize: 11, color: AppColors.amber),
                              ),
                            Text(
                              '$verified/$total verified ($pct%)${missing > 0 ? ' · $missing missing' : ''}${isCompleted ? ' · Completed ${DateFormat('d MMM HH:mm').format(cp.completedAt!.toLocal())}' : ' · Tap to repack'}',
                              style: TextStyle(
                                fontSize: 12,
                                color: missing > 0 ? AppColors.crimson : AppColors.slate,
                              ),
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'Edit checkpoint / Selective Repack',
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(Icons.edit_outlined, size: 19),
                              onPressed: () => _showCheckpointDialog(context, repo, cps, editing: cp),
                            ),
                            PopupMenuButton<String>(
                              onSelected: (action) async {
                                if (action == 'edit') {
                                  await _showCheckpointDialog(context, repo, cps, editing: cp);
                                } else if (action == 'insert_after') {
                                  await _showCheckpointDialog(context, repo, cps, insertAtIndex: idx + 1);
                                } else if (action == 'move_up') {
                                  await repo.moveCheckpoint(cp.id, -1);
                                } else if (action == 'move_down') {
                                  await repo.moveCheckpoint(cp.id, 1);
                                } else if (action == 'delete') {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: const Text('Remove Checkpoint?'),
                                      content: Text('Remove "${cp.name}" from this journey?'),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                        FilledButton(
                                          style: FilledButton.styleFrom(backgroundColor: AppColors.crimson),
                                          onPressed: () => Navigator.pop(ctx, true),
                                          child: const Text('Remove'),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm == true) await repo.deleteCheckpoint(cp.id);
                                }
                              },
                              itemBuilder: (_) => [
                                const PopupMenuItem(value: 'edit', child: Text('Edit stop & Selective Repack')),
                                const PopupMenuItem(value: 'insert_after', child: Text('Insert stop after this')),
                                if (idx > 0) const PopupMenuItem(value: 'move_up', child: Text('Move up')),
                                if (idx < cps.length - 1) const PopupMenuItem(value: 'move_down', child: Text('Move down')),
                                const PopupMenuDivider(),
                                const PopupMenuItem(value: 'delete', child: Text('Remove checkpoint')),
                              ],
                            ),
                          ],
                        ),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => CheckpointVerifyScreen(checkpoint: cp),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Center(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: AppColors.slate,
                        ),
                        onPressed: () => _showCheckpointDialog(context, repo, cps, insertAtIndex: idx + 1),
                        icon: const Icon(Icons.add_circle_outline_rounded, size: 15),
                        label: Text(
                          idx < cps.length - 1 ? 'Insert stop between #${idx + 1} and #${idx + 2}' : 'Add next stop',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
      floatingActionButton: StreamBuilder<List<Checkpoint>>(
        stream: repo.watchCheckpoints(journeyId),
        builder: (context, snap) {
          final cps = snap.data ?? const <Checkpoint>[];
          return FloatingActionButton.extended(
            onPressed: () => _showCheckpointDialog(context, repo, cps),
            icon: const Icon(Icons.add_location_alt_outlined),
            label: const Text('Add Checkpoint'),
          );
        },
      ),
    );
  }

  Future<void> _showCheckpointDialog(
    BuildContext context,
    TravelRepository repo,
    List<Checkpoint> existing, {
    Checkpoint? editing,
    int? insertAtIndex,
  }) async {
    final bags = await repo.watchBags(journeyId).first;
    final items = await repo.watchJourneyItems(journeyId).first;
    final activeItems = items.where((i) => i.quantities.availableActiveQty > 1e-6).toList();
    if (!context.mounted) return;

    final existingScope = editing != null ? SelectiveCheckpointScope.parse(editing.notes) : const SelectiveCheckpointScope();
    final nameCtrl = TextEditingController(text: editing?.name ?? '');
    final locCtrl = TextEditingController(text: editing?.location ?? '');
    var preset = AppConstants.checkpointPresets[2];
    var targetIdx = insertAtIndex ?? existing.length;
    var isSelective = existingScope.isSelective;
    final selectedBagIds = existingScope.bagIds.toSet();
    final selectedItemIds = existingScope.itemIds.toSet();

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(
            editing != null
                ? 'Edit Repack Checkpoint'
                : (insertAtIndex != null ? 'Insert Stop In Between' : 'New Repack Checkpoint'),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (editing == null) ...[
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
                ],
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Checkpoint name',
                    hintText: 'e.g., Fresh-up Stop / Hotel C2',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: locCtrl,
                  decoration: const InputDecoration(labelText: 'Hotel / Stay / Location (optional)'),
                ),
                if (editing == null && existing.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  DropdownButtonFormField<int>(
                    initialValue: targetIdx,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Position in itinerary'),
                    items: [
                      const DropdownMenuItem(value: 0, child: Text('At the very start (before #1)')),
                      for (var i = 0; i < existing.length; i++)
                        DropdownMenuItem(
                          value: i + 1,
                          child: Text('After #${i + 1}: ${existing[i].name}'),
                        ),
                    ],
                    onChanged: (v) => setS(() => targetIdx = v ?? existing.length),
                  ),
                ],
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Selective Repack (Fresh-up Stop)', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  subtitle: const Text(
                    'Only verify opened small bags / chosen items instead of full luggage',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: isSelective,
                  onChanged: (v) => setS(() => isSelective = v),
                ),
                if (isSelective) ...[
                  if (bags.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    const Text('Opened bags at this stop:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: bags.map((b) {
                        final sel = selectedBagIds.contains(b.id);
                        return FilterChip(
                          label: Text(b.name, style: const TextStyle(fontSize: 11)),
                          selected: sel,
                          onSelected: (v) => setS(() {
                            if (v) {
                              selectedBagIds.add(b.id);
                            } else {
                              selectedBagIds.remove(b.id);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                  if (activeItems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text('Specific extra items taken out (optional):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: activeItems.map((it) {
                        final sel = selectedItemIds.contains(it.id);
                        return FilterChip(
                          label: Text(it.name, style: const TextStyle(fontSize: 11)),
                          selected: sel,
                          onSelected: (v) => setS(() {
                            if (v) {
                              selectedItemIds.add(it.id);
                            } else {
                              selectedItemIds.remove(it.id);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(editing != null ? 'Save Changes' : 'Add Stop'),
            ),
          ],
        ),
      ),
    );

    if (ok == true) {
      if (editing != null) {
        await repo.updateCheckpoint(
          checkpointId: editing.id,
          name: nameCtrl.text.trim().isEmpty ? editing.name : nameCtrl.text.trim(),
          location: locCtrl.text,
          selectiveBagIds: isSelective ? selectedBagIds.toList() : const [],
          selectiveItemIds: isSelective ? selectedItemIds.toList() : const [],
        );
      } else {
        await repo.createCheckpoint(
          journeyId: journeyId,
          name: nameCtrl.text.trim().isEmpty ? (isSelective ? 'Fresh-up Selective Repack' : preset) : nameCtrl.text.trim(),
          location: locCtrl.text,
          insertAtIndex: targetIdx,
          selectiveBagIds: isSelective ? selectedBagIds.toList() : const [],
          selectiveItemIds: isSelective ? selectedItemIds.toList() : const [],
        );
      }
    }
  }
}

class CheckpointVerifyScreen extends ConsumerStatefulWidget {
  const CheckpointVerifyScreen({super.key, required this.checkpoint});
  final Checkpoint checkpoint;

  @override
  ConsumerState<CheckpointVerifyScreen> createState() => _CheckpointVerifyScreenState();
}

class _CheckpointVerifyScreenState extends ConsumerState<CheckpointVerifyScreen> {
  @override
  void initState() {
    super.initState();
    // Auto-sync items packed from home + purchased up to this stop when opening an active checkpoint
    if (widget.checkpoint.completedAt == null) {
      Future.microtask(
        () => ref.read(travelRepositoryProvider).syncPendingCheckpointItems(widget.checkpoint.id),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.checkpoint.name),
        actions: [
          if (widget.checkpoint.completedAt == null) ...[
            IconButton(
              tooltip: 'Selective Repack / Opened Bags',
              icon: const Icon(Icons.filter_alt_outlined),
              onPressed: () => _configureSelectiveScope(context, repo),
            ),
            IconButton(
              tooltip: 'Refresh with latest items',
              icon: const Icon(Icons.sync_rounded),
              onPressed: () => repo.syncPendingCheckpointItems(widget.checkpoint.id),
            ),
          ],
        ],
      ),
      body: StreamBuilder<List<Checkpoint>>(
        stream: repo.watchCheckpoints(widget.checkpoint.journeyId),
        builder: (context, cpSnap) {
          final currentCp = cpSnap.data?.where((c) => c.id == widget.checkpoint.id).firstOrNull ?? widget.checkpoint;
          final scope = SelectiveCheckpointScope.parse(currentCp.notes);

          return StreamBuilder<List<Bag>>(
            stream: repo.watchBags(widget.checkpoint.journeyId),
            builder: (context, bagSnap) {
              final bagMap = {for (final b in (bagSnap.data ?? const <Bag>[])) b.id: b};
              return StreamBuilder<List<Compartment>>(
                stream: repo.watchJourneyCompartments(widget.checkpoint.journeyId),
                builder: (context, compSnap) {
                  final compMap = {for (final c in (compSnap.data ?? const <Compartment>[])) c.id: c};
                  return StreamBuilder<List<ItemAllocation>>(
                    stream: repo.watchJourneyAllocations(widget.checkpoint.journeyId),
                    builder: (context, allocSnap) {
                      final allAllocs = allocSnap.data ?? const <ItemAllocation>[];
                      return StreamBuilder<List<JourneyItem>>(
                        stream: repo.watchJourneyItems(widget.checkpoint.journeyId),
                        builder: (context, itemSnap) {
                          final itemMap = {for (final i in (itemSnap.data ?? const <JourneyItem>[])) i.id: i};
                          return StreamBuilder<List<CheckpointVerification>>(
                            stream: repo.watchCheckpointVerifications(widget.checkpoint.id),
                            builder: (context, snap) {
                              final verifs = snap.data ?? const <CheckpointVerification>[];
                              final verifiedCount = verifs.where((v) => v.status == 'verified').length;
                              final missingCount = verifs.where((v) => v.status == 'missing').length;
                              final pendingCount = verifs.where((v) => v.status == 'pending').length;

                              return Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Card(
                                      child: Padding(
                                        padding: const EdgeInsets.all(14),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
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
                                                      Text(
                                                        currentCp.completedAt != null
                                                            ? 'Completed — historical snapshot preserved'
                                                            : (scope.isSelective
                                                                ? 'Selective Fresh-up: counting split items inside ${scope.bagIds.length} opened bag(s)'
                                                                : 'Includes items packed from home + acquired up to this stop'),
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color: currentCp.completedAt != null
                                                              ? AppColors.emerald
                                                              : (scope.isSelective ? AppColors.amber : AppColors.slate),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                if (currentCp.completedAt == null)
                                                  FilledButton(
                                                    onPressed: () async {
                                                      await repo.completeCheckpoint(widget.checkpoint.id);
                                                      if (context.mounted) Navigator.pop(context);
                                                    },
                                                    child: const Text('Complete'),
                                                  ),
                                              ],
                                            ),
                                            if (currentCp.completedAt == null && pendingCount > 0) ...[
                                              const SizedBox(height: 10),
                                              SizedBox(
                                                width: double.infinity,
                                                child: OutlinedButton.icon(
                                                  onPressed: () => repo.verifyAllRemainingAtCheckpoint(widget.checkpoint.id),
                                                  icon: const Icon(Icons.done_all_rounded, size: 18),
                                                  label: Text('Verify All Remaining ($pendingCount)'),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: verifs.isEmpty
                                        ? Center(
                                            child: Padding(
                                              padding: const EdgeInsets.all(24),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  const Text(
                                                    'No items in this checkpoint yet. Pack items, or adjust Selective Repack bags/items if this is a fresh-up stop.',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(color: AppColors.slate),
                                                  ),
                                                  if (currentCp.completedAt == null) ...[
                                                    const SizedBox(height: 12),
                                                    OutlinedButton.icon(
                                                      onPressed: () => _configureSelectiveScope(context, repo),
                                                      icon: const Icon(Icons.filter_alt_outlined, size: 18),
                                                      label: const Text('Select Opened Bags / Items'),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          )
                                        : ListView.separated(
                                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                                            itemCount: verifs.length,
                                            separatorBuilder: (context, index) => const SizedBox(height: 8),
                                            itemBuilder: (context, idx) {
                                              final v = verifs[idx];
                                              final item = itemMap[v.journeyItemId];
                                              final unit = item?.unit ?? '';
                                              final totalActive = item?.quantities.availableActiveQty;
                                              final itemAllocs = allAllocs.where((a) => a.journeyItemId == v.journeyItemId).toList();
                                              final splitParts = itemAllocs.map((a) {
                                                final bName = bagMap[a.bagId]?.name ?? 'Bag';
                                                final cName = a.compartmentId != null ? compMap[a.compartmentId!]?.name : null;
                                                final loc = cName != null ? '$bName ($cName)' : bName;
                                                return '$loc: ${formatQty(a.quantity)}';
                                              }).toList();
                                              final showTotalNote = totalActive != null && (totalActive - v.expectedQtySnapshot).abs() > 1e-6;

                                              return Card(
                                                child: ListTile(
                                                  title: Text(v.itemNameSnapshot, style: const TextStyle(fontWeight: FontWeight.w600)),
                                                  subtitle: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(
                                                        'Expected: ${formatQty(v.expectedQtySnapshot, unit)}${showTotalNote ? ' (of ${formatQty(totalActive, unit)} total)' : ''}',
                                                      ),
                                                      if (splitParts.isNotEmpty)
                                                        Text(
                                                          splitParts.join(' · '),
                                                          style: const TextStyle(fontSize: 11, color: AppColors.cyan),
                                                        ),
                                                    ],
                                                  ),
                                                  trailing: SegmentedButton<String>(
                                                    segments: const [
                                                      ButtonSegment(value: 'verified', icon: Icon(Icons.check_rounded, size: 16)),
                                                      ButtonSegment(value: 'missing', icon: Icon(Icons.close_rounded, size: 16)),
                                                      ButtonSegment(value: 'pending', icon: Icon(Icons.remove_rounded, size: 16)),
                                                    ],
                                                    selected: {v.status},
                                                    onSelectionChanged: currentCp.completedAt != null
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
                          );
                        },
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _configureSelectiveScope(BuildContext context, TravelRepository repo) async {
    final bags = await repo.watchBags(widget.checkpoint.journeyId).first;
    final items = await repo.watchJourneyItems(widget.checkpoint.journeyId).first;
    final activeItems = items.where((i) => i.quantities.availableActiveQty > 1e-6).toList();
    final cps = await repo.watchCheckpoints(widget.checkpoint.journeyId).first;
    final latestCp = cps.where((c) => c.id == widget.checkpoint.id).firstOrNull ?? widget.checkpoint;
    final parsed = SelectiveCheckpointScope.parse(latestCp.notes);
    if (!context.mounted) return;

    var isSelective = parsed.isSelective;
    final selectedBagIds = parsed.bagIds.toSet();
    final selectedItemIds = parsed.itemIds.toSet();

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Repack Scope (Full vs Selective)'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Selective Repack (Fresh-up)', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  subtitle: const Text('Verify only selected opened bags / specific items', style: TextStyle(fontSize: 11)),
                  value: isSelective,
                  onChanged: (v) => setS(() => isSelective = v),
                ),
                if (isSelective) ...[
                  if (bags.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    const Text('Opened bags:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: bags.map((b) {
                        return FilterChip(
                          label: Text(b.name, style: const TextStyle(fontSize: 11)),
                          selected: selectedBagIds.contains(b.id),
                          onSelected: (v) => setS(() {
                            if (v) {
                              selectedBagIds.add(b.id);
                            } else {
                              selectedBagIds.remove(b.id);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                  if (activeItems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text('Specific items:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: activeItems.map((it) {
                        return FilterChip(
                          label: Text(it.name, style: const TextStyle(fontSize: 11)),
                          selected: selectedItemIds.contains(it.id),
                          onSelected: (v) => setS(() {
                            if (v) {
                              selectedItemIds.add(it.id);
                            } else {
                              selectedItemIds.remove(it.id);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                  ],
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Apply Scope')),
          ],
        ),
      ),
    );

    if (ok == true) {
      await repo.updateCheckpointSelectiveScope(
        checkpointId: widget.checkpoint.id,
        selectiveBagIds: isSelective ? selectedBagIds.toList() : const [],
        selectiveItemIds: isSelective ? selectedItemIds.toList() : const [],
      );
    }
  }
}
