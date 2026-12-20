import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../data/local/database.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final remindersAsync = ref.watch(allRemindersStreamProvider);
    final journeys = ref.watch(journeysStreamProvider).valueOrNull ?? const <Journey>[];
    final journeyNames = {for (final j in journeys) j.id: j.name};
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders & Alerts')),
      body: remindersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (reminders) {
          final active = reminders.where((r) => !r.isDismissed).toList();
          if (active.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No active reminders. Schedule offline reminders for packing deadlines, last-minute items, hotel checkouts, or returning borrowed items.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.slate),
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
            itemCount: active.length,
            separatorBuilder: (context, index) => const SizedBox(height: 8),
            itemBuilder: (context, idx) {
              final r = active[idx];
              return Card(
                child: ListTile(
                  leading: const Icon(Icons.notifications_active_outlined, color: AppColors.cyan),
                  title: Text(r.title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    '${journeyNames[r.journeyId] ?? 'Journey'} · ${DateFormat('d MMM, HH:mm').format(r.remindAt.toLocal())}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'snooze_1h') {
                        await repo.snoozeReminder(r.id, const Duration(hours: 1));
                      } else if (v == 'dismiss') {
                        await repo.dismissReminder(r.id);
                        await ref.read(notificationServiceProvider).cancelReminder(r.notificationId);
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'snooze_1h', child: Text('Snooze 1 hour')),
                      PopupMenuItem(value: 'dismiss', child: Text('Dismiss')),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createReminderDialog(context, ref, journeys),
        icon: const Icon(Icons.add_alarm_rounded),
        label: const Text('Add Reminder'),
      ),
    );
  }

  Future<void> _createReminderDialog(
    BuildContext context,
    WidgetRef ref,
    List<Journey> journeys,
  ) async {
    if (journeys.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create a journey first')));
      return;
    }

    final titleCtrl = TextEditingController();
    var journeyId = journeys.first.id;
    var type = 'last_minute';
    var remindAt = DateTime.now().add(const Duration(hours: 2));

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('New Travel Reminder'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: journeyId,
                  decoration: const InputDecoration(labelText: 'Journey'),
                  items: journeys.map((j) => DropdownMenuItem(value: j.id, child: Text(j.name))).toList(),
                  onChanged: (v) => setS(() => journeyId = v ?? journeyId),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Reminder title *',
                    hintText: 'e.g., Pack charger & wallet before leaving',
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: type,
                  decoration: const InputDecoration(labelText: 'Type'),
                  items: const [
                    DropdownMenuItem(value: 'pre_departure', child: Text('Pre-departure')),
                    DropdownMenuItem(value: 'last_minute', child: Text('Last-minute packing')),
                    DropdownMenuItem(value: 'checkout', child: Text('Hotel checkout / Checkpoint')),
                    DropdownMenuItem(value: 'return_packing', child: Text('Return packing')),
                    DropdownMenuItem(value: 'borrowed_return', child: Text('Return borrowed item')),
                    DropdownMenuItem(value: 'post_travel', child: Text('Post-travel')),
                  ],
                  onChanged: (v) => setS(() => type = v ?? 'last_minute'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: remindAt,
                      firstDate: DateTime.now(),
                      lastDate: DateTime(2035),
                    );
                    if (d == null || !ctx.mounted) return;
                    final t = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(remindAt),
                    );
                    if (t != null) {
                      setS(() => remindAt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
                    }
                  },
                  icon: const Icon(Icons.access_time_rounded),
                  label: Text(DateFormat('d MMM, HH:mm').format(remindAt)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Schedule')),
          ],
        ),
      ),
    );

    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      final rem = await ref.read(travelRepositoryProvider).createReminder(
            journeyId: journeyId,
            title: titleCtrl.text,
            reminderType: type,
            remindAt: remindAt,
          );
      await ref.read(notificationServiceProvider).scheduleReminder(
            id: rem.notificationId,
            title: rem.title,
            body: 'Travel Checklist Reminder',
            scheduledAt: remindAt,
          );
    }
  }
}
