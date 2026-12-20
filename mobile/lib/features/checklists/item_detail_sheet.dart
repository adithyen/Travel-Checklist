import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../core/domain/inventory_math.dart';
import '../../data/local/database.dart';

class ItemDetailSheet extends ConsumerStatefulWidget {
  const ItemDetailSheet({super.key, required this.item});

  final JourneyItem item;

  @override
  ConsumerState<ItemDetailSheet> createState() => _ItemDetailSheetState();
}

class _ItemDetailSheetState extends ConsumerState<ItemDetailSheet> {
  late TextEditingController _nameCtrl;
  late TextEditingController _qtyCtrl;
  late TextEditingController _weightCtrl;
  late TextEditingController _notesCtrl;

  late String _categoryId;
  late String _unit;
  late String _itemType;
  late String _priority;
  late String _returnRequirement;
  late bool _isLastMinute;

  @override
  void initState() {
    super.initState();
    final i = widget.item;
    _nameCtrl = TextEditingController(text: i.name);
    _qtyCtrl = TextEditingController(
      text: i.plannedQty > 0 ? formatQty(i.plannedQty) : formatQty(i.acquiredQty),
    );
    _weightCtrl = TextEditingController(
      text: i.unitWeightGrams != null ? formatQty(i.unitWeightGrams!) : '',
    );
    _notesCtrl = TextEditingController(text: i.notes ?? '');
    _categoryId = i.categoryId ?? 'cat_misc';
    _unit = i.unit;
    _itemType = i.itemType;
    _priority = i.priority;
    _returnRequirement = i.returnRequirement;
    _isLastMinute = i.isLastMinute;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _qtyCtrl.dispose();
    _weightCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(travelRepositoryProvider);
    final categories = ref.watch(categoriesStreamProvider).valueOrNull ?? const <Category>[];

    return StreamBuilder<List<JourneyItem>>(
      stream: repo.watchJourneyItems(widget.item.journeyId),
      builder: (context, snap) {
        final item = snap.data?.where((x) => x.id == widget.item.id).firstOrNull ?? widget.item;
        final q = item.quantities;

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          minChildSize: 0.5,
          maxChildSize: 0.96,
          builder: (context, scrollCtrl) {
            return ListView(
              controller: scrollCtrl,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.slate.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.name,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Chip(label: Text(q.lifecycleStatusLabel)),
                  ],
                ),
                const SizedBox(height: 8),

                // Inventory Math Summary Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Wrap(
                      spacing: 16,
                      runSpacing: 10,
                      children: [
                        _StatCell('Planned', formatQty(item.plannedQty, item.unit)),
                        _StatCell('Packed Out', formatQty(item.packedOutboundQty, item.unit)),
                        _StatCell('Acquired', formatQty(item.acquiredQty, item.unit)),
                        _StatCell('Consumed', formatQty(item.consumedQty, item.unit)),
                        _StatCell('Discarded', formatQty(item.discardedQty, item.unit)),
                        _StatCell('Lost', formatQty(item.lostQty, item.unit)),
                        _StatCell('Active Left', formatQty(q.availableActiveQty, item.unit)),
                        _StatCell('Return Qty', formatQty(q.returnChecklistQty, item.unit)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // Lifecycle Actions (Consume / Discard / Gift / Lend / Lost / Recover / Acquire More)
                Text(
                  'Inventory Lifecycle Actions',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (q.inHandQty > 0) ...[
                      _ActionChip(
                        icon: Icons.restaurant_rounded,
                        label: 'Consume',
                        color: AppColors.amber,
                        onTap: () => _promptDisposition(context, repo, item, 'consumed', 'Consume Quantity', q.inHandQty),
                      ),
                      _ActionChip(
                        icon: Icons.delete_sweep_outlined,
                        label: 'Discard / Waste',
                        color: AppColors.slate,
                        onTap: () => _promptDisposition(context, repo, item, 'discarded', 'Discard / Throw to Waste', q.inHandQty),
                      ),
                      _ActionChip(
                        icon: Icons.card_giftcard_rounded,
                        label: 'Gift Away',
                        color: const Color(0xFF8B5CF6),
                        onTap: () => _promptDisposition(context, repo, item, 'gifted', 'Gift to Someone', q.inHandQty),
                      ),
                      _ActionChip(
                        icon: Icons.handshake_outlined,
                        label: 'Lend Out',
                        color: AppColors.cyan,
                        onTap: () => _promptDisposition(context, repo, item, 'lent', 'Lend to Companion', q.inHandQty, askPerson: true),
                      ),
                      _ActionChip(
                        icon: Icons.report_gmailerrorred_rounded,
                        label: 'Mark Lost',
                        color: AppColors.crimson,
                        onTap: () => _promptDisposition(context, repo, item, 'lost', 'Mark Missing / Lost', q.inHandQty),
                      ),
                      _ActionChip(
                        icon: Icons.logout_rounded,
                        label: 'Leave Behind',
                        color: AppColors.slate,
                        onTap: () => _promptDisposition(context, repo, item, 'left_behind', 'Intentionally Leave Behind', q.inHandQty),
                      ),
                      if (item.source == 'borrowed')
                        _ActionChip(
                          icon: Icons.assignment_turned_in_outlined,
                          label: 'Return to Owner',
                          color: AppColors.emerald,
                          onTap: () => _promptDisposition(context, repo, item, 'returned_to_owner', 'Return Borrowed Item', q.inHandQty),
                        ),
                    ],
                    if (q.lostQty > 0)
                      _ActionChip(
                        icon: Icons.find_in_page_rounded,
                        label: 'Recover Lost (${formatQty(q.lostQty)})',
                        color: AppColors.emerald,
                        onTap: () => _promptDisposition(context, repo, item, 'recovered', 'Recover Lost Item', q.lostQty),
                      ),
                    if (q.lentQty > 0)
                      _ActionChip(
                        icon: Icons.keyboard_return_rounded,
                        label: 'Get Back Lent (${formatQty(q.lentQty)})',
                        color: AppColors.emerald,
                        onTap: () => _promptDisposition(context, repo, item, 'recovered_from_borrower', 'Recover Lent Item', q.lentQty),
                      ),
                    _ActionChip(
                      icon: Icons.add_shopping_cart_rounded,
                      label: 'Acquired More',
                      color: AppColors.cyan,
                      onTap: () => _promptAcquireMore(context, repo, item),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Multi-bag allocation section
                _BagAllocationSection(journeyId: item.journeyId, item: item),
                const SizedBox(height: 18),

                // Editable Item Properties
                Text(
                  'Item Details',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Item name'),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _qtyCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Planned qty'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: AppConstants.units.contains(_unit) ? _unit : 'pieces',
                        decoration: const InputDecoration(labelText: 'Unit'),
                        items: AppConstants.units
                            .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                            .toList(),
                        onChanged: (v) => setState(() => _unit = v ?? 'pieces'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (categories.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: categories.any((c) => c.id == _categoryId) ? _categoryId : categories.first.id,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories
                        .map((c) => DropdownMenuItem(value: c.id, child: Text(c.name)))
                        .toList(),
                    onChanged: (v) => setState(() => _categoryId = v ?? _categoryId),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _priority,
                        decoration: const InputDecoration(labelText: 'Priority'),
                        items: const [
                          DropdownMenuItem(value: 'essential', child: Text('Essential')),
                          DropdownMenuItem(value: 'normal', child: Text('Normal')),
                          DropdownMenuItem(value: 'optional', child: Text('Optional')),
                        ],
                        onChanged: (v) => setState(() => _priority = v ?? 'normal'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _itemType,
                        decoration: const InputDecoration(labelText: 'Item type'),
                        items: const [
                          DropdownMenuItem(value: 'reusable', child: Text('Reusable')),
                          DropdownMenuItem(value: 'consumable', child: Text('Consumable')),
                          DropdownMenuItem(value: 'disposable', child: Text('Disposable')),
                          DropdownMenuItem(value: 'custom', child: Text('Custom')),
                        ],
                        onChanged: (v) => setState(() => _itemType = v ?? 'reusable'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _returnRequirement,
                        decoration: const InputDecoration(labelText: 'Return requirement'),
                        items: const [
                          DropdownMenuItem(value: 'must_return', child: Text('Must return')),
                          DropdownMenuItem(value: 'optional', child: Text('Optional')),
                          DropdownMenuItem(value: 'not_required', child: Text('Not required')),
                        ],
                        onChanged: (v) => setState(() => _returnRequirement = v ?? 'must_return'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _weightCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Weight (g / unit)'),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Last-minute packing item'),
                  value: _isLastMinute,
                  onChanged: (v) => setState(() => _isLastMinute = v),
                ),
                TextField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Notes'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          await repo.saveJourneyItemToLibrary(item);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Saved to Master Item Library')),
                            );
                          }
                        },
                        icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                        label: const Text('Save to Library'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () async {
                          final parsedQty = double.tryParse(_qtyCtrl.text.trim()) ?? item.plannedQty;
                          await repo.updateJourneyItem(
                            item.copyWith(
                              name: _nameCtrl.text.trim().isEmpty ? item.name : _nameCtrl.text.trim(),
                              categoryId: Value(_categoryId),
                              unit: _unit,
                              itemType: _itemType,
                              priority: _priority,
                              returnRequirement: _returnRequirement,
                              isLastMinute: _isLastMinute,
                              plannedQty: item.source == 'home' ? parsedQty : item.plannedQty,
                              unitWeightGrams: Value(double.tryParse(_weightCtrl.text.trim())),
                              notes: Value(_notesCtrl.text.trim()),
                            ),
                          );
                          if (context.mounted) Navigator.pop(context);
                        },
                        child: const Text('Save Changes'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Audit Trail
                Text(
                  'Activity Audit Trail',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                StreamBuilder<List<InventoryEvent>>(
                  stream: repo.watchItemEvents(item.id),
                  builder: (context, evSnap) {
                    final events = evSnap.data ?? const <InventoryEvent>[];
                    if (events.isEmpty) {
                      return const Text('No events recorded yet.', style: TextStyle(color: AppColors.slate));
                    }
                    return Column(
                      children: events.map((ev) {
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            ev.isReversed ? Icons.undo_rounded : Icons.history_rounded,
                            size: 18,
                            color: ev.isReversed ? AppColors.slate : AppColors.cyan,
                          ),
                          title: Text(
                            ev.note ?? ev.eventType,
                            style: TextStyle(
                              decoration: ev.isReversed ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          subtitle: Text(DateFormat('d MMM, HH:mm').format(ev.occurredAt.toLocal())),
                          trailing: (!ev.isReversed && ev.beforeSnapshotJson != null)
                              ? TextButton(
                                  onPressed: () => repo.undoEvent(ev.id),
                                  child: const Text('Undo'),
                                )
                              : null,
                        );
                      }).toList(),
                    );
                  },
                ),
                const Divider(height: 24),
                TextButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('Permanently delete item?'),
                        content: const Text(
                          'This removes the item from all checklists and reports. Use Consume or Discard if you only want to remove it from active return tracking.',
                        ),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: AppColors.crimson),
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Delete'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      await repo.permanentlyDeleteItem(item.id);
                      if (context.mounted) Navigator.pop(context);
                    }
                  },
                  icon: const Icon(Icons.delete_forever_rounded, color: AppColors.crimson),
                  label: const Text('Permanently Delete Item', style: TextStyle(color: AppColors.crimson)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _promptDisposition(
    BuildContext context,
    dynamic repo,
    JourneyItem item,
    String action,
    String title,
    double maxQty, {
    bool askPerson = false,
  }) async {
    final qtyCtrl = TextEditingController(text: formatQty(maxQty));
    final personCtrl = TextEditingController();
    final noteCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: qtyCtrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Quantity (max ${formatQty(maxQty, item.unit)})',
              ),
            ),
            if (askPerson) ...[
              const SizedBox(height: 10),
              TextField(
                controller: personCtrl,
                decoration: const InputDecoration(labelText: 'Companion / Person name'),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: noteCtrl,
              decoration: const InputDecoration(labelText: 'Optional reason / note'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirm')),
        ],
      ),
    );

    if (confirmed != true) return;
    final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0.0;
    try {
      final eventId = await repo.applyDisposition(
        journeyItemId: item.id,
        action: action,
        delta: qty,
        personName: personCtrl.text,
        note: noteCtrl.text.trim().isEmpty ? null : noteCtrl.text.trim(),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$title (${formatQty(qty, item.unit)}) recorded'),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () => repo.undoEvent(eventId),
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: AppColors.crimson),
        );
      }
    }
  }

  Future<void> _promptAcquireMore(BuildContext context, dynamic repo, JourneyItem item) async {
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();
    var addExpense = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Acquired More: ${item.name}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: qtyCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Additional quantity (${item.unit})'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: priceCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Price (optional)'),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Record as trip expense'),
                value: addExpense,
                onChanged: (v) => setS(() => addExpense = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
          ],
        ),
      ),
    );
    if (ok == true) {
      final qty = double.tryParse(qtyCtrl.text.trim()) ?? 0;
      if (qty > 0) {
        await repo.acquireMoreOnExistingItem(
          journeyItemId: item.id,
          additionalQty: qty,
          purchasePrice: double.tryParse(priceCtrl.text.trim()),
          recordExpense: addExpense,
        );
      }
    }
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.slate)),
        Text(value, style: AppTheme.tabularNumberStyle.copyWith(fontSize: 13)),
      ],
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      avatar: Icon(icon, size: 16, color: color),
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      onPressed: onTap,
    );
  }
}

