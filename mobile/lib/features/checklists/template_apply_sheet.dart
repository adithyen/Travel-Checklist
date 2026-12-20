import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/domain/inventory_math.dart';
import '../../core/smart/smart_packing_rules.dart';
import '../../data/local/database.dart';
import '../../data/repositories/travel_repository.dart';

class TemplateApplySheet extends ConsumerStatefulWidget {
  const TemplateApplySheet({super.key, required this.journeyId});
  final String journeyId;

  @override
  ConsumerState<TemplateApplySheet> createState() => _TemplateApplySheetState();
}

class _TemplateApplySheetState extends ConsumerState<TemplateApplySheet> {
  final Set<String> _selectedTemplateIds = {};
  List<TemplateMergeCandidate>? _preview;
  final Map<int, bool> _includeMap = {};
  final Map<int, bool> _mergeMap = {};
  final Map<int, double> _qtyMap = {};
  bool _loading = false;

  @override
  Widget build(BuildContext context) {
    final templatesAsync = ref.watch(templatesStreamProvider);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scrollCtrl) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    _preview == null ? 'Apply Checklist Templates' : 'Preview & Merge Duplicates',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: _preview == null
                    ? templatesAsync.when(
                        loading: () => const Center(child: CircularProgressIndicator()),
                        error: (e, _) => Center(child: Text('$e')),
                        data: (templates) {
                          return ListView.separated(
                            controller: scrollCtrl,
                            itemCount: templates.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 8),
                            itemBuilder: (context, idx) {
                              final t = templates[idx];
                              final selected = _selectedTemplateIds.contains(t.id);
                              return CheckboxListTile(
                                value: selected,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  side: BorderSide(color: Theme.of(context).dividerColor),
                                ),
                                title: Text(t.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text(t.description ?? t.tripType),
                                onChanged: (v) {
                                  setState(() {
                                    if (v == true) {
                                      _selectedTemplateIds.add(t.id);
                                    } else {
                                      _selectedTemplateIds.remove(t.id);
                                    }
                                  });
                                },
                              );
                            },
                          );
                        },
                      )
                    : ListView.separated(
                        controller: scrollCtrl,
                        itemCount: _preview!.length,
                        separatorBuilder: (context, index) => const Divider(),
                        itemBuilder: (context, idx) {
                          final c = _preview![idx];
                          final included = _includeMap[idx] ?? true;
                          final mergeDup = _mergeMap[idx] ?? true;
                          final qty = _qtyMap[idx] ?? c.templateItem.quantity;
                          final hasDup = c.existingItem != null;

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                value: included,
                                title: Text(c.templateItem.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                subtitle: Text(
                                  '${formatQty(qty, c.templateItem.unit)}${hasDup ? ' · Already in list (${formatQty(c.existingItem!.plannedQty)})' : ''}',
                                ),
                                secondary: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(Icons.remove_circle_outline, size: 20),
                                      onPressed: qty > 1
                                          ? () => setState(() => _qtyMap[idx] = qty - 1)
                                          : null,
                                    ),
                                    Text(formatQty(qty), style: AppTheme.tabularNumberStyle),
                                    IconButton(
                                      icon: const Icon(Icons.add_circle_outline, size: 20),
                                      onPressed: () => setState(() => _qtyMap[idx] = qty + 1),
                                    ),
                                  ],
                                ),
                                onChanged: (v) => setState(() => _includeMap[idx] = v ?? true),
                              ),
                              if (hasDup && included)
                                Padding(
                                  padding: const EdgeInsets.only(left: 12, bottom: 6),
                                  child: Wrap(
                                    spacing: 8,
                                    children: [
                                      ChoiceChip(
                                        label: const Text('Merge quantity'),
                                        selected: mergeDup,
                                        onSelected: (_) => setState(() => _mergeMap[idx] = true),
                                      ),
                                      ChoiceChip(
                                        label: const Text('Keep separate'),
                                        selected: !mergeDup,
                                        onSelected: (_) => setState(() => _mergeMap[idx] = false),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              if (_preview == null)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _selectedTemplateIds.isEmpty || _loading
                        ? null
                        : () async {
                            setState(() => _loading = true);
                            final list = await ref
                                .read(travelRepositoryProvider)
                                .previewTemplatesForJourney(
                                  journeyId: widget.journeyId,
                                  templateIds: _selectedTemplateIds.toList(),
                                );
                            setState(() {
                              _preview = list;
                              for (var i = 0; i < list.length; i++) {
                                _includeMap[i] = true;
                                _mergeMap[i] = list[i].existingItem != null;
                                _qtyMap[i] = list[i].templateItem.quantity;
                              }
                              _loading = false;
                            });
                          },
                    child: Text('Preview ${_selectedTemplateIds.length} Template(s)'),
                  ),
                )
              else
                Row(
                  children: [
                    OutlinedButton(
                      onPressed: () => setState(() => _preview = null),
                      child: const Text('Back'),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: _loading
                            ? null
                            : () async {
                                setState(() => _loading = true);
                                final selections = <({TemplateItem item, double qty, bool mergeIfDuplicate})>[];
                                for (var i = 0; i < _preview!.length; i++) {
                                  if (_includeMap[i] == true) {
                                    selections.add((
                                      item: _preview![i].templateItem,
                                      qty: _qtyMap[i] ?? _preview![i].templateItem.quantity,
                                      mergeIfDuplicate: _mergeMap[i] ?? true,
                                    ));
                                  }
                                }
                                await ref.read(travelRepositoryProvider).applyTemplateItemsToJourney(
                                      journeyId: widget.journeyId,
                                      selections: selections,
                                    );
                                if (context.mounted) Navigator.pop(context, selections.length);
                              },
                        child: const Text('Apply Selected Items'),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

class SmartSuggestionsSheet extends ConsumerStatefulWidget {
  const SmartSuggestionsSheet({
    super.key,
    required this.journey,
    required this.existingItems,
  });

  final Journey journey;
  final List<JourneyItem> existingItems;

  @override
  ConsumerState<SmartSuggestionsSheet> createState() => _SmartSuggestionsSheetState();
}

class _SmartSuggestionsSheetState extends ConsumerState<SmartSuggestionsSheet> {
  late final List<PackingSuggestion> _suggestions;
  final Set<int> _selected = {};

  @override
  void initState() {
    super.initState();
    final days = widget.journey.expectedReturnAt != null
        ? widget.journey.expectedReturnAt!.difference(widget.journey.startAt).inDays.abs() + 1
        : 3;
    _suggestions = SmartPackingRules.suggest(
      tripType: widget.journey.tripType,
      durationDays: days,
      existingItemNamesLower: widget.existingItems.map((e) => e.name.toLowerCase()).toSet(),
      destinationHint: '${widget.journey.name} ${widget.journey.description ?? ''}',
    );
    for (var i = 0; i < _suggestions.length; i++) {
      _selected.add(i);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      builder: (context, scrollCtrl) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.auto_awesome_rounded, color: AppColors.cyan),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Offline Smart Suggestions',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
                ],
              ),
              const Text(
                'Rule-based recommendations tailored to trip type and duration. Review before adding.',
                style: TextStyle(fontSize: 12, color: AppColors.slate),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: _suggestions.isEmpty
                    ? const Center(child: Text('Your checklist already covers all suggested essentials!'))
                    : ListView.builder(
                        controller: scrollCtrl,
                        itemCount: _suggestions.length,
                        itemBuilder: (context, idx) {
                          final s = _suggestions[idx];
                          return CheckboxListTile(
                            value: _selected.contains(idx),
                            title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            subtitle: Text('${formatQty(s.quantity, s.unit)} · ${s.reason}'),
                            onChanged: (v) {
                              setState(() {
                                if (v == true) {
                                  _selected.add(idx);
                                } else {
                                  _selected.remove(idx);
                                }
                              });
                            },
                          );
                        },
                      ),
              ),
              if (_suggestions.isNotEmpty)
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _selected.isEmpty
                        ? null
                        : () async {
                            final repo = ref.read(travelRepositoryProvider);
                            for (final idx in _selected) {
                              final s = _suggestions[idx];
                              await repo.addPackingItem(
                                journeyId: widget.journey.id,
                                name: s.name,
                                categoryId: s.categoryId,
                                quantity: s.quantity,
                                unit: s.unit,
                                itemType: s.itemType,
                                priority: s.priority,
                                returnRequirement: s.returnRequirement,
                                isLastMinute: s.isLastMinute,
                              );
                            }
                            if (context.mounted) Navigator.pop(context, _selected.length);
                          },
                    child: Text('Add ${_selected.length} Suggested Item(s)'),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
