import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/providers.dart';
import '../../app/theme.dart';
import '../../core/constants/app_constants.dart';
import '../../core/domain/inventory_math.dart';
import '../../data/local/database.dart';
import '../checkpoints/checkpoints_sheet.dart';
import '../journeys/journeys_screen.dart';
import '../luggage/luggage_sheet.dart';
import '../modules/journey_modules_sheets.dart';
import 'bulk_paste_dialog.dart';
import 'item_detail_sheet.dart';
import 'template_apply_sheet.dart';

class JourneyDetailScreen extends ConsumerStatefulWidget {
  const JourneyDetailScreen({super.key, required this.journeyId});
  final String journeyId;

  @override
  ConsumerState<JourneyDetailScreen> createState() => _JourneyDetailScreenState();
}

class _JourneyDetailScreenState extends ConsumerState<JourneyDetailScreen> {
  int _activeTab = 0; // 0: Packing, 1: On-the-Go, 2: Return
  final _searchCtrl = TextEditingController();
  final _quickAddCtrl = TextEditingController();
  String _searchQuery = '';
  String _filterMode = 'all'; // all, pending, essential, unresolved
  String _sortMode = 'category'; // category, alpha, priority
  bool _hideCompleted = false;
  final Set<String> _collapsedCats = {};
  bool _selectionMode = false;
  final Set<String> _selectedIds = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    _quickAddCtrl.dispose();
    super.dispose();
  }

  void _triggerHaptic() {
    if (ref.read(appSettingsProvider).hapticFeedback) {
      HapticFeedback.selectionClick();
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = ref.read(travelRepositoryProvider);
    final categories = ref.watch(categoriesStreamProvider).valueOrNull ?? const <Category>[];
    final catMap = {for (final c in categories) c.id: c};
    final settings = ref.watch(appSettingsProvider);

    return StreamBuilder<Journey?>(
      stream: repo.watchJourney(widget.journeyId),
      builder: (context, journeySnap) {
        final journey = journeySnap.data;
        if (journey == null) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }

        return StreamBuilder<List<JourneyItem>>(
          stream: repo.watchJourneyItems(widget.journeyId),
          builder: (context, itemSnap) {
            final allItems = itemSnap.data ?? const <JourneyItem>[];
            return StreamBuilder<List<Bag>>(
              stream: repo.watchBags(widget.journeyId),
              builder: (context, bagSnap) {
                final bags = bagSnap.data ?? const <Bag>[];
                return StreamBuilder<List<ItemAllocation>>(
                  stream: repo.watchJourneyAllocations(widget.journeyId),
                  builder: (context, allocSnap) {
                    final allocs = allocSnap.data ?? const <ItemAllocation>[];
                    final bagNamesByItem = _buildBagLabelMap(bags, allocs);

                    return Scaffold(
                      appBar: AppBar(
                        title: _selectionMode
                            ? Text('${_selectedIds.length} selected')
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(journey.name, overflow: TextOverflow.ellipsis),
                                  Text(
                                    '${AppConstants.tripTypeLabel(journey.tripType, customLabel: journey.customTripType)} · ${journey.status.toUpperCase()}',
                                    style: const TextStyle(fontSize: 11, color: AppColors.slate, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                        leading: _selectionMode
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(() {
                                  _selectionMode = false;
                                  _selectedIds.clear();
                                }),
                              )
                            : null,
                        actions: _selectionMode
                            ? [
                                if (_activeTab == 0)
                                  IconButton(
                                    tooltip: 'Pack selected',
                                    icon: const Icon(Icons.check_box_rounded),
                                    onPressed: () async {
                                      await repo.bulkSetOutboundPacked(_selectedIds.toList(), true);
                                      setState(() {
                                        _selectionMode = false;
                                        _selectedIds.clear();
                                      });
                                    },
                                  ),
                                if (bags.isNotEmpty)
                                  IconButton(
                                    tooltip: 'Assign bag',
                                    icon: const Icon(Icons.luggage_rounded),
                                    onPressed: () => _bulkAssignBagDialog(context, repo, bags),
                                  ),
                                IconButton(
                                  tooltip: 'Delete selected',
                                  icon: const Icon(Icons.delete_outline_rounded),
                                  onPressed: () async {
                                    await repo.bulkDeleteItems(_selectedIds.toList());
                                    setState(() {
                                      _selectionMode = false;
                                      _selectedIds.clear();
                                    });
                                  },
                                ),
                              ]
                            : [
                                IconButton(
                                  tooltip: 'Edit Trip & Dates',
                                  icon: const Icon(Icons.edit_outlined),
                                  onPressed: () => showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    useSafeArea: true,
                                    builder: (_) => JourneyEditorSheet(existing: journey),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Templates',
                                  icon: const Icon(Icons.library_add_check_outlined),
                                  onPressed: () => showModalBottomSheet(
                                    context: context,
                                    isScrollControlled: true,
                                    useSafeArea: true,
                                    builder: (_) => TemplateApplySheet(journeyId: journey.id),
                                  ),
                                ),
                                PopupMenuButton<String>(
                                  onSelected: (val) => _handleMenuAction(context, val, journey, allItems),
                                  itemBuilder: (_) => [
                                    const PopupMenuItem(value: 'edit_trip', child: Text('Edit Trip Dates & Details')),
                                    const PopupMenuItem(value: 'smart', child: Text('Smart Packing Suggestions')),
                                    const PopupMenuItem(value: 'bulk_paste', child: Text('Bulk Paste Items')),
                                    const PopupMenuItem(value: 'library_pick', child: Text('Add from Item Library')),
                                    const PopupMenuDivider(),
                                    const PopupMenuItem(value: 'status_ongoing', child: Text('Mark Ongoing')),
                                    const PopupMenuItem(value: 'status_complete', child: Text('Complete Journey...')),
                                    const PopupMenuItem(value: 'duplicate', child: Text('Duplicate Journey')),
                                    const PopupMenuItem(value: 'save_template', child: Text('Save Packing as Template')),
                                    const PopupMenuDivider(),
                                    const PopupMenuItem(value: 'export_pdf', child: Text('Export PDF Checklist')),
                                    const PopupMenuItem(value: 'export_csv', child: Text('Export CSV Spreadsheet')),
                                    const PopupMenuItem(value: 'export_text', child: Text('Share Plain Text')),
                                    const PopupMenuItem(value: 'export_json', child: Text('Export Journey JSON')),
                                    const PopupMenuDivider(),
                                    const PopupMenuItem(value: 'delete_trip', child: Text('Delete Journey')),
                                  ],
                                ),
                              ],
                      ),
                      body: Column(
                        children: [
                          _ModuleQuickStrip(journey: journey),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                              children: [
                                _ProgressHeroCard(
                                  activeTab: _activeTab,
                                  items: allItems,
                                ),
                                const SizedBox(height: 12),
                                SegmentedButton<int>(
                                  segments: const [
                                    ButtonSegment(value: 0, label: Text('Packing')),
                                    ButtonSegment(value: 1, label: Text('Acquired')),
                                    ButtonSegment(value: 2, label: Text('Return')),
                                  ],
                                  selected: {_activeTab},
                                  onSelectionChanged: (sel) => setState(() => _activeTab = sel.first),
                                ),
                                const SizedBox(height: 12),
                                _SearchAndFilterBar(
                                  searchCtrl: _searchCtrl,
                                  filterMode: _filterMode,
                                  sortMode: _sortMode,
                                  hideCompleted: _hideCompleted || settings.hideInactiveItems,
                                  onSearchChanged: (v) => setState(() => _searchQuery = v.trim().toLowerCase()),
                                  onFilterChanged: (v) => setState(() => _filterMode = v),
                                  onSortChanged: (v) => setState(() => _sortMode = v),
                                  onToggleHideCompleted: () => setState(() => _hideCompleted = !_hideCompleted),
                                ),
                                const SizedBox(height: 10),
                                if (_activeTab == 0) _buildQuickAddRow(repo),
                                if (_activeTab == 0)
                                  ..._buildPackingTab(context, repo, allItems, catMap, bagNamesByItem),
                                if (_activeTab == 1)
                                  ..._buildAcquiredTab(context, repo, journey, allItems, catMap, bagNamesByItem),
                                if (_activeTab == 2)
                                  ..._buildReturnTab(context, repo, allItems, catMap, bagNamesByItem),
                              ],
                            ),
                          ),
                        ],
                      ),
                      floatingActionButton: FloatingActionButton.extended(
                        onPressed: () {
                          if (_activeTab == 1) {
                            _showAcquireDialog(context, repo, journey, categories, bags);
                          } else {
                            _showAddPackingDialog(context, repo, categories, bags);
                          }
                        },
                        icon: const Icon(Icons.add_rounded),
                        label: Text(_activeTab == 1 ? 'Add Purchase / Item' : 'Add Item'),
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildQuickAddRow(dynamic repo) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _quickAddCtrl,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submitQuickAdd(repo),
              decoration: const InputDecoration(
                hintText: 'Quick add item by name...',
                prefixIcon: Icon(Icons.flash_on_rounded, size: 18),
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => _submitQuickAdd(repo),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Future<void> _submitQuickAdd(dynamic repo) async {
    final text = _quickAddCtrl.text.trim();
    if (text.isEmpty) return;
    _quickAddCtrl.clear();
    await repo.addPackingItem(journeyId: widget.journeyId, name: text);
    _triggerHaptic();
  }

  List<JourneyItem> _applySearchFilterSort(List<JourneyItem> input) {
    var list = input.where((item) {
      if (_searchQuery.isNotEmpty) {
        final hay = '${item.name} ${item.notes ?? ''} ${item.merchant ?? ''} ${item.purchaseLocation ?? ''}'.toLowerCase();
        if (!hay.contains(_searchQuery)) return false;
      }
      final q = item.quantities;
      if (_filterMode == 'essential' && item.priority != 'essential') return false;
      if (_filterMode == 'pending') {
        if (_activeTab == 0 && q.isOutboundFullyPacked) return false;
        if (_activeTab == 2 && q.isVerifiedHomeComplete) return false;
      }
      if (_filterMode == 'unresolved' && !q.hasUnresolvedObligations) return false;
      return true;
    }).toList();

    list.sort((a, b) {
      if (_sortMode == 'alpha') return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      if (_sortMode == 'priority') {
        const rank = {'essential': 0, 'normal': 1, 'optional': 2};
        return (rank[a.priority] ?? 1).compareTo(rank[b.priority] ?? 1);
      }
      return a.sortOrder.compareTo(b.sortOrder);
    });
    return list;
  }

  List<Widget> _buildPackingTab(
    BuildContext context,
    dynamic repo,
    List<JourneyItem> allItems,
    Map<String, Category> catMap,
    Map<String, String> bagNamesByItem,
  ) {
    var homeItems = _applySearchFilterSort(
      allItems.where((i) => i.source == 'home').toList(),
    );
    if (_hideCompleted) {
      homeItems = homeItems.where((i) => !i.quantities.isOutboundFullyPacked).toList();
    }

    if (homeItems.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              'No packing items yet. Quick-add above, apply a template, or bulk paste a list.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.slate),
            ),
          ),
        ),
      ];
    }

    final lastMinute = homeItems.where((i) => i.isLastMinute).toList();
    final regular = homeItems.where((i) => !i.isLastMinute).toList();

    final widgets = <Widget>[];
    if (lastMinute.isNotEmpty) {
      widgets.add(_SectionHeader(
        title: 'Last-Minute Packing',
        trailing: '${lastMinute.where((i) => i.quantities.isOutboundFullyPacked).length}/${lastMinute.length}',
        accent: AppColors.amber,
      ));
      for (final item in lastMinute) {
        widgets.add(_buildPackingItemTile(context, repo, item, bagNamesByItem[item.id]));
      }
      widgets.add(const SizedBox(height: 12));
    }

    // Group remaining by category
    final grouped = <String, List<JourneyItem>>{};
    for (final item in regular) {
      final cid = item.categoryId ?? 'cat_misc';
      grouped.putIfAbsent(cid, () => []).add(item);
    }

    for (final entry in grouped.entries) {
      final cat = catMap[entry.key];
      final catName = cat?.name ?? 'Uncategorized';
      final packedInCat = entry.value.where((i) => i.quantities.isOutboundFullyPacked).length;
      final collapsed = _collapsedCats.contains(entry.key);

      widgets.add(
        InkWell(
          onTap: () => setState(() {
            if (collapsed) {
              _collapsedCats.remove(entry.key);
            } else {
              _collapsedCats.add(entry.key);
            }
          }),
          child: _SectionHeader(
            title: catName,
            trailing: '$packedInCat/${entry.value.length}',
            icon: collapsed ? Icons.expand_more_rounded : Icons.expand_less_rounded,
          ),
        ),
      );
      if (!collapsed) {
        for (final item in entry.value) {
          widgets.add(_buildPackingItemTile(context, repo, item, bagNamesByItem[item.id]));
        }
      }
    }

    return widgets;
  }

  Widget _buildPackingItemTile(
    BuildContext context,
    dynamic repo,
    JourneyItem item,
    String? bagLabel,
  ) {
    final q = item.quantities;
    final selected = _selectedIds.contains(item.id);
    final isPacked = q.isOutboundFullyPacked;
    final isPartial = q.isOutboundPartiallyPacked;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        color: selected ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.1) : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onLongPress: () => setState(() {
            _selectionMode = true;
            _selectedIds.add(item.id);
          }),
          onTap: () {
            if (_selectionMode) {
              setState(() {
                if (selected) {
                  _selectedIds.remove(item.id);
                } else {
                  _selectedIds.add(item.id);
                }
              });
            } else {
              showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => ItemDetailSheet(item: item),
              );
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () async {
                    await repo.toggleOutboundPacked(item.id);
                    _triggerHaptic();
                  },
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: isPacked
                          ? AppColors.emerald
                          : (isPartial ? AppColors.amber.withValues(alpha: 0.2) : Colors.transparent),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isPacked
                            ? AppColors.emerald
                            : (isPartial ? AppColors.amber : AppColors.slate.withValues(alpha: 0.5)),
                        width: 2,
                      ),
                    ),
                    child: isPacked
                        ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                        : (isPartial
                            ? const Icon(Icons.remove_rounded, size: 18, color: AppColors.amber)
                            : null),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.name,
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                decoration: isPacked ? TextDecoration.lineThrough : null,
                                color: isPacked ? AppColors.slate : null,
                              ),
                            ),
                          ),
                          if (item.priority == 'essential')
                            const _TinyBadge(label: 'Essential', color: AppColors.crimson),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${bagLabel != null ? '$bagLabel · ' : ''}${isPartial ? '${formatQty(item.packedOutboundQty)} of ${formatQty(item.plannedQty, item.unit)} packed' : formatQty(item.plannedQty, item.unit)}${item.returnRequirement == 'not_required' ? ' · No return' : ''}',
                        style: const TextStyle(fontSize: 12, color: AppColors.slate),
                      ),
                    ],
                  ),
                ),
                if (item.plannedQty > 1) ...[
                  IconButton(
                    icon: const Icon(Icons.remove_circle_outline, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: item.packedOutboundQty > 0
                        ? () {
                            repo.setOutboundPackedQty(
                              journeyItemId: item.id,
                              packedQty: item.packedOutboundQty - 1,
                            );
                            _triggerHaptic();
                          }
                        : null,
                  ),
                  Text(
                    '${formatQty(item.packedOutboundQty)}/${formatQty(item.plannedQty)}',
                    style: AppTheme.tabularNumberStyle.copyWith(fontSize: 12),
                  ),
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: item.packedOutboundQty < item.plannedQty
                        ? () {
                            repo.setOutboundPackedQty(
                              journeyItemId: item.id,
                              packedQty: item.packedOutboundQty + 1,
                            );
                            _triggerHaptic();
                          }
                        : null,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildAcquiredTab(
    BuildContext context,
    dynamic repo,
    Journey journey,
    List<JourneyItem> allItems,
    Map<String, Category> catMap,
    Map<String, String> bagNamesByItem,
  ) {
    final acquiredItems = _applySearchFilterSort(
      allItems.where((i) => i.acquiredQty > 0 || i.source != 'home').toList(),
    );

    if (acquiredItems.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              'Record items purchased, gifted, borrowed, or snacks bought while on tour. They automatically sync into your Return Checklist.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.slate),
            ),
          ),
        ),
      ];
    }

    return acquiredItems.map((item) {
      final q = item.quantities;
      final bagLabel = bagNamesByItem[item.id];
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Card(
          child: ListTile(
            onTap: () => showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              builder: (_) => ItemDetailSheet(item: item),
            ),
            leading: CircleAvatar(
              backgroundColor: AppColors.cyan.withValues(alpha: 0.14),
              child: const Icon(Icons.shopping_bag_outlined, color: AppColors.cyan, size: 20),
            ),
            title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text(
              '${AppConstants.sourceLabel(item.source)} · Acquired ${formatQty(item.acquiredQty, item.unit)} · Active ${formatQty(q.availableActiveQty, item.unit)}${bagLabel != null ? ' · $bagLabel' : ''}${item.purchasePrice != null ? ' · ${item.currency ?? journey.currency} ${item.purchasePrice!.toStringAsFixed(0)}' : ''}',
            ),
            trailing: Chip(
              label: Text(q.lifecycleStatusLabel, style: const TextStyle(fontSize: 11)),
            ),
          ),
        ),
      );
    }).toList();
  }

  List<Widget> _buildReturnTab(
    BuildContext context,
    dynamic repo,
    List<JourneyItem> allItems,
    Map<String, Category> catMap,
    Map<String, String> bagNamesByItem,
  ) {
    final filtered = _applySearchFilterSort(allItems);

    final unresolvedObligations = filtered
        .where((i) => i.quantities.hasUnresolvedObligations)
        .toList();

    final activeReturn = filtered.where((i) {
      final q = i.quantities;
      return q.returnChecklistQty > 1e-6 &&
          (!_hideCompleted || !q.isVerifiedHomeComplete);
    }).toList();

    final noReturnNeeded = filtered.where((i) {
      final q = i.quantities;
      return i.returnRequirement == 'not_required' &&
          q.availableActiveQty > 1e-6;
    }).toList();

    final consumedOrDisposed = filtered.where((i) {
      return i.quantities.isFullyDepletedInactive;
    }).toList();

    if (activeReturn.isEmpty &&
        unresolvedObligations.isEmpty &&
        noReturnNeeded.isEmpty &&
        consumedOrDisposed.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 32),
          child: Center(
            child: Text(
              'Your Return Checklist auto-populates as soon as you pack items from home or acquire items on the go!',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.slate),
            ),
          ),
        ),
      ];
    }

    final widgets = <Widget>[];

    if (unresolvedObligations.isNotEmpty) {
      widgets.add(_SectionHeader(
        title: 'Lost & Lent (Unresolved)',
        trailing: '${unresolvedObligations.length}',
        accent: AppColors.crimson,
      ));
      for (final item in unresolvedObligations) {
        final q = item.quantities;
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => ItemDetailSheet(item: item),
              ),
              leading: const Icon(Icons.warning_amber_rounded, color: AppColors.crimson),
              title: Text(item.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${q.lostQty > 0 ? 'Lost: ${formatQty(q.lostQty, item.unit)} ' : ''}${q.lentQty > 0 ? 'Lent: ${formatQty(q.lentQty, item.unit)}' : ''}',
                style: const TextStyle(color: AppColors.crimson),
              ),
              trailing: TextButton(
                onPressed: () async {
                  if (q.lostQty > 0) {
                    await repo.applyDisposition(
                      journeyItemId: item.id,
                      action: 'recovered',
                      delta: q.lostQty,
                    );
                  } else if (q.lentQty > 0) {
                    await repo.applyDisposition(
                      journeyItemId: item.id,
                      action: 'recovered_from_borrower',
                      delta: q.lentQty,
                    );
                  }
                },
                child: Text(q.lostQty > 0 ? 'Mark Found' : 'Got Back'),
              ),
            ),
          ),
        ));
      }
      widgets.add(const SizedBox(height: 10));
    }

    if (activeReturn.isNotEmpty) {
      widgets.add(_SectionHeader(
        title: 'Bring Back Home',
        trailing: '${activeReturn.where((i) => i.quantities.isVerifiedHomeComplete).length}/${activeReturn.length}',
        accent: AppColors.emerald,
      ));
      for (final item in activeReturn) {
        final q = item.quantities;
        final bagLabel = bagNamesByItem[item.id];
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => ItemDetailSheet(item: item),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.name,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                              decoration: q.isVerifiedHomeComplete ? TextDecoration.lineThrough : null,
                            ),
                          ),
                        ),
                        if (item.priority == 'essential')
                          const _TinyBadge(label: 'Essential', color: AppColors.crimson),
                        const SizedBox(width: 6),
                        Text(
                          formatQty(q.returnChecklistQty, item.unit),
                          style: AppTheme.tabularNumberStyle,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${item.source == 'home' ? 'From home' : AppConstants.sourceLabel(item.source)}${bagLabel != null ? ' · $bagLabel' : ''}${item.source == 'borrowed' ? ' · Return to ${item.ownerName ?? 'owner'}' : ''}',
                      style: const TextStyle(fontSize: 12, color: AppColors.slate),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              repo.toggleReturnPacked(item.id);
                              _triggerHaptic();
                            },
                            style: OutlinedButton.styleFrom(
                              backgroundColor: q.isReturnFullyPacked
                                  ? AppColors.cyan.withValues(alpha: 0.14)
                                  : null,
                              foregroundColor: q.isReturnFullyPacked ? AppColors.cyan : null,
                            ),
                            icon: Icon(
                              q.isReturnFullyPacked ? Icons.check_circle_rounded : Icons.luggage_outlined,
                              size: 16,
                            ),
                            label: Text(
                              q.isReturnFullyPacked
                                  ? 'Return Packed'
                                  : 'Pack (${formatQty(item.packedReturnQty)}/${formatQty(q.returnChecklistQty)})',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              repo.toggleVerifiedHome(item.id);
                              _triggerHaptic();
                            },
                            style: OutlinedButton.styleFrom(
                              backgroundColor: q.isVerifiedHomeComplete
                                  ? AppColors.emerald.withValues(alpha: 0.14)
                                  : null,
                              foregroundColor: q.isVerifiedHomeComplete ? AppColors.emerald : null,
                            ),
                            icon: Icon(
                              q.isVerifiedHomeComplete ? Icons.home_rounded : Icons.home_outlined,
                              size: 16,
                            ),
                            label: Text(
                              q.isVerifiedHomeComplete ? 'Verified Home' : 'Verify Home',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ));
      }
    }

    if (noReturnNeeded.isNotEmpty) {
      widgets.add(const SizedBox(height: 10));
      widgets.add(_SectionHeader(
        title: 'No Return Required',
        trailing: '${noReturnNeeded.length}',
      ));
      for (final item in noReturnNeeded) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Card(
            child: ListTile(
              dense: true,
              title: Text(item.name),
              subtitle: Text('${formatQty(item.quantities.availableActiveQty, item.unit)} active · Optional / consumable'),
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => ItemDetailSheet(item: item),
              ),
            ),
          ),
        ));
      }
    }

    if (consumedOrDisposed.isNotEmpty) {
      widgets.add(const SizedBox(height: 10));
      widgets.add(_SectionHeader(
        title: 'Consumed, Discarded & Cleared History',
        trailing: '${consumedOrDisposed.length}',
      ));
      for (final item in consumedOrDisposed) {
        widgets.add(Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Card(
            child: ListTile(
              dense: true,
              leading: const Icon(Icons.inventory_2_outlined, size: 18, color: AppColors.slate),
              title: Text(item.name, style: const TextStyle(color: AppColors.slate)),
              subtitle: Text(item.quantities.lifecycleStatusLabel),
              trailing: const Text('Inspect / Undo', style: TextStyle(fontSize: 12, color: AppColors.cyan)),
              onTap: () => showModalBottomSheet(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => ItemDetailSheet(item: item),
              ),
            ),
          ),
        ));
      }
    }

    return widgets;
  }

  Map<String, String> _buildBagLabelMap(List<Bag> bags, List<ItemAllocation> allocs) {
    final bagMap = {for (final b in bags) b.id: b.name};
    final result = <String, List<String>>{};
    for (final a in allocs) {
      final bName = bagMap[a.bagId];
      if (bName != null) {
        result.putIfAbsent(a.journeyItemId, () => []).add(bName);
      }
    }
    return {for (final e in result.entries) e.key: e.value.toSet().join(', ')};
  }

  Future<void> _bulkAssignBagDialog(BuildContext context, dynamic repo, List<Bag> bags) async {
    final bag = await showDialog<Bag>(
      context: context,
      builder: (_) => SimpleDialog(
        title: const Text('Assign Selected to Bag'),
        children: bags
            .map((b) => SimpleDialogOption(
                  onPressed: () => Navigator.pop(context, b),
                  child: Text(b.name),
                ))
            .toList(),
      ),
    );
    if (bag != null) {
      await repo.bulkAssignBag(_selectedIds.toList(), bag.id);
      setState(() {
        _selectionMode = false;
        _selectedIds.clear();
      });
    }
  }

  Widget _buildInlineBagAssigner({
    required dynamic repo,
    required List<Bag> bags,
    required String mode,
    required String? singleBagId,
    required String? singleCompId,
    required List<({String bagId, String? compId, TextEditingController qtyCtrl})> splits,
    required void Function(String nextMode) onModeChanged,
    required void Function(String? bagId, String? compId) onSingleChanged,
    required VoidCallback onAddSplit,
    required void Function(int idx) onRemoveSplit,
    required void Function(int idx, String bagId, String? compId) onUpdateSplit,
  }) {
    if (bags.isEmpty) {
      return const Padding(
        padding: EdgeInsets.only(top: 8),
        child: Text(
          'Tip: Add bags in the Bags tab to assign or split items directly here.',
          style: TextStyle(fontSize: 11, color: AppColors.slate),
        ),
      );
    }

    Widget compDropdown({
      required String bagId,
      required String? selectedCompId,
      required ValueChanged<String?> onChanged,
    }) {
      return StreamBuilder<List<Compartment>>(
        stream: repo.watchCompartmentsForBag(bagId),
        builder: (_, compSnap) {
          final comps = compSnap.data ?? const <Compartment>[];
          final safeVal = comps.any((c) => c.id == selectedCompId) ? selectedCompId : null;
          return DropdownButtonFormField<String?>(
            initialValue: safeVal,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Compartment'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('General (No Compartment)')),
              ...comps.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.name))),
            ],
            onChanged: onChanged,
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: mode,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Bag & Compartment Assignment'),
          items: const [
            DropdownMenuItem(value: 'none', child: Text('Assign later')),
            DropdownMenuItem(value: 'single', child: Text('Assign to one Bag / Compartment')),
            DropdownMenuItem(value: 'split', child: Text('Split across multiple Bags / Compartments')),
          ],
          onChanged: (v) => onModeChanged(v ?? 'none'),
        ),
        if (mode == 'single' && singleBagId != null) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: singleBagId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Bag'),
            items: bags.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(),
            onChanged: (v) {
              if (v != null) onSingleChanged(v, null);
            },
          ),
          const SizedBox(height: 8),
          compDropdown(
            bagId: singleBagId,
            selectedCompId: singleCompId,
            onChanged: (c) => onSingleChanged(singleBagId, c),
          ),
        ],
        if (mode == 'split') ...[
          const SizedBox(height: 8),
          for (var i = 0; i < splits.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            initialValue: splits[i].bagId,
                            isExpanded: true,
                            decoration: InputDecoration(labelText: 'Bag #${i + 1}'),
                            items: bags.map((b) => DropdownMenuItem(value: b.id, child: Text(b.name))).toList(),
                            onChanged: (v) {
                              if (v != null) onUpdateSplit(i, v, null);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: splits[i].qtyCtrl,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: const InputDecoration(labelText: 'Qty'),
                          ),
                        ),
                        if (splits.length > 1)
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () => onRemoveSplit(i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    compDropdown(
                      bagId: splits[i].bagId,
                      selectedCompId: splits[i].compId,
                      onChanged: (c) => onUpdateSplit(i, splits[i].bagId, c),
                    ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: onAddSplit,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add Bag Split'),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _showAddPackingDialog(
    BuildContext context,
    dynamic repo,
    List<Category> categories,
    List<Bag> bags,
  ) async {
    final nameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    var catId = categories.isNotEmpty ? categories.first.id : 'cat_misc';
    var unit = 'pieces';
    var priority = 'normal';
    var itemType = 'reusable';
    var returnReq = 'must_return';
    var lastMinute = false;
    var assignMode = 'none';
    String? singleBagId = bags.isNotEmpty ? bags.first.id : null;
    String? singleCompId;
    final splits = <({String bagId, String? compId, TextEditingController qtyCtrl})>[
      if (bags.isNotEmpty) (bagId: bags.first.id, compId: null, qtyCtrl: TextEditingController(text: '1')),
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add Packing Item'),
          content: SingleChildScrollView(
            child: Column(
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
                        decoration: const InputDecoration(labelText: 'Quantity'),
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
                if (categories.isNotEmpty)
                  DropdownButtonFormField<String>(
                    initialValue: catId,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: categories.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))).toList(),
                    onChanged: (v) => setS(() => catId = v ?? catId),
                  ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: priority,
                        decoration: const InputDecoration(labelText: 'Priority'),
                        items: const [
                          DropdownMenuItem(value: 'essential', child: Text('Essential')),
                          DropdownMenuItem(value: 'normal', child: Text('Normal')),
                          DropdownMenuItem(value: 'optional', child: Text('Optional')),
                        ],
                        onChanged: (v) => setS(() => priority = v ?? 'normal'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: itemType,
                        decoration: const InputDecoration(labelText: 'Type'),
                        items: const [
                          DropdownMenuItem(value: 'reusable', child: Text('Reusable')),
                          DropdownMenuItem(value: 'consumable', child: Text('Consumable')),
                          DropdownMenuItem(value: 'disposable', child: Text('Disposable')),
                        ],
                        onChanged: (v) {
                          setS(() {
                            itemType = v ?? 'reusable';
                            if (itemType != 'reusable') returnReq = 'not_required';
                          });
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: returnReq,
                  decoration: const InputDecoration(labelText: 'Return requirement'),
                  items: const [
                    DropdownMenuItem(value: 'must_return', child: Text('Must return home')),
                    DropdownMenuItem(value: 'optional', child: Text('Optional return')),
                    DropdownMenuItem(value: 'not_required', child: Text('Not required (consumable)')),
                  ],
                  onChanged: (v) => setS(() => returnReq = v ?? 'must_return'),
                ),
                _buildInlineBagAssigner(
                  repo: repo,
                  bags: bags,
                  mode: assignMode,
                  singleBagId: singleBagId,
                  singleCompId: singleCompId,
                  splits: splits,
                  onModeChanged: (m) => setS(() => assignMode = m),
                  onSingleChanged: (b, c) => setS(() {
                    singleBagId = b;
                    singleCompId = c;
                  }),
                  onAddSplit: () => setS(() {
                    splits.add((bagId: bags.first.id, compId: null, qtyCtrl: TextEditingController(text: '1')));
                  }),
                  onRemoveSplit: (i) => setS(() => splits.removeAt(i)),
                  onUpdateSplit: (i, b, c) => setS(() {
                    splits[i] = (bagId: b, compId: c, qtyCtrl: splits[i].qtyCtrl);
                  }),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Last-minute packing item'),
                  value: lastMinute,
                  onChanged: (v) => setS(() => lastMinute = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
          ],
        ),
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      final qty = double.tryParse(qtyCtrl.text.trim()) ?? 1.0;
      await repo.addPackingItem(
        journeyId: widget.journeyId,
        name: nameCtrl.text,
        categoryId: catId,
        quantity: qty,
        unit: unit,
        itemType: itemType,
        priority: priority,
        returnRequirement: returnReq,
        isLastMinute: lastMinute,
        bagId: assignMode == 'single' ? singleBagId : null,
        compartmentId: assignMode == 'single' ? singleCompId : null,
        bagSplits: assignMode == 'split'
            ? splits
                .map((s) => (
                      bagId: s.bagId,
                      compartmentId: s.compId,
                      quantity: double.tryParse(s.qtyCtrl.text.trim()) ?? 1.0,
                    ))
                .toList()
            : null,
      );
    }
  }

  Future<void> _showAcquireDialog(
    BuildContext context,
    dynamic repo,
    Journey journey,
    List<Category> categories,
    List<Bag> bags,
  ) async {
    final nameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController();
    final merchantCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    var source = 'purchased';
    var unit = 'pieces';
    var returnReq = 'must_return';
    var itemType = 'reusable';
    var recordExp = journey.expenseTrackingEnabled;
    var assignMode = 'none';
    String? singleBagId = bags.isNotEmpty ? bags.first.id : null;
    String? singleCompId;
    final splits = <({String bagId, String? compId, TextEditingController qtyCtrl})>[
      if (bags.isNotEmpty) (bagId: bags.first.id, compId: null, qtyCtrl: TextEditingController(text: '1')),
    ];

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Acquired On-the-Go'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nameCtrl, autofocus: true, decoration: const InputDecoration(labelText: 'Item name *')),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: source,
                  decoration: const InputDecoration(labelText: 'Acquisition type'),
                  items: AppConstants.acquisitionSources
                      .map((s) => DropdownMenuItem(value: s, child: Text(AppConstants.sourceLabel(s))))
                      .toList(),
                  onChanged: (v) {
                    setS(() {
                      source = v ?? 'purchased';
                      if (source == 'food_drink') {
                        itemType = 'consumable';
                        returnReq = 'not_required';
                      }
                    });
                  },
                ),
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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: 'Price (${journey.currency})'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: merchantCtrl,
                        decoration: const InputDecoration(labelText: 'Shop / Place'),
                      ),
                    ),
                  ],
                ),
                if (source == 'borrowed') ...[
                  const SizedBox(height: 10),
                  TextField(controller: ownerCtrl, decoration: const InputDecoration(labelText: 'Owner name')),
                ],
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: returnReq,
                  decoration: const InputDecoration(labelText: 'Bring back home?'),
                  items: const [
                    DropdownMenuItem(value: 'must_return', child: Text('Must bring back')),
                    DropdownMenuItem(value: 'optional', child: Text('Optional')),
                    DropdownMenuItem(value: 'not_required', child: Text('Consume / discard during trip')),
                  ],
                  onChanged: (v) => setS(() => returnReq = v ?? 'must_return'),
                ),
                _buildInlineBagAssigner(
                  repo: repo,
                  bags: bags,
                  mode: assignMode,
                  singleBagId: singleBagId,
                  singleCompId: singleCompId,
                  splits: splits,
                  onModeChanged: (m) => setS(() => assignMode = m),
                  onSingleChanged: (b, c) => setS(() {
                    singleBagId = b;
                    singleCompId = c;
                  }),
                  onAddSplit: () => setS(() {
                    splits.add((bagId: bags.first.id, compId: null, qtyCtrl: TextEditingController(text: '1')));
                  }),
                  onRemoveSplit: (i) => setS(() => splits.removeAt(i)),
                  onUpdateSplit: (i, b, c) => setS(() {
                    splits[i] = (bagId: b, compId: c, qtyCtrl: splits[i].qtyCtrl);
                  }),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Record expense automatically'),
                  value: recordExp,
                  onChanged: (v) => setS(() => recordExp = v ?? false),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
          ],
        ),
      ),
    );

    if (ok == true && nameCtrl.text.trim().isNotEmpty) {
      await repo.addOnTheGoItem(
        journeyId: journey.id,
        name: nameCtrl.text,
        source: source,
        quantity: double.tryParse(qtyCtrl.text.trim()) ?? 1.0,
        unit: unit,
        itemType: itemType,
        returnRequirement: returnReq,
        ownerName: ownerCtrl.text,
        purchasePrice: double.tryParse(priceCtrl.text.trim()),
        currency: journey.currency,
        merchant: merchantCtrl.text,
        recordExpense: recordExp,
        bagId: assignMode == 'single' ? singleBagId : null,
        compartmentId: assignMode == 'single' ? singleCompId : null,
        bagSplits: assignMode == 'split'
            ? splits
                .map((s) => (
                      bagId: s.bagId,
                      compartmentId: s.compId,
                      quantity: double.tryParse(s.qtyCtrl.text.trim()) ?? 1.0,
                    ))
                .toList()
            : null,
      );
    }
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    String action,
    Journey journey,
    List<JourneyItem> allItems,
  ) async {
    final repo = ref.read(travelRepositoryProvider);
    final backup = ref.read(backupServiceProvider);

    switch (action) {
      case 'edit_trip':
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => JourneyEditorSheet(existing: journey),
        );
      case 'smart':
        await showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => SmartSuggestionsSheet(journey: journey, existingItems: allItems),
        );
      case 'bulk_paste':
        await showDialog(context: context, builder: (_) => BulkPasteDialog(journeyId: journey.id));
      case 'library_pick':
        await _pickFromLibrary(context, repo, journey.id);
      case 'status_ongoing':
        await repo.updateJourneyStatus(journey.id, 'ongoing');
      case 'status_complete':
        final check = await repo.checkCompletionReadiness(journey.id);
        if (!context.mounted) return;
        if (!check.hasWarnings) {
          await repo.updateJourneyStatus(journey.id, 'completed');
        } else {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (_) => AlertDialog(
              title: const Text('Unresolved Items Check'),
              content: Text(
                'Before completing "${journey.name}":\n'
                '• Essential unverified: ${check.unverifiedEssentialCount}\n'
                '• Lost items: ${check.lostItemCount}\n'
                '• Lent items out: ${check.lentItemCount}\n'
                '• Borrowed not returned: ${check.unreturnedBorrowedCount}\n'
                '• Incomplete checkpoints: ${check.incompleteCheckpointCount}\n'
                '• Return items unverified: ${check.unverifiedReturnCount}\n'
                '• Pending tasks: ${check.pendingImportantTaskCount}\n\n'
                'You can still complete this trip intentionally.',
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Review')),
                FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Complete Anyway')),
              ],
            ),
          );
          if (proceed == true) {
            await repo.updateJourneyStatus(journey.id, 'completed');
          }
        }
      case 'duplicate':
        final nameCtrl = TextEditingController(text: '${journey.name} (Copy)');
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Duplicate Journey'),
            content: TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'New journey name')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Duplicate')),
            ],
          ),
        );
        if (ok == true && nameCtrl.text.trim().isNotEmpty) {
          final newId = await repo.duplicateJourney(
            sourceJourneyId: journey.id,
            newName: nameCtrl.text,
            newStartAt: DateTime.now().add(const Duration(days: 7)),
            newReturnAt: DateTime.now().add(const Duration(days: 10)),
          );
          if (context.mounted) {
            Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => JourneyDetailScreen(journeyId: newId)));
          }
        }
      case 'save_template':
        final ctrl = TextEditingController(text: '${journey.name} Template');
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: const Text('Save Packing List as Template'),
            content: TextField(controller: ctrl, decoration: const InputDecoration(labelText: 'Template name')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Save')),
            ],
          ),
        );
        if (ok == true && ctrl.text.trim().isNotEmpty) {
          await repo.saveJourneyAsTemplate(journeyId: journey.id, templateName: ctrl.text);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Template saved')));
          }
        }
      case 'export_pdf':
        final bytes = await backup.exportJourneyPdfBytes(journey.id);
        final file = await backup.writeExportFile('${journey.name.replaceAll(' ', '_')}.pdf', bytes);
        await Share.shareXFiles([XFile(file.path)], text: '${journey.name} Checklist PDF');
      case 'export_csv':
        final csv = await backup.exportJourneyCsv(journey.id);
        final file = await backup.writeExportFile('${journey.name.replaceAll(' ', '_')}.csv', csv.codeUnits);
        await Share.shareXFiles([XFile(file.path)], text: '${journey.name} Inventory CSV');
      case 'export_text':
        final txt = await backup.exportJourneyPlainText(journey.id);
        await Share.share(txt);
      case 'export_json':
        final map = await backup.buildJsonBackup(onlyJourneyId: journey.id);
        final file = await backup.writeExportFile('${journey.name.replaceAll(' ', '_')}.json', map.toString().codeUnits);
        await Share.shareXFiles([XFile(file.path)], text: '${journey.name} Backup JSON');
      case 'delete_trip':
        await repo.deleteJourney(journey.id);
        if (context.mounted) Navigator.pop(context);
    }
  }

  Future<void> _pickFromLibrary(BuildContext context, dynamic repo, String journeyId) async {
    final libItems = ref.read(libraryItemsStreamProvider).valueOrNull ?? const <LibraryItem>[];
    final selected = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Add from Master Library'),
          content: SizedBox(
            width: double.maxFinite,
            height: 360,
            child: ListView.builder(
              itemCount: libItems.length,
              itemBuilder: (_, idx) {
                final li = libItems[idx];
                return CheckboxListTile(
                  value: selected.contains(li.id),
                  title: Text(li.name),
                  subtitle: Text('${formatQty(li.defaultQuantity, li.unit)} · ${li.priority}'),
                  onChanged: (v) => setS(() {
                    if (v == true) {
                      selected.add(li.id);
                    } else {
                      selected.remove(li.id);
                    }
                  }),
                );
              },
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Add (${selected.length})')),
          ],
        ),
      ),
    );
    if (ok == true && selected.isNotEmpty) {
      await repo.addLibraryItemsToJourney(
        journeyId,
        libItems.where((l) => selected.contains(l.id)).toList(),
      );
    }
  }
}

