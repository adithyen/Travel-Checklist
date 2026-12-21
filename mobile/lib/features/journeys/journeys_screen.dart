import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../data/local/database.dart';
import '../checklists/journey_detail_screen.dart';

class JourneysScreen extends ConsumerStatefulWidget {
  const JourneysScreen({super.key});

  @override
  ConsumerState<JourneysScreen> createState() => _JourneysScreenState();
}

class _JourneysScreenState extends ConsumerState<JourneysScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final journeysAsync = ref.watch(journeysStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Image.asset('assets/repack_logo.png', width: 34, height: 34),
            const SizedBox(width: 10),
            const Text('Repack'),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(98),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search trips, types, notes...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                  ),
                ),
              ),
              TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: 'Upcoming'),
                  Tab(text: 'Ongoing'),
                  Tab(text: 'Previous'),
                ],
              ),
            ],
          ),
        ),
      ),
      body: journeysAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error loading journeys: $err')),
        data: (journeys) {
          final filtered = _query.isEmpty
              ? journeys
              : journeys.where((j) {
                  final text = '${j.name} ${j.tripType} ${j.customTripType ?? ''} ${j.description ?? ''} ${j.notes ?? ''}'.toLowerCase();
                  return text.contains(_query);
                }).toList();

          final upcoming = filtered
              .where((j) => j.status == 'planning' || j.status == 'upcoming')
              .toList();
          final ongoing = filtered.where((j) => j.status == 'ongoing').toList();
          final previous = filtered
              .where((j) =>
                  j.status == 'completed' ||
                  j.status == 'cancelled' ||
                  j.status == 'archived')
              .toList();

          return TabBarView(
            controller: _tabController,
            children: [
              _JourneyListTab(
                journeys: upcoming,
                emptyTitle: 'No upcoming trips yet',
                emptySubtitle: 'Create an IV tour, vacation, holiday, or custom journey.',
                onCreateTap: () => _showCreateJourneySheet(context),
              ),
              _JourneyListTab(
                journeys: ongoing,
                emptyTitle: 'No ongoing journey',
                emptySubtitle: 'Mark an upcoming trip as Ongoing when you set off.',
                onCreateTap: () => _showCreateJourneySheet(context),
              ),
              _JourneyListTab(
                journeys: previous,
                emptyTitle: 'No completed journeys',
                emptySubtitle: 'Finished trips remain here for reports and duplication.',
                onCreateTap: () => _showCreateJourneySheet(context),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateJourneySheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Journey'),
      ),
    );
  }

  Future<void> _showCreateJourneySheet(BuildContext context) async {
    final createdId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const JourneyEditorSheet(),
    );
    if (createdId != null && context.mounted) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => JourneyDetailScreen(journeyId: createdId),
        ),
      );
    }
  }
}

class _JourneyListTab extends ConsumerWidget {
  const _JourneyListTab({
    required this.journeys,
    required this.emptyTitle,
    required this.emptySubtitle,
    required this.onCreateTap,
  });

  final List<Journey> journeys;
  final String emptyTitle;
  final String emptySubtitle;
  final VoidCallback onCreateTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (journeys.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.luggage_rounded,
                size: 56,
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 16),
              Text(
                emptyTitle,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                emptySubtitle,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.slate),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onCreateTap,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Plan a Journey'),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      itemCount: journeys.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _JourneyCard(journey: journeys[index]),
    );
  }
}

class _JourneyCard extends ConsumerWidget {
  const _JourneyCard({required this.journey});

  final Journey journey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(travelRepositoryProvider);
    final suggestedStatus = repo.suggestJourneyStatus(journey, DateTime.now());
    final itemsStream = repo.watchJourneyItems(journey.id);