class _BagAllocationSection extends ConsumerWidget {
  const _BagAllocationSection({required this.journeyId, required this.item});
  final String journeyId;
  final JourneyItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);
    return StreamBuilder<List<Bag>>(
      stream: repo.watchBags(journeyId),
      builder: (context, bagSnap) {
        final bags = bagSnap.data ?? const <Bag>[];
        return StreamBuilder<List<ItemAllocation>>(
          stream: repo.watchJourneyAllocations(journeyId),
          builder: (context, allocSnap) {
            final allocs = (allocSnap.data ?? const <ItemAllocation>[])
                .where((a) => a.journeyItemId == item.id)
                .toList();
            final bagMap = {for (final b in bags) b.id: b};

            return Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.luggage_outlined, size: 18),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text('Luggage Assignment', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        if (bags.isNotEmpty)
                          TextButton(
                            onPressed: () => _openSplitDialog(context, repo, bags, allocs),
                            child: const Text('Split / Assign'),
                          ),
                      ],
                    ),
                    if (bags.isEmpty)
                      const Text(
                        'Create a bag in the Bags tab to assign or split item quantities.',
                        style: TextStyle(fontSize: 12, color: AppColors.slate),
                      )
                    else if (allocs.isEmpty)
                      const Text(
                        'Unassigned — tap Split / Assign to place into bags.',
                        style: TextStyle(fontSize: 12, color: AppColors.slate),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: allocs.map((a) {
                          final bagName = bagMap[a.bagId]?.name ?? 'Bag';
                          return Chip(
                            label: Text('$bagName · ${formatQty(a.quantity, item.unit)}'),
                          );
                        }).toList(),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openSplitDialog(
    BuildContext context,
    dynamic repo,
    List<Bag> bags,
    List<ItemAllocation> existing,
  ) async {
    final qtyMap = <String, TextEditingController>{};
    for (final b in bags) {
      final found = existing.where((e) => e.bagId == b.id).firstOrNull;
      qtyMap[b.id] = TextEditingController(
        text: found != null ? formatQty(found.quantity) : '0',
      );
    }

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Assign "${item.name}" Across Bags'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: bags.map((b) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(child: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                      SizedBox(
                        width: 90,
                        child: TextField(
                          controller: qtyMap[b.id],
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: InputDecoration(suffixText: item.unit),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
        ],
      ),
    );

    if (ok == true) {
      final splits = <({String bagId, String? compartmentId, double quantity})>[];
      for (final b in bags) {
        final q = double.tryParse(qtyMap[b.id]!.text.trim()) ?? 0;
        if (q > 0) {
          splits.add((bagId: b.id, compartmentId: null, quantity: q));
        }
      }
      await repo.setItemAllocations(journeyItemId: item.id, splits: splits);
    }
  }
}
