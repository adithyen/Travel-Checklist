import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../core/domain/inventory_math.dart';
import '../../data/local/database.dart';

class LibraryTemplatesScreen extends ConsumerStatefulWidget {
  const LibraryTemplatesScreen({super.key});

  @override
  ConsumerState<LibraryTemplatesScreen> createState() => _LibraryTemplatesScreenState();
}

class _LibraryTemplatesScreenState extends ConsumerState<LibraryTemplatesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final libraryAsync = ref.watch(libraryItemsStreamProvider);
    final templatesAsync = ref.watch(templatesStreamProvider);
    final repo = ref.read(travelRepositoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Library & Templates'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(96),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
                  decoration: const InputDecoration(
                    hintText: 'Search reusable items or templates...',
                    prefixIcon: Icon(Icons.search_rounded, size: 18),
                  ),
                ),
              ),
              TabBar(
                controller: _tabCtrl,
                tabs: const [
                  Tab(text: 'Item Library'),
                  Tab(text: 'Templates'),
                ],
              ),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabCtrl,
        children: [
          libraryAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (items) {
              final filtered = _query.isEmpty
                  ? items
                  : items.where((i) => i.name.toLowerCase().contains(_query)).toList();
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                itemCount: filtered.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final item = filtered[idx];
                  return Card(
                    child: ListTile(
                      leading: IconButton(
                        icon: Icon(
                          item.isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
                          color: item.isFavorite ? AppColors.amber : AppColors.slate,
                        ),
                        onPressed: () => repo.toggleLibraryFavorite(item.id),
                      ),
                      title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: Text(
                        '${formatQty(item.defaultQuantity, item.unit)} · ${item.priority}${item.defaultLastMinute ? ' · Last-minute' : ''}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Add to a Journey',
                        icon: const Icon(Icons.add_circle_outline_rounded),
                        onPressed: () => _addLibraryItemToJourneyDialog(context, item),
                      ),
                    ),
                  );
                },
              );
            },
          ),
          templatesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (templates) {
              final filtered = _query.isEmpty
                  ? templates
                  : templates.where((t) => '${t.name} ${t.tripType}'.toLowerCase().contains(_query)).toList();
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
                itemCount: filtered.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, idx) {
                  final tpl = filtered[idx];
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        AppConstants.tripTypeIcon(tpl.tripType),
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      title: Text(tpl.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(tpl.description ?? tpl.tripType),
                      trailing: Chip(
                        label: Text(tpl.isBuiltIn ? 'Built-in' : 'Custom', style: const TextStyle(fontSize: 11)),
                      ),
                      onTap: () => _previewTemplate(context, repo, tpl),
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addLibraryItemDialog(context, repo),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Library Item'),
      ),
    );
  }

  Future<void> _addLibraryItemDialog(BuildContext context, dynamic repo) async {
    final nameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    var unit = 'pieces';
    var priority = 'normal';

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Reusable Library Item'),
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
                      decoration: const InputDecoration(labelText: 'Default qty'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: unit,
                      decoration: const InputDecoration(labelText: 'Unit'),
                      items: AppConstants.units.map((u) => DropdownMenuItem(value: u, child: Text(u))).toList(),
                      onChanged: (v) => setS(() => unit = v ?? 'pieces'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: priority,
                decoration: const InputDecoration(labelText: 'Priority'),
                items: const [
                  DropdownMenuItem(value: 'essential', child: Text('Essential')),
                  DropdownMenuItem(value: 'normal', child: Text('Normal')),
                  DropdownMenuItem(value: 'optional', child: Text('Optional')),
                ],
                onChanged: (v) => setS(() => priority = v ?? 'normal'),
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

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await repo.addLibraryItem(
        name: nameCtrl.text,
        defaultQuantity: double.tryParse(qtyCtrl.text.trim()) ?? 1.0,
        unit: unit,
        priority: priority,
      );
    }
  }

  Future<void> _addLibraryItemToJourneyDialog(BuildContext context, LibraryItem item) async {
    final journeys = ref.read(journeysStreamProvider).valueOrNull ?? const <Journey>[];
    if (journeys.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Create a journey first')));
      return;
    }
    final picked = await showDialog<Journey>(
      context: context,
      builder: (_) => SimpleDialog(
        title: Text('Add "${item.name}" to Journey'),
        children: journeys
            .map((j) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, j),
                  child: Text(j.name),
                ))
            .toList(),
      ),
    );
    if (picked != null) {
      await ref.read(travelRepositoryProvider).addLibraryItemsToJourney(picked.id, [item]);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Added to ${picked.name}')));
      }
    }
  }

  Future<void> _previewTemplate(BuildContext context, dynamic repo, Template tpl) async {
    final items = await repo.getTemplateItems(tpl.id);
    if (!context.mounted) return;
    showModalBottomSheet(
      context: context,
      builder: (_) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tpl.name, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            if (tpl.description != null) Text(tpl.description!, style: const TextStyle(color: AppColors.slate)),
            const Divider(height: 20),
            Expanded(
              child: ListView.builder(
                itemCount: items.length,
                itemBuilder: (_, idx) {
                  final ti = items[idx];
                  return ListTile(
                    dense: true,
                    title: Text(ti.name),
                    trailing: Text(formatQty(ti.quantity, ti.unit), style: AppTheme.tabularNumberStyle),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
