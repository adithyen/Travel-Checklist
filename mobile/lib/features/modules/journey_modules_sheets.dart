import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/domain/inventory_math.dart';
import '../../data/local/database.dart';
import '../../data/repositories/travel_repository.dart';

// ----------------------------------------------------------------------------
// 1. PRE-TRAVEL SHOPPING LIST
// ----------------------------------------------------------------------------
class PreTravelShoppingScreen extends ConsumerWidget {
  const PreTravelShoppingScreen({super.key, required this.journey});
  final Journey journey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pre-Travel Shopping')),
      body: StreamBuilder<List<ShoppingItem>>(
        stream: repo.watchShoppingItems(journey.id),
        builder: (context, snap) {
          final list = snap.data ?? const <ShoppingItem>[];
          if (list.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Add items you need to buy BEFORE departure. Purchased items can be moved into your Packing List without creating duplicates.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.slate),
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: list.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final s = list[idx];
              return Card(
                child: ListTile(
                  leading: Checkbox(
                    value: s.isPurchased,
                    onChanged: s.isPurchased
                        ? null
                        : (_) => _confirmPurchase(context, repo, s),
                  ),
                  title: Text(
                    s.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: s.isPurchased ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: Text(
                    '${formatQty(s.quantity, s.unit)}${s.estimatedPrice != null ? ' · Est ${s.currency} ${s.estimatedPrice!.toStringAsFixed(0)}' : ''}${s.movedToPacking ? ' · Moved to Packing' : ''}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => repo.deleteShoppingItem(s.id),
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addShoppingDialog(context, repo),
        icon: const Icon(Icons.add_shopping_cart_rounded),
        label: const Text('Add To Buy'),
      ),
    );
  }

  Future<void> _confirmPurchase(BuildContext context, TravelRepository repo, ShoppingItem s) async {
    var moveToPacking = true;
    var recordExpense = journey.expenseTrackingEnabled && s.estimatedPrice != null;
    final priceCtrl = TextEditingController(
      text: s.estimatedPrice != null ? s.estimatedPrice!.toStringAsFixed(0) : '',
    );

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: Text('Purchased "${s.name}"?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Move into Packing List'),
                value: moveToPacking,
                onChanged: (v) => setS(() => moveToPacking = v ?? true),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Create trip expense entry'),
                value: recordExpense,
                onChanged: (v) => setS(() => recordExpense = v ?? false),
              ),
              if (recordExpense)
                TextField(
                  controller: priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Actual price (${s.currency})'),
                ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Confirm')),
          ],
        ),
      ),
    );

    if (ok == true) {
      await repo.markShoppingPurchasedAndMoveToPacking(
        shoppingItemId: s.id,
        moveToPacking: moveToPacking,
        createExpense: recordExpense,
        actualPrice: double.tryParse(priceCtrl.text.trim()),
      );
    }
  }

  Future<void> _addShoppingDialog(BuildContext context, TravelRepository repo) async {
    final nameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Add Pre-Travel Purchase'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'Item name *')),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: qtyCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Qty'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: priceCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: 'Est (${journey.currency})'),
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Add')),
        ],
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await repo.addShoppingItem(
        journeyId: journey.id,
        name: nameCtrl.text,
        quantity: double.tryParse(qtyCtrl.text.trim()) ?? 1.0,
        estimatedPrice: double.tryParse(priceCtrl.text.trim()),
        currency: journey.currency,
      );
    }
  }
}

