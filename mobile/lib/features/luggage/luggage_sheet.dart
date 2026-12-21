import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../core/domain/inventory_math.dart';
import '../../data/local/database.dart';
import '../../data/repositories/travel_repository.dart';

class LuggageSheet extends ConsumerWidget {
  const LuggageSheet({super.key, required this.journeyId});
  final String journeyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Luggage & Compartments'),
      ),
      body: StreamBuilder<List<Bag>>(
        stream: repo.watchBags(journeyId),
        builder: (context, bagSnap) {
          final bags = bagSnap.data ?? const <Bag>[];
          return StreamBuilder<List<JourneyItem>>(
            stream: repo.watchJourneyItems(journeyId),
            builder: (context, itemSnap) {
              final items = itemSnap.data ?? const <JourneyItem>[];
              return StreamBuilder<List<ItemAllocation>>(
                stream: repo.watchJourneyAllocations(journeyId),
                builder: (context, allocSnap) {
                  final allocs = allocSnap.data ?? const <ItemAllocation>[];
                  final summaries = repo.computeBagWeights(
                    bagsList: bags,
                    itemsList: items,
                    allocations: allocs,
                  );

                  if (bags.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.luggage_rounded, size: 52, color: AppColors.slate),
                            const SizedBox(height: 12),
                            const Text('No bags added yet', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            const SizedBox(height: 6),
                            const Text(
                              'Add suitcases, backpacks, or pouches with compartments to organize items and track estimated weight.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.slate),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => _showBagDialog(context, repo),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Add Bag'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final itemMap = {for (final i in items) i.id: i};
                  final activeItems = items.where((i) => i.quantities.availableActiveQty > 1e-6).toList();

                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                    itemCount: summaries.length,
                    separatorBuilder: (context, index) => const SizedBox(height: 12),
                    itemBuilder: (context, idx) {
                      final s = summaries[idx];
                      final bag = s.bag;
                      final bagAllocs = allocs.where((a) => a.bagId == bag.id).toList();
                      final totalKg = s.totalGrams / 1000.0;
                      final maxKg = bag.maxWeightGrams != null ? bag.maxWeightGrams! / 1000.0 : null;

                      return Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    bag.isCabin ? Icons.backpack_outlined : Icons.luggage_outlined,
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(bag.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                                        Text(
                                          '${bag.bagType} · ${bag.isCabin ? 'Cabin' : 'Checked'} · ${bag.ownership}',
                                          style: const TextStyle(fontSize: 12, color: AppColors.slate),
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Edit Bag',
                                    icon: const Icon(Icons.edit_outlined, size: 20),
                                    onPressed: () => _showBagDialog(context, repo, existing: bag),
                                  ),
                                  IconButton(
                                    tooltip: 'Bag QR Code',
                                    icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                                    onPressed: () => _showQrDialog(context, bag),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete Bag',
                                    icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppColors.crimson),
                                    onPressed: () => _confirmDeleteBag(context, repo, bag, bagAllocs.length),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  PopupMenuButton<String>(
                                    initialValue: bag.status,
                                    onSelected: (st) => repo.updateBagStatus(bag.id, st),
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(value: 'ok', child: Text('Status: OK')),
                                      PopupMenuItem(value: 'checked', child: Text('Status: Checked In')),
                                      PopupMenuItem(value: 'missing', child: Text('Status: Missing')),
                                      PopupMenuItem(value: 'damaged', child: Text('Status: Damaged')),
                                    ],
                                    child: Chip(
                                      visualDensity: VisualDensity.compact,
                                      label: Text('Status: ${bag.status.toUpperCase()}', style: const TextStyle(fontSize: 11)),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Weight: ${totalKg.toStringAsFixed(2)} kg${maxKg != null ? ' / ${maxKg.toStringAsFixed(1)} kg' : ''}'
                                      '${s.unknownWeightItemCount > 0 ? ' (${s.unknownWeightItemCount} unknown)' : ''}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: s.exceedsLimit ? AppColors.crimson : AppColors.slate,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (maxKg != null && maxKg > 0) ...[
                                const SizedBox(height: 6),
                                LinearProgressIndicator(
                                  value: (totalKg / maxKg).clamp(0.0, 1.0),
                                  color: s.exceedsLimit ? AppColors.crimson : AppColors.emerald,
                                  minHeight: 6,
                                ),
                              ],
                              const SizedBox(height: 10),
                              StreamBuilder<List<Compartment>>(
                                stream: repo.watchCompartmentsForBag(bag.id),
                                builder: (context, compSnap) {
                                  final comps = compSnap.data ?? const <Compartment>[];
                                  final compIds = comps.map((c) => c.id).toSet();
                                  final unassignedAllocs = bagAllocs
                                      .where((a) => a.compartmentId == null || !compIds.contains(a.compartmentId))
                                      .toList();

                                  return Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          ActionChip(
                                            avatar: const Icon(Icons.create_new_folder_outlined, size: 15),
                                            label: const Text('Add Compartment', style: TextStyle(fontSize: 11)),
                                            onPressed: () => _showCompartmentDialog(context, repo, bagId: bag.id),
                                          ),
                                          if (activeItems.isNotEmpty)
                                            ActionChip(
                                              avatar: const Icon(Icons.add_box_outlined, size: 15),
                                              label: const Text('Assign Item', style: TextStyle(fontSize: 11)),
                                              onPressed: () => _showAssignItemDialog(
                                                context,
                                                repo,
                                                bags: bags,
                                                items: activeItems,
                                                initialBagId: bag.id,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),
                                      // Compartment-by-compartment contents breakdown
                                      ...comps.map((c) {
                                        final compAllocs = bagAllocs.where((a) => a.compartmentId == c.id).toList();
                                        return _CompartmentSection(
                                          title: c.name,
                                          icon: Icons.folder_open_rounded,
                                          allocs: compAllocs,
                                          itemMap: itemMap,
                                          onRename: () => _showCompartmentDialog(context, repo, bagId: bag.id, existing: c),
                                          onDelete: () => _confirmDeleteCompartment(context, repo, c),
                                          onAssignHere: activeItems.isEmpty
                                              ? null
                                              : () => _showAssignItemDialog(
                                                    context,
                                                    repo,
                                                    bags: bags,
                                                    items: activeItems,
                                                    initialBagId: bag.id,
                                                    initialCompartmentId: c.id,
                                                  ),
                                          onEditAlloc: (alloc, item) => _showEditAllocationDialog(
                                            context,
                                            repo,
                                            allocation: alloc,
                                            item: item,
                                            bags: bags,
                                          ),
                                          onRemoveAlloc: (alloc) => repo.deleteAllocation(alloc.id),
                                        );
                                      }),
                                      // General / unassigned compartment items inside this bag
                                      if (unassignedAllocs.isNotEmpty || comps.isEmpty)
                                        _CompartmentSection(
                                          title: comps.isEmpty ? 'Bag Contents' : 'General (No Compartment)',
                                          icon: Icons.inventory_2_outlined,
                                          allocs: unassignedAllocs,
                                          itemMap: itemMap,
                                          onAssignHere: activeItems.isEmpty
                                              ? null
                                              : () => _showAssignItemDialog(
                                                    context,
                                                    repo,
                                                    bags: bags,
                                                    items: activeItems,
                                                    initialBagId: bag.id,
                                                  ),
                                          onEditAlloc: (alloc, item) => _showEditAllocationDialog(
                                            context,
                                            repo,
                                            allocation: alloc,
                                            item: item,
                                            bags: bags,
                                          ),
                                          onRemoveAlloc: (alloc) => repo.deleteAllocation(alloc.id),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showBagDialog(context, repo),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Bag'),
      ),
    );
  }

  Future<void> _showBagDialog(BuildContext context, TravelRepository repo, {Bag? existing}) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final emptyCtrl = TextEditingController(
      text: existing?.emptyWeightGrams != null ? (existing!.emptyWeightGrams! / 1000.0).toStringAsFixed(2) : '',
    );
    final maxCtrl = TextEditingController(
      text: existing?.maxWeightGrams != null ? (existing!.maxWeightGrams! / 1000.0).toStringAsFixed(2) : '',
    );
    final compCtrl = TextEditingController();
    var bagType = existing?.bagType ?? AppConstants.bagTypes.first;
    if (!AppConstants.bagTypes.contains(bagType)) {
      bagType = AppConstants.bagTypes.first;
    }
    var isCabin = existing?.isCabin ?? true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text(existing == null ? 'Add Bag / Container' : 'Edit Bag'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Bag name *', hintText: 'e.g., Blue Cabin Trolley'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: bagType,
                  decoration: const InputDecoration(labelText: 'Bag type'),
                  items: AppConstants.bagTypes.map((t) => DropdownMenuItem(value: t, child: Text(t))).toList(),
                  onChanged: (v) => setS(() => bagType = v ?? 'Backpack'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: emptyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Empty kg'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: maxCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Limit kg'),
                      ),
                    ),
                  ],
                ),
                if (existing == null) ...[
                  const SizedBox(height: 10),
                  TextField(
                    controller: compCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Compartments (comma separated)',
                      hintText: 'Main, Front Pocket, Laptop Sleeve',
                    ),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Cabin luggage'),
                  value: isCabin,
                  onChanged: (v) => setS(() => isCabin = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(existing == null ? 'Add Bag' : 'Save'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final emptyKg = double.tryParse(emptyCtrl.text.trim());
      final maxKg = double.tryParse(maxCtrl.text.trim());
      if (existing == null) {
        await repo.createBag(
          journeyId: journeyId,
          name: nameCtrl.text,
          bagType: bagType,
          emptyWeightGrams: emptyKg != null ? emptyKg * 1000 : null,
          maxWeightGrams: maxKg != null ? maxKg * 1000 : null,
          isCabin: isCabin,
          initialCompartments: compCtrl.text.split(','),
        );
      } else {
        await repo.updateBag(
          bagId: existing.id,
          name: nameCtrl.text,
          bagType: bagType,
          emptyWeightGrams: emptyKg != null ? emptyKg * 1000 : null,
          maxWeightGrams: maxKg != null ? maxKg * 1000 : null,
          isCabin: isCabin,
        );
      }
    }
  }

  Future<void> _confirmDeleteBag(
    BuildContext context,
    TravelRepository repo,
    Bag bag,
    int allocCount,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Bag?'),
        content: Text(
          allocCount > 0
              ? 'Delete "${bag.name}" and its compartments? $allocCount item assignment(s) will be removed from this bag (items remain in your checklist).'
              : 'Delete "${bag.name}" and its compartments?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.crimson),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await repo.deleteBag(bag.id);
    }
  }

  Future<void> _showCompartmentDialog(
    BuildContext context,
    TravelRepository repo, {
    required String bagId,
    Compartment? existing,
  }) async {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(existing == null ? 'Add Compartment' : 'Rename Compartment'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Compartment name', hintText: 'e.g., Front Pocket'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(existing == null ? 'Add' : 'Save'),
          ),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      if (existing == null) {
        await repo.addCompartment(bagId: bagId, name: ctrl.text);
      } else {
        await repo.updateCompartment(compartmentId: existing.id, name: ctrl.text);
      }
    }
  }

  Future<void> _confirmDeleteCompartment(
    BuildContext context,
    TravelRepository repo,
    Compartment comp,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Compartment?'),
        content: Text('Remove compartment "${comp.name}"? Items inside will move to General inside the bag.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.crimson),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await repo.deleteCompartment(comp.id);
    }
  }

  Future<void> _showAssignItemDialog(
    BuildContext context,
    TravelRepository repo, {
    required List<Bag> bags,
    required List<JourneyItem> items,
    required String initialBagId,
    String? initialCompartmentId,
  }) async {
    var selectedItemId = items.first.id;
    var selectedBagId = initialBagId;
    var selectedCompId = initialCompartmentId;
    final qtyCtrl = TextEditingController(
      text: formatQty(items.first.quantities.availableActiveQty, '').trim(),
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Assign Item to Bag'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedItemId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Item'),
                  items: items
                      .map((it) => DropdownMenuItem(
                            value: it.id,
                            child: Text('${it.name} (${formatQty(it.quantities.availableActiveQty, it.unit)})'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final matched = items.firstWhere((it) => it.id == v);
                    setS(() {
                      selectedItemId = v;
                      qtyCtrl.text = formatQty(matched.quantities.availableActiveQty, '').trim();
                    });
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedBagId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Bag'),
                  items: bags.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setS(() {
                      selectedBagId = v;
                      selectedCompId = null;
                    });
                  },
                ),
                const SizedBox(height: 10),
                StreamBuilder<List<Compartment>>(
                  stream: repo.watchCompartmentsForBag(selectedBagId),
                  builder: (_, compSnap) {
                    final comps = compSnap.data ?? const <Compartment>[];
                    final validCompId = comps.any((c) => c.id == selectedCompId) ? selectedCompId : null;
                    return DropdownButtonFormField<String?>(
                      initialValue: validCompId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Compartment'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('General (No Compartment)')),
                        ...comps.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name))),
                      ],
                      onChanged: (v) => setS(() => selectedCompId = v),
                    );
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Quantity in this bag/compartment'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Assign')),
          ],
        ),
      ),
    );

    if (ok == true) {
      final qty = double.tryParse(qtyCtrl.text.trim()) ?? 1.0;
      await repo.assignItemToBag(
        journeyItemId: selectedItemId,
        bagId: selectedBagId,
        compartmentId: selectedCompId,
        quantity: qty,
      );
    }
  }

  Future<void> _showEditAllocationDialog(
    BuildContext context,
    TravelRepository repo, {
    required ItemAllocation allocation,
    required JourneyItem item,
    required List<Bag> bags,
  }) async {
    var selectedBagId = allocation.bagId;
    var selectedCompId = allocation.compartmentId;
    final qtyCtrl = TextEditingController(text: formatQty(allocation.quantity, '').trim());

    final action = await showDialog<String>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Move / Edit "${item.name}"'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedBagId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Bag'),
                  items: bags.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    setS(() {
                      selectedBagId = v;
                      selectedCompId = null;
                    });
                  },
                ),
                const SizedBox(height: 10),
                StreamBuilder<List<Compartment>>(
                  stream: repo.watchCompartmentsForBag(selectedBagId),
                  builder: (_, compSnap) {
                    final comps = compSnap.data ?? const <Compartment>[];
                    final validCompId = comps.any((c) => c.id == selectedCompId) ? selectedCompId : null;
                    return DropdownButtonFormField<String?>(
                      initialValue: validCompId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Compartment'),
                      items: [
                        const DropdownMenuItem<String?>(value: null, child: Text('General (No Compartment)')),
                        ...comps.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name))),
                      ],
                      onChanged: (v) => setS(() => selectedCompId = v),
                    );
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Quantity (${item.unit})'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'remove'),
              style: TextButton.styleFrom(foregroundColor: AppColors.crimson),
              child: const Text('Remove from Bag'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx, 'cancel'), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, 'save'), child: const Text('Save')),
          ],
        ),
      ),
    );

    if (action == 'remove') {
      await repo.deleteAllocation(allocation.id);
    } else if (action == 'save') {
      final qty = double.tryParse(qtyCtrl.text.trim()) ?? allocation.quantity;
      await repo.updateAllocation(
        allocationId: allocation.id,
        bagId: selectedBagId,
        compartmentId: selectedCompId,
        quantity: qty,
      );
    }
  }

  void _showQrDialog(BuildContext context, Bag bag) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('${bag.name} — Luggage Tag QR'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: QrImageView(
                data: bag.qrToken,
                version: QrVersions.auto,
                size: 180,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Opaque identifier only (${bag.qrToken.substring(0, 14)}...) — private items are never exposed inside the QR payload.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppColors.slate),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        ],
      ),
    );
  }
}