class _ModuleQuickStrip extends StatelessWidget {
  const _ModuleQuickStrip({required this.journey});
  final Journey journey;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          _StripChip(
            icon: Icons.luggage_outlined,
            label: 'Bags',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => LuggageSheet(journeyId: journey.id))),
          ),
          _StripChip(
            icon: Icons.fact_check_outlined,
            label: 'Checkpoints',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CheckpointsScreen(journeyId: journey.id))),
          ),
          _StripChip(
            icon: Icons.shopping_cart_outlined,
            label: 'Pre-Trip Shop',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => PreTravelShoppingScreen(journey: journey))),
          ),
          _StripChip(
            icon: Icons.task_alt_rounded,
            label: 'Tasks',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyTasksScreen(journeyId: journey.id))),
          ),
          if (journey.expenseTrackingEnabled)
            _StripChip(
              icon: Icons.payments_outlined,
              label: 'Expenses',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyExpensesScreen(journey: journey))),
            ),
          _StripChip(
            icon: Icons.folder_shared_outlined,
            label: 'Docs & Lent',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyDocumentsScreen(journeyId: journey.id))),
          ),
          _StripChip(
            icon: Icons.analytics_outlined,
            label: 'Report',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => JourneyReportScreen(journey: journey))),
          ),
        ],
      ),
    );
  }
}