// ----------------------------------------------------------------------------
// 2. PRE-DEPARTURE & POST-TRAVEL TASKS
// ----------------------------------------------------------------------------
class JourneyTasksScreen extends ConsumerWidget {
  const JourneyTasksScreen({super.key, required this.journeyId});
  final String journeyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Travel Tasks')),
      body: StreamBuilder<List<JourneyTask>>(
        stream: repo.watchTasks(journeyId),
        builder: (context, snap) {
          final tasks = snap.data ?? const <JourneyTask>[];
          if (tasks.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Keep non-inventory tasks here (e.g., Lock doors, Download offline maps, Charge power bank, Unpack luggage).',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.slate),
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: tasks.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final t = tasks[idx];
              return Card(
                child: CheckboxListTile(
                  value: t.isCompleted,
                  title: Text(
                    t.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: t.isCompleted ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: Text(t.phase.replaceAll('_', ' ')),
                  onChanged: (_) => repo.toggleTask(t.id),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addTaskDialog(context, repo),
        icon: const Icon(Icons.add_task_rounded),
        label: const Text('Add Task'),
      ),
    );
  }

  Future<void> _addTaskDialog(BuildContext context, TravelRepository repo) async {
    final titleCtrl = TextEditingController();
    var phase = 'pre_departure';

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Travel Task'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'Task *')),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: phase,
                decoration: const InputDecoration(labelText: 'Phase'),
                items: const [
                  DropdownMenuItem(value: 'pre_departure', child: Text('Pre-departure')),
                  DropdownMenuItem(value: 'during_trip', child: Text('During trip')),
                  DropdownMenuItem(value: 'post_travel', child: Text('Post-travel')),
                ],
                onChanged: (v) => setS(() => phase = v ?? 'pre_departure'),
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

    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await repo.addTask(journeyId: journeyId, title: titleCtrl.text, phase: phase);
    }
  }
}

// ----------------------------------------------------------------------------
// 3. OPTIONAL EXPENSE MANAGEMENT
// ----------------------------------------------------------------------------
class JourneyExpensesScreen extends ConsumerWidget {
  const JourneyExpensesScreen({super.key, required this.journey});
  final Journey journey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Trip Expenses')),
      body: StreamBuilder<List<Expense>>(
        stream: repo.watchExpenses(journey.id),
        builder: (context, snap) {
          final expenses = snap.data ?? const <Expense>[];
          final total = expenses.fold(0.0, (s, e) => s + e.amount);
          final remaining = journey.budgetAmount != null ? journey.budgetAmount! - total : null;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Total Recorded', style: TextStyle(color: AppColors.slate, fontSize: 12)),
                      const SizedBox(height: 4),
                      Text(
                        '${journey.currency} ${total.toStringAsFixed(2)}',
                        style: AppTheme.tabularNumberStyle.copyWith(fontSize: 24),
                      ),
                      if (remaining != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Budget remaining: ${journey.currency} ${remaining.toStringAsFixed(2)}',
                          style: TextStyle(
                            color: remaining < 0 ? AppColors.crimson : AppColors.emerald,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (expenses.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No expenses recorded yet.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.slate)),
                )
              else
                ...expenses.map((e) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Card(
                        child: ListTile(
                          title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            '${e.category} · ${e.phase.replaceAll('_', ' ')} · ${DateFormat('d MMM').format(e.spentAt.toLocal())}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('${e.currency} ${e.amount.toStringAsFixed(0)}', style: AppTheme.tabularNumberStyle),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () => repo.deleteExpense(e.id),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addExpenseDialog(context, repo),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add Expense'),
      ),
    );
  }

  Future<void> _addExpenseDialog(BuildContext context, TravelRepository repo) async {
    final titleCtrl = TextEditingController();
    final amtCtrl = TextEditingController();
    var category = 'Shopping';

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Record Expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: titleCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'Title *')),
              const SizedBox(height: 10),
              TextField(
                controller: amtCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Amount (${journey.currency}) *'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: const [
                  DropdownMenuItem(value: 'Shopping', child: Text('Shopping')),
                  DropdownMenuItem(value: 'Food & Drinks', child: Text('Food & Drinks')),
                  DropdownMenuItem(value: 'Transport', child: Text('Transport')),
                  DropdownMenuItem(value: 'Accommodation', child: Text('Accommodation')),
                  DropdownMenuItem(value: 'Tickets', child: Text('Tickets')),
                  DropdownMenuItem(value: 'Other', child: Text('Other')),
                ],
                onChanged: (v) => setS(() => category = v ?? 'Shopping'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );

    final amt = double.tryParse(amtCtrl.text.trim());
    if (ok == true && titleCtrl.text.trim().isNotEmpty && amt != null && amt > 0) {
      await repo.addExpense(
        journeyId: journey.id,
        title: titleCtrl.text,
        amount: amt,
        category: category,
        currency: journey.currency,
      );
    }
  }
}

// ----------------------------------------------------------------------------
// 4. TRAVEL DOCUMENTS & BORROWED/LENT OVERVIEW
// ----------------------------------------------------------------------------
class JourneyDocumentsScreen extends ConsumerWidget {
  const JourneyDocumentsScreen({super.key, required this.journeyId});
  final String journeyId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Documents & Obligations')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
        children: [
          Text('Borrowed & Lent Obligations', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          StreamBuilder<List<BorrowRecord>>(
            stream: repo.watchBorrowRecords(journeyId),
            builder: (context, snap) {
              final recs = snap.data ?? const <BorrowRecord>[];
              if (recs.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('No borrowed or lent items recorded.', style: TextStyle(color: AppColors.slate)),
                  ),
                );
              }
              return Column(
                children: recs.map((r) {
                  final isLent = r.direction == 'lent_to_other';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: Icon(
                          r.isSettled ? Icons.check_circle_rounded : Icons.swap_horiz_rounded,
                          color: r.isSettled ? AppColors.emerald : AppColors.amber,
                        ),
                        title: Text('${isLent ? 'Lent to' : 'Borrowed from'} ${r.personName}'),
                        subtitle: Text('Qty: ${formatQty(r.quantity)}${r.isSettled ? ' · Settled' : ' · Unresolved'}'),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 18),
          Text('Travel Documents (Offline)', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          StreamBuilder<List<Document>>(
            stream: repo.watchDocuments(journeyId),
            builder: (context, snap) {
              final docs = snap.data ?? const <Document>[];
              if (docs.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text('Attach tickets, booking confirmations, permission letters, or IDs locally.', style: TextStyle(color: AppColors.slate)),
                  ),
                );
              }
              return Column(
                children: docs.map((d) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        leading: Icon(d.isSensitive ? Icons.lock_outline_rounded : Icons.description_outlined),
                        title: Text(d.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${d.docCategory}${d.referenceCode != null && d.referenceCode!.isNotEmpty ? ' · Ref: ${d.referenceCode}' : ''}'),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => repo.deleteDocument(d.id),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addDocDialog(context, repo),
        icon: const Icon(Icons.note_add_outlined),
        label: const Text('Add Document'),
      ),
    );
  }

  Future<void> _addDocDialog(BuildContext context, TravelRepository repo) async {
    final titleCtrl = TextEditingController();
    final refCtrl = TextEditingController();
    var category = 'Ticket';
    var sensitive = false;
    String? filePath;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Travel Document'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: titleCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'Document title *')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: category,
                  decoration: const InputDecoration(labelText: 'Category'),
                  items: const [
                    DropdownMenuItem(value: 'Ticket', child: Text('Ticket')),
                    DropdownMenuItem(value: 'Hotel Booking', child: Text('Hotel Booking')),
                    DropdownMenuItem(value: 'Permission Letter', child: Text('Permission Letter')),
                    DropdownMenuItem(value: 'ID / Passport', child: Text('ID / Passport')),
                    DropdownMenuItem(value: 'Insurance', child: Text('Insurance')),
                    DropdownMenuItem(value: 'Receipt', child: Text('Receipt')),
                  ],
                  onChanged: (v) => setS(() => category = v ?? 'Ticket'),
                ),
                const SizedBox(height: 10),
                TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'PNR / Reference code (optional)')),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg']);
                    if (picked != null && picked.files.single.path != null) {
                      setS(() => filePath = picked.files.single.path);
                    }
                  },
                  icon: const Icon(Icons.attach_file_rounded),
                  label: Text(filePath == null ? 'Attach PDF / Image (optional)' : 'Attached'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Mark sensitive (local only)'),
                  value: sensitive,
                  onChanged: (v) => setS(() => sensitive = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );

    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await repo.addDocument(
        journeyId: journeyId,
        title: titleCtrl.text,
        docCategory: category,
        filePath: filePath,
        referenceCode: refCtrl.text,
        isSensitive: sensitive,
      );
    }
  }
}

// ----------------------------------------------------------------------------
// 5. JOURNEY OVERVIEW & POST-TRIP REPORT
// ----------------------------------------------------------------------------
class JourneyReportScreen extends ConsumerWidget {
  const JourneyReportScreen({super.key, required this.journey});
  final Journey journey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: Text('${journey.name} — Report')),
      body: FutureBuilder<JourneyReportSummary>(
        future: repo.buildJourneyReport(journey.id),
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator());
          final r = snap.data!;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Inventory Summary', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 12),
                      _ReportRow('Planned from home', '${r.plannedEntries} items (${formatQty(r.plannedUnits)} units)'),
                      _ReportRow('Confirmed taken from home', '${formatQty(r.packedOutboundUnits)} units'),
                      _ReportRow('Acquired on the go', '${formatQty(r.acquiredUnits)} units'),
                      _ReportRow('Consumed during trip', '${formatQty(r.consumedUnits)} units'),
                      _ReportRow('Discarded / thrown to waste', '${formatQty(r.discardedUnits)} units'),
                      _ReportRow('Gifted away', '${formatQty(r.giftedUnits)} units'),
                      _ReportRow('Currently lost', '${formatQty(r.lostUnits)} units'),
                      _ReportRow('Lost & recovered events', '${r.recoveredEvents}'),
                      _ReportRow('Damaged', '${formatQty(r.damagedUnits)} units'),
                      _ReportRow('Borrowed returned to owner', '${formatQty(r.returnedToOwnerUnits)} units'),
                      _ReportRow('Verified safely home', '${formatQty(r.verifiedHomeUnits)} units'),
                      _ReportRow('Not brought back / unverified', '${formatQty(r.notBroughtBackUnits)} units'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Checkpoints & Expenses', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 12),
                      _ReportRow('Checkpoints completed', '${r.completedCheckpoints} / ${r.totalCheckpoints}'),
                      _ReportRow('Pre-travel purchases', '${journey.currency} ${r.preTravelExpenses.toStringAsFixed(2)}'),
                      _ReportRow('During-travel expenses', '${journey.currency} ${r.duringTravelExpenses.toStringAsFixed(2)}'),
                      _ReportRow('Total recorded expenses', '${journey.currency} ${r.totalExpenses.toStringAsFixed(2)}'),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow(this.label, this.value);
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: AppColors.slate))),
          Text(value, style: AppTheme.tabularNumberStyle),
        ],
      ),
    );
  }
}