class _CompartmentSection extends StatelessWidget {
  const _CompartmentSection({
    required this.title,
    required this.icon,
    required this.allocs,
    required this.itemMap,
    this.onRename,
    this.onDelete,
    this.onAssignHere,
    required this.onEditAlloc,
    required this.onRemoveAlloc,
  });

  final String title;
  final IconData icon;
  final List<ItemAllocation> allocs;
  final Map<String, JourneyItem> itemMap;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;
  final VoidCallback? onAssignHere;
  final void Function(ItemAllocation alloc, JourneyItem item) onEditAlloc;
  final void Function(ItemAllocation alloc) onRemoveAlloc;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: AppColors.slate),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$title (${allocs.length})',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
              if (onAssignHere != null)
                IconButton(
                  tooltip: 'Add item to $title',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  onPressed: onAssignHere,
                ),
              if (onRename != null)
                IconButton(
                  tooltip: 'Rename compartment',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  onPressed: onRename,
                ),
              if (onDelete != null)
                IconButton(
                  tooltip: 'Delete compartment',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppColors.crimson),
                  onPressed: onDelete,
                ),
            ],
          ),
          if (allocs.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 2, left: 2),
              child: Text('No items assigned here yet.', style: TextStyle(fontSize: 11, color: AppColors.slate)),
            )
          else
            ...allocs.map((a) {
              final item = itemMap[a.journeyItemId];
              if (item == null) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(
                      item.quantities.isOutboundFullyPacked
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 14,
                      color: item.quantities.isOutboundFullyPacked ? AppColors.emerald : AppColors.slate,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(item.name, style: const TextStyle(fontSize: 13)),
                    ),
                    Text(
                      formatQty(a.quantity, item.unit),
                      style: AppTheme.tabularNumberStyle.copyWith(fontSize: 12),
                    ),
                    IconButton(
                      tooltip: 'Edit qty / move compartment',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(Icons.edit_outlined, size: 15),
                      onPressed: () => onEditAlloc(a, item),
                    ),
                    IconButton(
                      tooltip: 'Remove from bag',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      icon: const Icon(Icons.close_rounded, size: 15, color: AppColors.crimson),
                      onPressed: () => onRemoveAlloc(a),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}