    final startLocal = journey.startAt.toLocal();
    final endLocal = journey.expectedReturnAt?.toLocal();
    final dateFmt = DateFormat('d MMM');
    final dateText = endLocal != null
        ? '${dateFmt.format(startLocal)} – ${dateFmt.format(endLocal)}'
        : 'Starts ${dateFmt.format(startLocal)}';
    final durationDays = endLocal != null
        ? endLocal.difference(startLocal).inDays.abs() + 1
        : null;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => JourneyDetailScreen(journeyId: journey.id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: StreamBuilder<List<JourneyItem>>(
            stream: itemsStream,
            builder: (context, snap) {
              final items = snap.data ?? const <JourneyItem>[];
              final homeItems = items.where((i) => i.source == 'home').toList();
              final packedCount = homeItems.where((i) => i.quantities.isOutboundFullyPacked).length;
              final acquiredCount = items.where((i) => i.acquiredQty > 0).length;
              final returnItems = items
                  .where((i) => i.quantities.returnChecklistQty > 0 || i.lostQty > 0)
                  .toList();
              final verifiedCount = returnItems.where((i) => i.quantities.isVerifiedHomeComplete).length;
              final packRatio = homeItems.isEmpty ? 0.0 : packedCount / homeItems.length;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          AppConstants.tripTypeIcon(journey.tripType),
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              journey.name,
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${AppConstants.tripTypeLabel(journey.tripType, customLabel: journey.customTripType)} · $dateText${durationDays != null ? ' · ${durationDays}d' : ''}',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.slate,
                                  ),
                            ),
                          ],
                        ),
                      ),
                      _StatusPill(status: journey.status),
                      IconButton(
                        tooltip: 'Edit trip dates & details',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.edit_outlined, size: 19, color: AppColors.slate),
                        onPressed: () => showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => JourneyEditorSheet(existing: journey),
                        ),
                      ),
                    ],
                  ),
                  if (suggestedStatus != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.amber.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.schedule_rounded, size: 16, color: AppColors.amber),
                          const SizedBox(width: 6),
                          const Expanded(
                            child: Text(
                              'Departure time has passed. Mark as Ongoing?',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          TextButton(
                            onPressed: () => repo.updateJourneyStatus(journey.id, suggestedStatus),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              minimumSize: const Size(0, 28),
                            ),
                            child: const Text('Start Trip'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: packRatio,
                            minHeight: 7,
                            backgroundColor: Theme.of(context).dividerColor.withValues(alpha: 0.25),
                            color: packRatio >= 1.0 && homeItems.isNotEmpty
                                ? AppColors.emerald
                                : Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$packedCount/${homeItems.length} packed',
                        style: AppTheme.tabularNumberStyle.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    children: [
                      _MetricTag(
                        icon: Icons.shopping_bag_outlined,
                        label: '$acquiredCount on-the-go',
                        color: AppColors.cyan,
                      ),
                      _MetricTag(
                        icon: Icons.assignment_return_outlined,
                        label: '$verifiedCount/${returnItems.length} returned home',
                        color: AppColors.emerald,
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'ongoing' => AppColors.cyan,
      'completed' => AppColors.emerald,
      'upcoming' => const Color(0xFF6366F1),
      'cancelled' => AppColors.crimson,
      _ => AppColors.slate,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        status[0].toUpperCase() + status.substring(1),
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _MetricTag extends StatelessWidget {
  const _MetricTag({required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.slate)),
      ],
    );
  }
}

class JourneyEditorSheet extends ConsumerStatefulWidget {
  const JourneyEditorSheet({super.key, this.existing});
  final Journey? existing;

  @override
  ConsumerState<JourneyEditorSheet> createState() => _JourneyEditorSheetState();
}

class _JourneyEditorSheetState extends ConsumerState<JourneyEditorSheet> {
  final _nameCtrl = TextEditingController();
  final _customTypeCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _compCtrl = TextEditingController();
  final _budgetCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();

  String _tripType = 'iv_tour';
  String _status = 'upcoming';
  DateTime _startAt = DateTime.now().add(const Duration(days: 2));
  DateTime? _returnAt = DateTime.now().add(const Duration(days: 6));
  bool _expenseEnabled = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameCtrl.text = e.name;
      _customTypeCtrl.text = e.customTripType ?? '';
      _budgetCtrl.text = e.budgetAmount != null ? e.budgetAmount!.toStringAsFixed(0) : '';
      _notesCtrl.text = e.notes ?? '';
      _tripType = e.tripType;
      _status = e.status;
      _startAt = e.startAt.toLocal();
      _returnAt = e.expectedReturnAt?.toLocal();
      _expenseEnabled = e.expenseTrackingEnabled;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _customTypeCtrl.dispose();
    _destCtrl.dispose();
    _compCtrl.dispose();
    _budgetCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final dateFmt = DateFormat('d MMM yyyy');
    final isEditing = widget.existing != null;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  isEditing ? 'Edit Journey Details' : 'Create Journey',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Journey name *',
                hintText: 'e.g., North India IV, Goa Holiday, Weekend Trek',
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _tripType,
              decoration: const InputDecoration(labelText: 'Travel type'),
              items: AppConstants.tripTypes
                  .map((t) => DropdownMenuItem(value: t.key, child: Text(t.label)))
                  .toList(),
              onChanged: (v) => setState(() => _tripType = v ?? 'vacation'),
            ),
            if (_tripType == 'custom') ...[
              const SizedBox(height: 12),
              TextField(
                controller: _customTypeCtrl,
                decoration: const InputDecoration(labelText: 'Custom travel type'),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _startAt,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setState(() {
                          _startAt = picked;
                          if (_returnAt != null && _returnAt!.isBefore(picked)) {
                            _returnAt = picked.add(const Duration(days: 2));
                          }
                        });
                      }
                    },
                    icon: const Icon(Icons.calendar_today_rounded, size: 16),
                    label: Text('Start: ${dateFmt.format(_startAt)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _returnAt ?? _startAt.add(const Duration(days: 3)),
                        firstDate: _startAt,
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) setState(() => _returnAt = picked);
                    },
                    icon: const Icon(Icons.event_available_rounded, size: 16),
                    label: Text(_returnAt != null ? 'Return: ${dateFmt.format(_returnAt!)}' : 'Set return'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: const {'planning', 'upcoming', 'ongoing', 'completed'}.contains(_status) ? _status : 'upcoming',
              decoration: InputDecoration(labelText: isEditing ? 'Status' : 'Initial status'),
              items: [
                const DropdownMenuItem(value: 'planning', child: Text('Planning')),
                const DropdownMenuItem(value: 'upcoming', child: Text('Upcoming')),
                const DropdownMenuItem(value: 'ongoing', child: Text('Ongoing')),
                if (isEditing) const DropdownMenuItem(value: 'completed', child: Text('Completed')),
              ],
              onChanged: (v) => setState(() => _status = v ?? 'upcoming'),
            ),
            if (isEditing && _returnAt != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => setState(() => _returnAt = null),
                  child: const Text('Clear return date', style: TextStyle(fontSize: 12)),
                ),
              ),
            if (!isEditing) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _destCtrl,
                decoration: const InputDecoration(
                  labelText: 'Destinations (comma separated)',
                  hintText: 'e.g., Delhi, Pahalgam, Jaisalmer',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _compCtrl,
                decoration: const InputDecoration(
                  labelText: 'Travel companions (optional, comma separated)',
                ),
              ),
            ],
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enable lightweight expense tracking'),
              value: _expenseEnabled,
              onChanged: (v) => setState(() => _expenseEnabled = v),
            ),
            if (_expenseEnabled)
              TextField(
                controller: _budgetCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Trip budget (${settings.defaultCurrency}, optional)',
                ),
              ),
            const SizedBox(height: 12),
            TextField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Optional notes'),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _saving
                    ? null
                    : () async {
                        if (_nameCtrl.text.trim().isEmpty) return;
                        setState(() => _saving = true);
                        final repo = ref.read(travelRepositoryProvider);
                        if (isEditing) {
                          final e = widget.existing!;
                          await repo.updateJourney(
                            e.copyWith(
                              name: _nameCtrl.text.trim(),
                              tripType: _tripType,
                              customTripType: Value(_customTypeCtrl.text.trim().isEmpty ? null : _customTypeCtrl.text.trim()),
                              startAt: _startAt.toUtc(),
                              expectedReturnAt: Value(_returnAt?.toUtc()),
                              status: _status,
                              notes: Value(_notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim()),
                              expenseTrackingEnabled: _expenseEnabled,
                              budgetAmount: Value(double.tryParse(_budgetCtrl.text.trim())),
                            ),
                          );
                          if (context.mounted) Navigator.pop(context, e.id);
                        } else {
                          final id = await repo.createJourney(
                                name: _nameCtrl.text,
                                tripType: _tripType,
                                customTripType: _customTypeCtrl.text,
                                startAt: _startAt,
                                expectedReturnAt: _returnAt,
                                status: _status,
                                notes: _notesCtrl.text,
                                expenseTrackingEnabled: _expenseEnabled,
                                budgetAmount: double.tryParse(_budgetCtrl.text.trim()),
                                currency: settings.defaultCurrency,
                                destinations: _destCtrl.text.split(','),
                                companions: _compCtrl.text.split(','),
                              );
                          if (context.mounted) Navigator.pop(context, id);
                        }
                      },
                child: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(isEditing ? 'Save Changes' : 'Create Journey'),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
