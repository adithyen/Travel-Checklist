import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../core/domain/inventory_math.dart';
import '../../data/local/database.dart';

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
                              'Add suitcases, backpacks, or pouches to split items and track estimated weight.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.slate),
                            ),
                            const SizedBox(height: 16),
                            FilledButton.icon(
                              onPressed: () => _showAddBagDialog(context, repo),
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Add Bag'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final itemMap = {for (final i in items) i.id: i};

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
                                    tooltip: 'Bag QR Code',
                                    icon: const Icon(Icons.qr_code_2_rounded),
                                    onPressed: () => _showQrDialog(context, bag, bagAllocs, itemMap),
                                  ),
                                  PopupMenuButton<String>(
                                    initialValue: bag.status,
                                    onSelected: (st) => repo.updateBagStatus(bag.id, st),
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(value: 'ok', child: Text('Status: OK')),
                                      PopupMenuItem(value: 'checked', child: Text('Status: Checked In')),
                                      PopupMenuItem(value: 'missing', child: Text('Status: Missing')),
                                      PopupMenuItem(value: 'damaged', child: Text('Status: Damaged')),
                                    ],
                                    child: Chip(label: Text(bag.status.toUpperCase(), style: const TextStyle(fontSize: 11))),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Text(
                                    'Est. weight: ${totalKg.toStringAsFixed(2)} kg${maxKg != null ? ' / ${maxKg.toStringAsFixed(1)} kg' : ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: s.exceedsLimit ? AppColors.crimson : AppColors.slate,
                                    ),
                                  ),
                                  if (s.unknownWeightItemCount > 0) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      '(${s.unknownWeightItemCount} item(s) weight unknown)',
                                      style: const TextStyle(fontSize: 11, color: AppColors.amber),
                                    ),
                                  ],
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
                                  return Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [
                                      ...comps.map((c) => Chip(label: Text(c.name, style: const TextStyle(fontSize: 11)))),
                                      ActionChip(
                                        avatar: const Icon(Icons.add, size: 14),
                                        label: const Text('Compartment', style: TextStyle(fontSize: 11)),
                                        onPressed: () => _addCompartmentDialog(context, repo, bag.id),
                                      ),
                                    ],
                                  );
                                },
                              ),
                              if (bagAllocs.isNotEmpty) ...[
                                const Divider(height: 18),
                                Text(
                                  'Contents (${bagAllocs.length} entries)',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                ...bagAllocs.map((a) {
                                  final item = itemMap[a.journeyItemId];
                                  if (item == null) return const SizedBox.shrink();
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 2),
                                    child: Row(
                                      children: [
                                        Icon(
                                          item.quantities.isOutboundFullyPacked
                                              ? Icons.check_circle_rounded
                                              : Icons.radio_button_unchecked_rounded,
                                          size: 15,
                                          color: item.quantities.isOutboundFullyPacked
                                              ? AppColors.emerald
                                              : AppColors.slate,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(child: Text(item.name, style: const TextStyle(fontSize: 13))),
                                        Text(
                                          formatQty(a.quantity, item.unit),
                                          style: AppTheme.tabularNumberStyle.copyWith(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                              ],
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
        onPressed: () => _showAddBagDialog(context, repo),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Bag'),
      ),
    );
  }

  Future<void> _showAddBagDialog(BuildContext context, dynamic repo) async {
    final nameCtrl = TextEditingController();
    final emptyCtrl = TextEditingController();
    final maxCtrl = TextEditingController();
    final compCtrl = TextEditingController();
    var bagType = AppConstants.bagTypes.first;
    var isCabin = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Bag / Container'),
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
                const SizedBox(height: 10),
                TextField(
                  controller: compCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Compartments (comma separated)',
                    hintText: 'Main, Front Pocket, Laptop Sleeve',
                  ),
                ),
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
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add Bag')),
          ],
        ),
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final emptyKg = double.tryParse(emptyCtrl.text.trim());
      final maxKg = double.tryParse(maxCtrl.text.trim());
      await repo.createBag(
        journeyId: journeyId,
        name: nameCtrl.text,
        bagType: bagType,
        emptyWeightGrams: emptyKg != null ? emptyKg * 1000 : null,
        maxWeightGrams: maxKg != null ? maxKg * 1000 : null,
        isCabin: isCabin,
        initialCompartments: compCtrl.text.split(','),
      );
    }
  }

  Future<void> _addCompartmentDialog(BuildContext context, dynamic repo, String bagId) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Add Compartment'),
        content: TextField(controller: ctrl, autofocus: true, decoration: const InputDecoration(labelText: 'Name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add')),
        ],
      ),
    );
    if (ok == true && ctrl.text.trim().isNotEmpty) {
      await repo.addCompartment(bagId: bagId, name: ctrl.text);
    }
  }

  void _showQrDialog(
    BuildContext context,
    Bag bag,
    List<ItemAllocation> allocs,
    Map<String, JourneyItem> itemMap,
  ) {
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