class _StripChip extends StatelessWidget {
  const _StripChip({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ActionChip(
        avatar: Icon(icon, size: 16),
        label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        onPressed: onTap,
      ),
    );
  }
}

class _ProgressHeroCard extends StatelessWidget {
  const _ProgressHeroCard({required this.activeTab, required this.items});
  final int activeTab;
  final List<JourneyItem> items;

  @override
  Widget build(BuildContext context) {
    String title;
    int done;
    int total;
    String subtitle;
    Color accent;

    if (activeTab == 0) {
      title = 'Packing progress';
      final home = items.where((i) => i.source == 'home').toList();
      total = home.length;
      done = home.where((i) => i.quantities.isOutboundFullyPacked).length;
      final remaining = total - done;
      final totalUnits = home.fold(0.0, (s, i) => s + i.plannedQty);
      final packedUnits = home.fold(0.0, (s, i) => s + i.packedOutboundQty);
      subtitle = '$remaining items remaining · ${formatQty(packedUnits)}/${formatQty(totalUnits)} units';
      accent = AppColors.cyan;
    } else if (activeTab == 1) {
      title = 'Acquired on the go';
      final acq = items.where((i) => i.acquiredQty > 0 || i.source != 'home').toList();
      total = acq.length;
      done = acq.where((i) => !i.quantities.isFullyDepletedInactive).length;
      final units = acq.fold(0.0, (s, i) => s + i.acquiredQty);
      subtitle = '$done active entries · ${formatQty(units)} total units acquired';
      accent = AppColors.cyan;
    } else {
      title = 'Return home verification';
      final ret = items.where((i) => i.quantities.returnChecklistQty > 0).toList();
      total = ret.length;
      done = ret.where((i) => i.quantities.isVerifiedHomeComplete).length;
      final packedReturn = ret.where((i) => i.quantities.isReturnFullyPacked).length;
      final lost = items.where((i) => i.lostQty > 0).length;
      subtitle = '$packedReturn/$total packed for return${lost > 0 ? ' · $lost lost' : ''}';
      accent = AppColors.emerald;
    }

    final pct = total == 0 ? 0 : ((done / total) * 100).round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 12, color: AppColors.slate, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('$done / $total', style: AppTheme.tabularNumberStyle.copyWith(fontSize: 28)),
                const Spacer(),
                Text('$pct%', style: AppTheme.tabularNumberStyle.copyWith(fontSize: 28, color: accent)),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: total == 0 ? 0 : done / total,
                minHeight: 8,
                color: accent,
                backgroundColor: Theme.of(context).dividerColor.withValues(alpha: 0.25),
              ),
            ),
            const SizedBox(height: 8),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.slate)),
          ],
        ),
      ),
    );
  }
}

class _SearchAndFilterBar extends StatelessWidget {
  const _SearchAndFilterBar({
    required this.searchCtrl,
    required this.filterMode,
    required this.sortMode,
    required this.hideCompleted,
    required this.onSearchChanged,
    required this.onFilterChanged,
    required this.onSortChanged,
    required this.onToggleHideCompleted,
  });

  final TextEditingController searchCtrl;
  final String filterMode;
  final String sortMode;
  final bool hideCompleted;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String> onFilterChanged;
  final ValueChanged<String> onSortChanged;
  final VoidCallback onToggleHideCompleted;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: searchCtrl,
          onChanged: onSearchChanged,
          decoration: const InputDecoration(
            hintText: 'Search items...',
            prefixIcon: Icon(Icons.search_rounded, size: 18),
            isDense: true,
          ),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              FilterChip(
                label: const Text('All'),
                selected: filterMode == 'all',
                onSelected: (_) => onFilterChanged('all'),
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Pending'),
                selected: filterMode == 'pending',
                onSelected: (_) => onFilterChanged('pending'),
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Essential'),
                selected: filterMode == 'essential',
                onSelected: (_) => onFilterChanged('essential'),
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: const Text('Lost / Lent'),
                selected: filterMode == 'unresolved',
                onSelected: (_) => onFilterChanged('unresolved'),
              ),
              const SizedBox(width: 6),
              FilterChip(
                label: Text(hideCompleted ? 'Hidden Done' : 'Hide Done'),
                selected: hideCompleted,
                onSelected: (_) => onToggleHideCompleted(),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<String>(
                initialValue: sortMode,
                onSelected: onSortChanged,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'category', child: Text('Sort: Category')),
                  PopupMenuItem(value: 'alpha', child: Text('Sort: A-Z')),
                  PopupMenuItem(value: 'priority', child: Text('Sort: Priority')),
                ],
                child: const Chip(
                  avatar: Icon(Icons.sort_rounded, size: 16),
                  label: Text('Sort'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.trailing,
    this.accent,
    this.icon,
  });

  final String title;
  final String trailing;
  final Color? accent;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Row(
        children: [
          if (accent != null) ...[
            Container(width: 4, height: 16, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(4))),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Text(trailing, style: AppTheme.tabularNumberStyle.copyWith(fontSize: 12, color: AppColors.slate)),
          if (icon != null) ...[
            const SizedBox(width: 4),
            Icon(icon, size: 18, color: AppColors.slate),
          ],
        ],
      ),
    );
  }
}

class _TinyBadge extends StatelessWidget {
  const _TinyBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: color)),
    );
  }
}
