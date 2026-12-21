import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../core/domain/inventory_math.dart';
import '../local/database.dart';

class JourneyCompletionCheck {
  const JourneyCompletionCheck({
    required this.unverifiedEssentialCount,
    required this.lostItemCount,
    required this.lentItemCount,
    required this.unreturnedBorrowedCount,
    required this.incompleteCheckpointCount,
    required this.unverifiedReturnCount,
    required this.pendingImportantTaskCount,
  });

  final int unverifiedEssentialCount;
  final int lostItemCount;
  final int lentItemCount;
  final int unreturnedBorrowedCount;
  final int incompleteCheckpointCount;
  final int unverifiedReturnCount;
  final int pendingImportantTaskCount;

  bool get hasWarnings =>
      unverifiedEssentialCount > 0 ||
      lostItemCount > 0 ||
      lentItemCount > 0 ||
      unreturnedBorrowedCount > 0 ||
      incompleteCheckpointCount > 0 ||
      unverifiedReturnCount > 0 ||
      pendingImportantTaskCount > 0;
}

class BagWeightSummary {
  const BagWeightSummary({
    required this.bag,
    required this.emptyGrams,
    required this.contentsGrams,
    required this.totalGrams,
    required this.unknownWeightItemCount,
    required this.allocatedEntryCount,
    required this.allocatedUnitCount,
  });

  final Bag bag;
  final double emptyGrams;
  final double contentsGrams;
  final double totalGrams;
  final int unknownWeightItemCount;
  final int allocatedEntryCount;
  final double allocatedUnitCount;

  bool get exceedsLimit =>
      bag.maxWeightGrams != null && totalGrams > bag.maxWeightGrams!;
}

class SelectiveCheckpointScope {
  const SelectiveCheckpointScope({
    this.bagIds = const [],
    this.itemIds = const [],
    this.displayNotes,
  });

  final List<String> bagIds;
  final List<String> itemIds;
  final String? displayNotes;

  bool get isSelective => bagIds.isNotEmpty || itemIds.isNotEmpty;

  static const String _marker = '__SELECTIVE_SCOPE__:';

  static SelectiveCheckpointScope parse(String? rawNotes) {
    if (rawNotes == null || rawNotes.trim().isEmpty) {
      return const SelectiveCheckpointScope();
    }
    final idx = rawNotes.indexOf(_marker);
    if (idx < 0) {
      return SelectiveCheckpointScope(displayNotes: rawNotes.trim());
    }
    final prefix = rawNotes.substring(0, idx).trim();
    final jsonPart = rawNotes.substring(idx + _marker.length).trim();
    try {
      final map = jsonDecode(jsonPart) as Map<String, dynamic>;
      return SelectiveCheckpointScope(
        bagIds: (map['bags'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
        itemIds: (map['items'] as List<dynamic>? ?? const []).map((e) => e.toString()).toList(),
        displayNotes: prefix.isEmpty ? null : prefix,
      );
    } catch (_) {
      return SelectiveCheckpointScope(displayNotes: rawNotes.trim());
    }
  }

  static String? serialize({
    String? displayNotes,
    List<String> bagIds = const [],
    List<String> itemIds = const [],
  }) {
    final cleanNotes = displayNotes?.trim() ?? '';
    if (bagIds.isEmpty && itemIds.isEmpty) {
      return cleanNotes.isEmpty ? null : cleanNotes;
    }
    final encoded = jsonEncode({'bags': bagIds, 'items': itemIds});
    return cleanNotes.isEmpty ? '$_marker$encoded' : '$cleanNotes\n$_marker$encoded';
  }
}

class JourneyReportSummary {
  const JourneyReportSummary({
    required this.plannedEntries,
    required this.plannedUnits,
    required this.packedOutboundUnits,
    required this.acquiredUnits,
    required this.consumedUnits,
    required this.discardedUnits,
    required this.giftedUnits,
    required this.lostUnits,
    required this.recoveredEvents,
    required this.damagedUnits,
    required this.returnedToOwnerUnits,
    required this.verifiedHomeUnits,
    required this.notBroughtBackUnits,
    required this.completedCheckpoints,
    required this.totalCheckpoints,
    required this.totalExpenses,
    required this.preTravelExpenses,
    required this.duringTravelExpenses,
  });

  final int plannedEntries;
  final double plannedUnits;
  final double packedOutboundUnits;
  final double acquiredUnits;
  final double consumedUnits;
  final double discardedUnits;
  final double giftedUnits;
  final double lostUnits;
  final int recoveredEvents;
  final double damagedUnits;
  final double returnedToOwnerUnits;
  final double verifiedHomeUnits;
  final double notBroughtBackUnits;
  final int completedCheckpoints;
  final int totalCheckpoints;
  final double totalExpenses;
  final double preTravelExpenses;
  final double duringTravelExpenses;
}

class TemplateMergeCandidate {
  const TemplateMergeCandidate({
    required this.templateItem,
    this.existingItem,
  });

  final TemplateItem templateItem;
  final JourneyItem? existingItem;
}

class TravelRepository {
  TravelRepository(this.db);

  final AppDatabase db;
  static const _uuid = Uuid();

  Future<void> _enqueueSync({
    required String entityType,
    required String entityId,
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.syncOutbox).insert(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            entityType: entityType,
            entityId: entityId,
            operation: operation,
            payloadJson: jsonEncode(payload),
            idempotencyKey: _uuid.v4(),
            createdAt: now,
          ),
        );
  }

  // --------------------------------------------------------------------------
  // JOURNEYS
  // --------------------------------------------------------------------------

  Stream<List<Journey>> watchJourneys() {
    return (db.select(db.journeys)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.startAt)]))
        .watch();
  }

  Stream<Journey?> watchJourney(String id) {
    return (db.select(db.journeys)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .watchSingleOrNull();
  }

  String? suggestJourneyStatus(Journey journey, DateTime now) {
    if (journey.status == 'completed' ||
        journey.status == 'cancelled' ||
        journey.status == 'archived') {
      return null;
    }
    final localNow = now.toLocal();
    final start = journey.startAt.toLocal();
    if (journey.status == 'planning' && start.isAfter(localNow)) {
      return null;
    }
    if ((journey.status == 'planning' || journey.status == 'upcoming') &&
        !start.isAfter(localNow)) {
      return 'ongoing';
    }
    if (journey.status == 'upcoming' &&
        start.difference(localNow).inDays <= 7 &&
        start.isAfter(localNow)) {
      return null;
    }
    return null;
  }

  Future<String> createJourney({
    required String name,
    required String tripType,
    String? customTripType,
    String? description,
    required DateTime startAt,
    DateTime? expectedReturnAt,
    String status = 'planning',
    String? notes,
    double? budgetAmount,
    String currency = 'INR',
    bool expenseTrackingEnabled = true,
    List<String> destinations = const [],
    List<String> companions = const [],
    bool autoCreateCheckpoints = true,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await db.transaction(() async {
      await db.into(db.journeys).insert(
            JourneysCompanion.insert(
              id: id,
              name: name.trim(),
              tripType: Value(tripType),
              customTripType: Value(customTripType?.trim()),
              description: Value(description?.trim()),
              startAt: startAt.toUtc(),
              expectedReturnAt: Value(expectedReturnAt?.toUtc()),
              status: Value(status),
              notes: Value(notes?.trim()),
              budgetAmount: Value(budgetAmount),
              currency: Value(currency),
              expenseTrackingEnabled: Value(expenseTrackingEnabled),
              createdAt: now,
              updatedAt: now,
            ),
          );

      for (var i = 0; i < destinations.length; i++) {
        final dest = destinations[i].trim();
        if (dest.isEmpty) continue;
        await db.into(db.journeyDestinations).insert(
              JourneyDestinationsCompanion.insert(
                id: _uuid.v4(),
                journeyId: id,
                name: dest,
                sortOrder: Value(i),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      if (autoCreateCheckpoints) {
        final cleanDests = destinations.map((d) => d.trim()).where((d) => d.isNotEmpty).toList();
        var cpIdx = 0;
        await db.into(db.checkpoints).insert(
              CheckpointsCompanion.insert(
                id: _uuid.v4(),
                journeyId: id,
                name: 'Before leaving home',
                location: const Value('Home'),
                sortOrder: Value(cpIdx++),
                createdAt: now,
                updatedAt: now,
              ),
            );
        for (final dest in cleanDests) {
          await db.into(db.checkpoints).insert(
                CheckpointsCompanion.insert(
                  id: _uuid.v4(),
                  journeyId: id,
                  name: 'Repack: Leaving $dest',
                  location: Value(dest),
                  sortOrder: Value(cpIdx++),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
        await db.into(db.checkpoints).insert(
              CheckpointsCompanion.insert(
                id: _uuid.v4(),
                journeyId: id,
                name: 'After arriving home',
                location: const Value('Home'),
                sortOrder: Value(cpIdx++),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      for (final c in companions) {
        final comp = c.trim();
        if (comp.isEmpty) continue;
        await db.into(db.travelCompanions).insert(
              TravelCompanionsCompanion.insert(
                id: _uuid.v4(),
                journeyId: id,
                name: comp,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      await _enqueueSync(
        entityType: 'journey',
        entityId: id,
        operation: 'upsert',
        payload: {'id': id, 'name': name.trim(), 'tripType': tripType},
      );
    });
    return id;
  }

  Future<void> updateJourney(Journey updated) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.journeys)..where((t) => t.id.equals(updated.id))).write(
      JourneysCompanion(
        name: Value(updated.name),
        tripType: Value(updated.tripType),
        customTripType: Value(updated.customTripType),
        description: Value(updated.description),
        startAt: Value(updated.startAt),
        expectedReturnAt: Value(updated.expectedReturnAt),
        status: Value(updated.status),
        notes: Value(updated.notes),
        expenseTrackingEnabled: Value(updated.expenseTrackingEnabled),
        budgetAmount: Value(updated.budgetAmount),
        currency: Value(updated.currency),
        version: Value(updated.version + 1),
        updatedAt: Value(now),
      ),
    );
    await _enqueueSync(
      entityType: 'journey',
      entityId: updated.id,
      operation: 'upsert',
      payload: {'id': updated.id, 'status': updated.status},
    );
  }

  Future<void> updateJourneyStatus(String journeyId, String status) async {
    final journey = await (db.select(db.journeys)..where((t) => t.id.equals(journeyId))).getSingleOrNull();
    if (journey == null) return;
    await updateJourney(journey.copyWith(status: status));
  }

  Future<void> deleteJourney(String journeyId) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.journeys)..where((t) => t.id.equals(journeyId))).write(
      JourneysCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    await _enqueueSync(
      entityType: 'journey',
      entityId: journeyId,
      operation: 'delete',
      payload: {'id': journeyId},
    );
  }

  /// Duplicates a journey's structure (packing items from home, bags, compartments,
  /// reminders with adjusted dates, and optional checkpoints) WITHOUT copying
  /// old packing confirmations, on-the-go purchases, consumption, loss, or return verifications.
  Future<String> duplicateJourney({
    required String sourceJourneyId,
    required String newName,
    required DateTime newStartAt,
    DateTime? newReturnAt,
    bool includeCheckpoints = true,
    bool includeReminders = true,
  }) async {
    final source = await (db.select(db.journeys)
          ..where((t) => t.id.equals(sourceJourneyId) & t.deletedAt.isNull()))
        .getSingle();
    final now = DateTime.now().toUtc();
    final newJourneyId = _uuid.v4();
    final dateOffset = newStartAt.toUtc().difference(source.startAt);

    await db.transaction(() async {
      await db.into(db.journeys).insert(
            JourneysCompanion.insert(
              id: newJourneyId,
              name: newName.trim(),
              tripType: Value(source.tripType),
              customTripType: Value(source.customTripType),
              description: Value(source.description),
              startAt: newStartAt.toUtc(),
              expectedReturnAt: Value(newReturnAt?.toUtc()),
              status: const Value('planning'),
              notes: Value(source.notes),
              expenseTrackingEnabled: Value(source.expenseTrackingEnabled),
              budgetAmount: Value(source.budgetAmount),
              currency: Value(source.currency),
              createdAt: now,
              updatedAt: now,
            ),
          );

      // Copy destinations
      final dests = await (db.select(db.journeyDestinations)
            ..where((t) => t.journeyId.equals(sourceJourneyId) & t.deletedAt.isNull()))
          .get();
      for (final d in dests) {
        await db.into(db.journeyDestinations).insert(
              JourneyDestinationsCompanion.insert(
                id: _uuid.v4(),
                journeyId: newJourneyId,
                name: d.name,
                accommodation: Value(d.accommodation),
                arrivalAt: Value(d.arrivalAt?.add(dateOffset)),
                departureAt: Value(d.departureAt?.add(dateOffset)),
                notes: Value(d.notes),
                sortOrder: Value(d.sortOrder),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      // Copy bags & compartments with ID mapping
      final bagMap = <String, String>{};
      final compMap = <String, String>{};
      final srcBags = await (db.select(db.bags)
            ..where((t) => t.journeyId.equals(sourceJourneyId) & t.deletedAt.isNull()))
          .get();
      for (final bag in srcBags) {
        final newBagId = _uuid.v4();
        bagMap[bag.id] = newBagId;
        await db.into(db.bags).insert(
              BagsCompanion.insert(
                id: newBagId,
                journeyId: newJourneyId,
                name: bag.name,
                bagType: Value(bag.bagType),
                emptyWeightGrams: Value(bag.emptyWeightGrams),
                maxWeightGrams: Value(bag.maxWeightGrams),
                isCabin: Value(bag.isCabin),
                ownership: Value(bag.ownership),
                ownerName: Value(bag.ownerName),
                status: const Value('ok'),
                qrToken: 'TC-BAG-$newBagId',
                notes: Value(bag.notes),
                sortOrder: Value(bag.sortOrder),
                createdAt: now,
                updatedAt: now,
              ),
            );

        final comps = await (db.select(db.compartments)
              ..where((t) => t.bagId.equals(bag.id) & t.deletedAt.isNull()))
            .get();
        for (final comp in comps) {
          final newCompId = _uuid.v4();
          compMap[comp.id] = newCompId;
          await db.into(db.compartments).insert(
                CompartmentsCompanion.insert(
                  id: newCompId,
                  bagId: newBagId,
                  name: comp.name,
                  sortOrder: Value(comp.sortOrder),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
      }

      // Copy ONLY home-sourced packing list items, resetting ALL packing/lifecycle/return confirmations
      final srcItems = await (db.select(db.journeyItems)
            ..where((t) =>
                t.journeyId.equals(sourceJourneyId) &
                t.source.equals('home') &
                t.deletedAt.isNull()))
          .get();
      for (final item in srcItems) {
        final newItemId = _uuid.v4();
        await db.into(db.journeyItems).insert(
              JourneyItemsCompanion.insert(
                id: newItemId,
                journeyId: newJourneyId,
                name: item.name,
                categoryId: Value(item.categoryId),
                unit: Value(item.unit),
                itemType: Value(item.itemType),
                priority: Value(item.priority),
                source: const Value('home'),
                returnRequirement: Value(item.returnRequirement),
                ownerType: Value(item.ownerType),
                ownerName: Value(item.ownerName),
                isLastMinute: Value(item.isLastMinute),
                plannedQty: Value(item.plannedQty),
                packedOutboundQty: const Value(0.0),
                acquiredQty: const Value(0.0),
                consumedQty: const Value(0.0),
                discardedQty: const Value(0.0),
                giftedQty: const Value(0.0),
                leftBehindQty: const Value(0.0),
                returnedToOwnerQty: const Value(0.0),
                lostQty: const Value(0.0),
                damagedQty: const Value(0.0),
                lentQty: const Value(0.0),
                packedReturnQty: const Value(0.0),
                verifiedHomeQty: const Value(0.0),
                unitWeightGrams: Value(item.unitWeightGrams),
                description: Value(item.description),
                notes: Value(item.notes),
                tagsJson: Value(item.tagsJson),
                libraryItemId: Value(item.libraryItemId),
                sortOrder: Value(item.sortOrder),
                createdAt: now,
                updatedAt: now,
              ),
            );

        // Preserve bag allocations mapped to the duplicated bags
        final allocs = await (db.select(db.itemAllocations)
              ..where((t) => t.journeyItemId.equals(item.id) & t.deletedAt.isNull()))
            .get();
        for (final alloc in allocs) {
          final mappedBag = bagMap[alloc.bagId];
          if (mappedBag == null) continue;
          await db.into(db.itemAllocations).insert(
                ItemAllocationsCompanion.insert(
                  id: _uuid.v4(),
                  journeyItemId: newItemId,
                  bagId: mappedBag,
                  compartmentId: Value(alloc.compartmentId != null ? compMap[alloc.compartmentId] : null),
                  quantity: Value(alloc.quantity),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
      }

      if (includeCheckpoints) {
        final cps = await (db.select(db.checkpoints)
              ..where((t) => t.journeyId.equals(sourceJourneyId) & t.deletedAt.isNull()))
            .get();
        for (final cp in cps) {
          await db.into(db.checkpoints).insert(
                CheckpointsCompanion.insert(
                  id: _uuid.v4(),
                  journeyId: newJourneyId,
                  name: cp.name,
                  location: Value(cp.location),
                  notes: Value(cp.notes),
                  scheduledAt: Value(cp.scheduledAt?.add(dateOffset)),
                  sortOrder: Value(cp.sortOrder),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
      }

      if (includeReminders) {
        final rems = await (db.select(db.reminders)
              ..where((t) => t.journeyId.equals(sourceJourneyId) & t.deletedAt.isNull()))
            .get();
        for (final r in rems) {
          await db.into(db.reminders).insert(
                RemindersCompanion.insert(
                  id: _uuid.v4(),
                  journeyId: newJourneyId,
                  title: r.title,
                  body: Value(r.body),
                  reminderType: Value(r.reminderType),
                  remindAt: r.remindAt.add(dateOffset),
                  notificationId: (now.millisecondsSinceEpoch + r.notificationId) % 2147483647,
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
      }
    });

    return newJourneyId;
  }

  Future<JourneyCompletionCheck> checkCompletionReadiness(String journeyId) async {
    final items = await (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    final checkpoints = await (db.select(db.checkpoints)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    final tasks = await (db.select(db.journeyTasks)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();

    var unverifiedEssential = 0;
    var lostCount = 0;
    var lentCount = 0;
    var unreturnedBorrowed = 0;
    var unverifiedReturn = 0;

    for (final item in items) {
      final q = item.quantities;
      if (q.lostQty > 1e-6) lostCount++;
      if (q.lentQty > 1e-6) lentCount++;
      if (item.source == 'borrowed' &&
          !q.isFullyDepletedInactive &&
          q.availableActiveQty > 1e-6) {
        unreturnedBorrowed++;
      }
      if (q.returnChecklistQty > 1e-6 && !q.isVerifiedHomeComplete) {
        unverifiedReturn++;
        if (item.priority == 'essential') unverifiedEssential++;
      }
    }

    final incompleteCheckpoints = checkpoints.where((c) => c.completedAt == null).length;
    final pendingTasks = tasks.where((t) => !t.isCompleted).length;

    return JourneyCompletionCheck(
      unverifiedEssentialCount: unverifiedEssential,
      lostItemCount: lostCount,
      lentItemCount: lentCount,
      unreturnedBorrowedCount: unreturnedBorrowed,
      incompleteCheckpointCount: incompleteCheckpoints,
      unverifiedReturnCount: unverifiedReturn,
      pendingImportantTaskCount: pendingTasks,
    );
  }

  // --------------------------------------------------------------------------
  // DESTINATIONS & COMPANIONS
  // --------------------------------------------------------------------------

  Stream<List<JourneyDestination>> watchDestinations(String journeyId) {
    return (db.select(db.journeyDestinations)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Future<void> addDestination({
    required String journeyId,
    required String name,
    String? accommodation,
    DateTime? arrivalAt,
    DateTime? departureAt,
    String? notes,
  }) async {
    final now = DateTime.now().toUtc();
    final existing = await (db.select(db.journeyDestinations)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    await db.into(db.journeyDestinations).insert(
          JourneyDestinationsCompanion.insert(
            id: _uuid.v4(),
            journeyId: journeyId,
            name: name.trim(),
            accommodation: Value(accommodation?.trim()),
            arrivalAt: Value(arrivalAt?.toUtc()),
            departureAt: Value(departureAt?.toUtc()),
            notes: Value(notes?.trim()),
            sortOrder: Value(existing.length),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> deleteDestination(String id) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.journeyDestinations)..where((t) => t.id.equals(id))).write(
      JourneyDestinationsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Stream<List<TravelCompanion>> watchCompanions(String journeyId) {
    return (db.select(db.travelCompanions)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .watch();
  }

  Future<void> addCompanion({
    required String journeyId,
    required String name,
    String? email,
    String? phone,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.travelCompanions).insert(
          TravelCompanionsCompanion.insert(
            id: _uuid.v4(),
            journeyId: journeyId,
            name: name.trim(),
            email: Value(email?.trim()),
            phone: Value(phone?.trim()),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  // --------------------------------------------------------------------------
  // CATEGORIES
  // --------------------------------------------------------------------------

  Stream<List<Category>> watchCategories() {
    return (db.select(db.categories)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<String> createCategory({
    required String name,
    String iconKey = 'category',
    String colorHex = '#00A8E8',
  }) async {
    final now = DateTime.now().toUtc();
    final id = 'cat_${_uuid.v4().substring(0, 8)}';
    final count = (await (db.select(db.categories)..where((t) => t.deletedAt.isNull())).get()).length;
    await db.into(db.categories).insert(
          CategoriesCompanion.insert(
            id: id,
            name: name.trim(),
            iconKey: Value(iconKey),
            colorHex: Value(colorHex),
            sortOrder: Value(count + 1),
            isDefault: const Value(false),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  // --------------------------------------------------------------------------
  // UNIFIED JOURNEY ITEMS & LIFECYCLE EVENTS
  // --------------------------------------------------------------------------

  Stream<List<JourneyItem>> watchJourneyItems(String journeyId) {
    return (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([
            (t) => OrderingTerm.asc(t.sortOrder),
            (t) => OrderingTerm.asc(t.createdAt),
          ]))
        .watch();
  }

  Stream<List<InventoryEvent>> watchItemEvents(String journeyItemId) {
    return (db.select(db.inventoryEvents)
          ..where((t) => t.journeyItemId.equals(journeyItemId))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .watch();
  }

  Stream<List<InventoryEvent>> watchJourneyEvents(String journeyId) {
    return (db.select(db.inventoryEvents)
          ..where((t) => t.journeyId.equals(journeyId))
          ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
        .watch();
  }

  Future<String> addPackingItem({
    required String journeyId,
    required String name,
    String? categoryId,
    double quantity = 1.0,
    String unit = 'pieces',
    String itemType = 'reusable',
    String priority = 'normal',
    String returnRequirement = 'must_return',
    bool isLastMinute = false,
    String ownerType = 'self',
    String? ownerName,
    String? bagId,
    String? compartmentId,
    List<({String bagId, String? compartmentId, double quantity})>? bagSplits,
    double? unitWeightGrams,
    String? description,
    String? notes,
    String? libraryItemId,
    String? photoPath,
    List<String> tags = const [],
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();

    await db.transaction(() async {
      await db.into(db.journeyItems).insert(
            JourneyItemsCompanion.insert(
              id: id,
              journeyId: journeyId,
              name: name.trim(),
              categoryId: Value(categoryId ?? 'cat_misc'),
              unit: Value(unit),
              itemType: Value(itemType),
              priority: Value(priority),
              source: const Value('home'),
              returnRequirement: Value(returnRequirement),
              ownerType: Value(ownerType),
              ownerName: Value(ownerName?.trim()),
              isLastMinute: Value(isLastMinute),
              plannedQty: Value(math.max(0.001, quantity)),
              unitWeightGrams: Value(unitWeightGrams),
              description: Value(description?.trim()),
              notes: Value(notes?.trim()),
              tagsJson: Value(jsonEncode(tags)),
              libraryItemId: Value(libraryItemId),
              photoPath: Value(photoPath),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final splitsToInsert = (bagSplits != null && bagSplits.isNotEmpty)
          ? bagSplits
          : (bagId != null
              ? [(bagId: bagId, compartmentId: compartmentId, quantity: math.max(0.001, quantity))]
              : const <({String bagId, String? compartmentId, double quantity})>[]);

      for (final split in splitsToInsert) {
        if (split.quantity <= 0) continue;
        await db.into(db.itemAllocations).insert(
              ItemAllocationsCompanion.insert(
                id: _uuid.v4(),
                journeyItemId: id,
                bagId: split.bagId,
                compartmentId: Value(split.compartmentId),
                quantity: Value(math.max(0.001, split.quantity)),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: journeyId,
              journeyItemId: id,
              eventType: 'created',
              quantityDelta: Value(quantity),
              note: Value('Added to packing list (${formatQty(quantity, unit)})'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );
    });

    return id;
  }

  /// Adds an item acquired during travel (purchased, gift, borrowed, complimentary, souvenir, etc.).
  Future<String> addOnTheGoItem({
    required String journeyId,
    required String name,
    required String source,
    String? categoryId,
    double quantity = 1.0,
    String unit = 'pieces',
    String itemType = 'reusable',
    String priority = 'normal',
    String returnRequirement = 'must_return',
    String ownerType = 'self',
    String? ownerName,
    double? purchasePrice,
    String? currency,
    String? purchaseLocation,
    String? merchant,
    String? receiptPath,
    String? photoPath,
    String? bagId,
    String? compartmentId,
    List<({String bagId, String? compartmentId, double quantity})>? bagSplits,
    double? unitWeightGrams,
    String? notes,
    bool recordExpense = false,
  }) async {
    final now = DateTime.now().toUtc();
    final safeQty = math.max(0.001, quantity);
    final id = _uuid.v4();

    await db.transaction(() async {
      // Check if an existing item with same name, unit, and non-deleted state can receive added qty?
      // To preserve per-acquisition metadata cleanly while allowing optional grouping in UI,
      // create a linked item or update if explicitly merging. Here we create the acquisition item cleanly.
      await db.into(db.journeyItems).insert(
            JourneyItemsCompanion.insert(
              id: id,
              journeyId: journeyId,
              name: name.trim(),
              categoryId: Value(categoryId ?? (source == 'food_drink' ? 'cat_food' : 'cat_souvenirs')),
              unit: Value(unit),
              itemType: Value(itemType),
              priority: Value(priority),
              source: Value(source),
              returnRequirement: Value(returnRequirement),
              ownerType: Value(source == 'borrowed' ? 'other' : ownerType),
              ownerName: Value(ownerName?.trim()),
              plannedQty: const Value(0.0),
              packedOutboundQty: const Value(0.0),
              acquiredQty: Value(safeQty),
              purchasePrice: Value(purchasePrice),
              currency: Value(currency),
              acquiredAt: Value(now),
              purchaseLocation: Value(purchaseLocation?.trim()),
              merchant: Value(merchant?.trim()),
              receiptPath: Value(receiptPath),
              photoPath: Value(photoPath),
              unitWeightGrams: Value(unitWeightGrams),
              notes: Value(notes?.trim()),
              createdAt: now,
              updatedAt: now,
            ),
          );

      final splitsToInsert = (bagSplits != null && bagSplits.isNotEmpty)
          ? bagSplits
          : (bagId != null
              ? [(bagId: bagId, compartmentId: compartmentId, quantity: safeQty)]
              : const <({String bagId, String? compartmentId, double quantity})>[]);

      for (final split in splitsToInsert) {
        if (split.quantity <= 0) continue;
        await db.into(db.itemAllocations).insert(
              ItemAllocationsCompanion.insert(
                id: _uuid.v4(),
                journeyItemId: id,
                bagId: split.bagId,
                compartmentId: Value(split.compartmentId),
                quantity: Value(math.max(0.001, split.quantity)),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      if (source == 'borrowed') {
        await db.into(db.borrowRecords).insert(
              BorrowRecordsCompanion.insert(
                id: _uuid.v4(),
                journeyId: journeyId,
                journeyItemId: id,
                direction: 'borrowed_from_other',
                personName: (ownerName?.trim().isNotEmpty ?? false) ? ownerName!.trim() : 'Someone',
                quantity: Value(safeQty),
                currentHolder: const Value('Me'),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: journeyId,
              journeyItemId: id,
              eventType: 'acquired',
              quantityDelta: Value(safeQty),
              note: Value('Acquired ($source): ${formatQty(safeQty, unit)}'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );

      if (recordExpense && purchasePrice != null && purchasePrice > 0) {
        final journey = await (db.select(db.journeys)..where((t) => t.id.equals(journeyId))).getSingleOrNull();
        await db.into(db.expenses).insert(
              ExpensesCompanion.insert(
                id: _uuid.v4(),
                journeyId: journeyId,
                title: name.trim(),
                category: Value(source == 'food_drink' ? 'Food & Drinks' : 'Shopping'),
                phase: const Value('during_travel'),
                amount: purchasePrice,
                quantity: Value(safeQty),
                unitPrice: Value(purchasePrice / safeQty),
                currency: Value(currency ?? journey?.currency ?? 'INR'),
                merchant: Value(merchant?.trim()),
                receiptPath: Value(receiptPath),
                linkedJourneyItemId: Value(id),
                spentAt: now,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
    });

    return id;
  }

  /// Adds additional acquired quantity to an EXISTING item (e.g., 5 packets of noodles from home + 3 purchased during trip).
  Future<void> acquireMoreOnExistingItem({
    required String journeyItemId,
    required double additionalQty,
    String? note,
    double? purchasePrice,
    String? currency,
    String? merchant,
    bool recordExpense = false,
  }) async {
    if (additionalQty <= 0) return;
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final now = DateTime.now().toUtc();
    final beforeJson = _itemQuantitiesJson(item);
    final newAcquired = item.acquiredQty + additionalQty;

    await db.transaction(() async {
      await (db.update(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).write(
        JourneyItemsCompanion(
          acquiredQty: Value(newAcquired),
          acquiredAt: Value(now),
          version: Value(item.version + 1),
          updatedAt: Value(now),
        ),
      );
      final updated = item.copyWith(acquiredQty: newAcquired);
      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: item.journeyId,
              journeyItemId: item.id,
              eventType: 'acquired',
              quantityDelta: Value(additionalQty),
              beforeSnapshotJson: Value(beforeJson),
              afterSnapshotJson: Value(_itemQuantitiesJson(updated)),
              note: Value(note ?? 'Acquired +${formatQty(additionalQty, item.unit)} during trip'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );

      if (recordExpense && purchasePrice != null && purchasePrice > 0) {
        final journey = await (db.select(db.journeys)..where((t) => t.id.equals(item.journeyId))).getSingleOrNull();
        await db.into(db.expenses).insert(
              ExpensesCompanion.insert(
                id: _uuid.v4(),
                journeyId: item.journeyId,
                title: '${item.name} (+${formatQty(additionalQty, item.unit)})',
                category: const Value('Shopping'),
                phase: const Value('during_travel'),
                amount: purchasePrice,
                quantity: Value(additionalQty),
                unitPrice: Value(purchasePrice / additionalQty),
                currency: Value(currency ?? journey?.currency ?? 'INR'),
                merchant: Value(merchant?.trim()),
                linkedJourneyItemId: Value(item.id),
                spentAt: now,
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
    });
  }

  /// Sets outbound packed quantity for a Packing List item.
  Future<void> setOutboundPackedQty({
    required String journeyItemId,
    required double packedQty,
    String? note,
  }) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final clamped = math.max(0.0, math.min(packedQty, item.plannedQty));
    if ((clamped - item.packedOutboundQty).abs() < 1e-6) return;

    final now = DateTime.now().toUtc();
    final beforeJson = _itemQuantitiesJson(item);
    final delta = clamped - item.packedOutboundQty;

    await db.transaction(() async {
      await (db.update(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).write(
        JourneyItemsCompanion(
          packedOutboundQty: Value(clamped),
          version: Value(item.version + 1),
          updatedAt: Value(now),
        ),
      );
      final updated = item.copyWith(packedOutboundQty: clamped);
      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: item.journeyId,
              journeyItemId: item.id,
              eventType: delta >= 0 ? 'packed_outbound' : 'unpacked_outbound',
              quantityDelta: Value(delta),
              beforeSnapshotJson: Value(beforeJson),
              afterSnapshotJson: Value(_itemQuantitiesJson(updated)),
              note: Value(note ?? (delta >= 0 ? 'Packed ${formatQty(clamped, item.unit)} for departure' : 'Unpacked ${formatQty(-delta, item.unit)}')),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );
    });
  }

  Future<void> toggleOutboundPacked(String journeyItemId) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final target = item.quantities.isOutboundFullyPacked ? 0.0 : item.plannedQty;
    await setOutboundPackedQty(journeyItemId: journeyItemId, packedQty: target);
  }

  Future<void> bulkSetOutboundPacked(List<String> itemIds, bool packed) async {
    for (final id in itemIds) {
      final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (item == null) continue;
      await setOutboundPackedQty(
        journeyItemId: id,
        packedQty: packed ? item.plannedQty : 0.0,
      );
    }
  }

  /// Sets Return Checklist "packed for return" quantity (completely independent from outbound!).
  Future<void> setReturnPackedQty({
    required String journeyItemId,
    required double packedReturnQty,
    String? note,
  }) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final maxReturn = item.quantities.returnChecklistQty;
    final clamped = math.max(0.0, math.min(packedReturnQty, maxReturn));
    final now = DateTime.now().toUtc();
    final beforeJson = _itemQuantitiesJson(item);

    await db.transaction(() async {
      await (db.update(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).write(
        JourneyItemsCompanion(
          packedReturnQty: Value(clamped),
          version: Value(item.version + 1),
          updatedAt: Value(now),
        ),
      );
      final updated = item.copyWith(packedReturnQty: clamped);
      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: item.journeyId,
              journeyItemId: item.id,
              eventType: 'packed_return',
              quantityDelta: Value(clamped - item.packedReturnQty),
              beforeSnapshotJson: Value(beforeJson),
              afterSnapshotJson: Value(_itemQuantitiesJson(updated)),
              note: Value(note ?? 'Packed ${formatQty(clamped, item.unit)} for return journey'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );
    });
  }

  Future<void> toggleReturnPacked(String journeyItemId) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final q = item.quantities;
    final target = q.isReturnFullyPacked ? 0.0 : q.returnChecklistQty;
    await setReturnPackedQty(journeyItemId: journeyItemId, packedReturnQty: target);
  }

  /// Sets final "verified after arriving home" quantity (independent from packed for return!).
  Future<void> setVerifiedHomeQty({
    required String journeyItemId,
    required double verifiedHomeQty,
    String? note,
  }) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final maxReturn = item.quantities.returnChecklistQty;
    final clamped = math.max(0.0, math.min(verifiedHomeQty, maxReturn));
    final now = DateTime.now().toUtc();
    final beforeJson = _itemQuantitiesJson(item);

    await db.transaction(() async {
      await (db.update(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).write(
        JourneyItemsCompanion(
          verifiedHomeQty: Value(clamped),
          version: Value(item.version + 1),
          updatedAt: Value(now),
        ),
      );
      final updated = item.copyWith(verifiedHomeQty: clamped);
      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: item.journeyId,
              journeyItemId: item.id,
              eventType: 'verified_home',
              quantityDelta: Value(clamped - item.verifiedHomeQty),
              beforeSnapshotJson: Value(beforeJson),
              afterSnapshotJson: Value(_itemQuantitiesJson(updated)),
              note: Value(note ?? 'Verified ${formatQty(clamped, item.unit)} safely home'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );
    });
  }

  Future<void> toggleVerifiedHome(String journeyItemId) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final q = item.quantities;
    final target = q.isVerifiedHomeComplete ? 0.0 : q.returnChecklistQty;
    await setVerifiedHomeQty(journeyItemId: journeyItemId, verifiedHomeQty: target);
  }

  /// Applies a lifecycle disposition action (consumed, discarded, gifted, left_behind,
  /// returned_to_owner, lent, recovered_from_borrower, lost, recovered, damaged)
  /// with strict non-negative validation and returns the created Event ID for instant Undo.
  Future<String> applyDisposition({
    required String journeyItemId,
    required String action,
    required double delta,
    String? personName,
    DateTime? expectedReturnAt,
    String? note,
  }) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final currentQ = item.quantities;
    final validation = InventoryValidator.validateDisposition(
      current: currentQ,
      action: action,
      delta: delta,
    );
    if (!validation.isValid) {
      throw StateError(validation.errorMessage!);
    }

    final now = DateTime.now().toUtc();
    final beforeJson = _itemQuantitiesJson(item);
    final eventId = _uuid.v4();

    double consumed = item.consumedQty;
    double discarded = item.discardedQty;
    double gifted = item.giftedQty;
    double leftBehind = item.leftBehindQty;
    double returnedToOwner = item.returnedToOwnerQty;
    double lost = item.lostQty;
    double damaged = item.damagedQty;
    double lent = item.lentQty;

    switch (action) {
      case 'consumed':
        consumed += delta;
      case 'discarded':
        discarded += delta;
      case 'gifted':
        gifted += delta;
      case 'left_behind':
        leftBehind += delta;
      case 'returned_to_owner':
        returnedToOwner += delta;
      case 'lost':
        lost += delta;
      case 'recovered':
        lost = math.max(0.0, lost - delta);
      case 'lent':
        lent += delta;
      case 'recovered_from_borrower':
        lent = math.max(0.0, lent - delta);
      case 'damaged':
        damaged += delta;
      default:
        throw ArgumentError('Unsupported lifecycle action: $action');
    }

    // Clamp packedReturnQty and verifiedHomeQty so they never exceed new active return qty
    final nextQuantities = InventoryQuantities(
      plannedQty: item.plannedQty,
      packedOutboundQty: item.packedOutboundQty,
      acquiredQty: item.acquiredQty,
      consumedQty: consumed,
      discardedQty: discarded,
      giftedQty: gifted,
      leftBehindQty: leftBehind,
      returnedToOwnerQty: returnedToOwner,
      lostQty: lost,
      damagedQty: damaged,
      lentQty: lent,
      packedReturnQty: item.packedReturnQty,
      verifiedHomeQty: item.verifiedHomeQty,
      source: item.source,
      returnRequirement: item.returnRequirement,
    );
    final maxRet = nextQuantities.returnChecklistQty;
    final nextPackedReturn = math.min(item.packedReturnQty, maxRet);
    final nextVerifiedHome = math.min(item.verifiedHomeQty, maxRet);

    final updated = item.copyWith(
      consumedQty: consumed,
      discardedQty: discarded,
      giftedQty: gifted,
      leftBehindQty: leftBehind,
      returnedToOwnerQty: returnedToOwner,
      lostQty: lost,
      damagedQty: damaged,
      lentQty: lent,
      packedReturnQty: nextPackedReturn,
      verifiedHomeQty: nextVerifiedHome,
    );

    await db.transaction(() async {
      await (db.update(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).write(
        JourneyItemsCompanion(
          consumedQty: Value(consumed),
          discardedQty: Value(discarded),
          giftedQty: Value(gifted),
          leftBehindQty: Value(leftBehind),
          returnedToOwnerQty: Value(returnedToOwner),
          lostQty: Value(lost),
          damagedQty: Value(damaged),
          lentQty: Value(lent),
          packedReturnQty: Value(nextPackedReturn),
          verifiedHomeQty: Value(nextVerifiedHome),
          version: Value(item.version + 1),
          updatedAt: Value(now),
        ),
      );

      if (action == 'lent') {
        await db.into(db.borrowRecords).insert(
              BorrowRecordsCompanion.insert(
                id: _uuid.v4(),
                journeyId: item.journeyId,
                journeyItemId: item.id,
                direction: 'lent_to_other',
                personName: (personName?.trim().isNotEmpty ?? false) ? personName!.trim() : 'Companion',
                quantity: Value(delta),
                expectedReturnAt: Value(expectedReturnAt?.toUtc()),
                currentHolder: Value(personName?.trim()),
                notes: Value(note?.trim()),
                createdAt: now,
                updatedAt: now,
              ),
            );
      } else if (action == 'recovered_from_borrower' || action == 'returned_to_owner') {
        final targetDir = action == 'recovered_from_borrower' ? 'lent_to_other' : 'borrowed_from_other';
        final records = await (db.select(db.borrowRecords)
              ..where((t) =>
                  t.journeyItemId.equals(item.id) &
                  t.direction.equals(targetDir) &
                  t.isSettled.equals(false) &
                  t.deletedAt.isNull()))
            .get();
        var rem = delta;
        for (final rec in records) {
          if (rem <= 1e-6) break;
          if (rec.quantity <= rem + 1e-6) {
            await (db.update(db.borrowRecords)..where((t) => t.id.equals(rec.id))).write(
              BorrowRecordsCompanion(
                isSettled: const Value(true),
                settledAt: Value(now),
                updatedAt: Value(now),
              ),
            );
            rem -= rec.quantity;
          }
        }
      }

      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: eventId,
              journeyId: item.journeyId,
              journeyItemId: item.id,
              eventType: action,
              quantityDelta: Value(delta),
              beforeSnapshotJson: Value(beforeJson),
              afterSnapshotJson: Value(_itemQuantitiesJson(updated)),
              note: Value(note ?? '${action.replaceAll('_', ' ')}: ${formatQty(delta, item.unit)}'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );
    });

    return eventId;
  }

  /// Reverses a previous inventory event safely by reverting its delta on the affected field
  /// so subsequent independent actions on other fields (e.g., discard after consume) are preserved.
  Future<void> undoEvent(String eventId) async {
    final ev = await (db.select(db.inventoryEvents)..where((t) => t.id.equals(eventId))).getSingleOrNull();
    if (ev == null || ev.isReversed) return;
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(ev.journeyItemId))).getSingleOrNull();
    if (item == null) return;

    final now = DateTime.now().toUtc();
    final delta = ev.quantityDelta;
    final beforeJson = _itemQuantitiesJson(item);

    double planned = item.plannedQty;
    double packedOut = item.packedOutboundQty;
    double acquired = item.acquiredQty;
    double consumed = item.consumedQty;
    double discarded = item.discardedQty;
    double gifted = item.giftedQty;
    double leftBehind = item.leftBehindQty;
    double returnedOwner = item.returnedToOwnerQty;
    double lost = item.lostQty;
    double damaged = item.damagedQty;
    double lent = item.lentQty;
    double packedRet = item.packedReturnQty;
    double verifiedHome = item.verifiedHomeQty;

    switch (ev.eventType) {
      case 'consumed':
        consumed = math.max(0.0, consumed - delta);
      case 'discarded':
        discarded = math.max(0.0, discarded - delta);
      case 'gifted':
        gifted = math.max(0.0, gifted - delta);
      case 'left_behind':
        leftBehind = math.max(0.0, leftBehind - delta);
      case 'returned_to_owner':
        returnedOwner = math.max(0.0, returnedOwner - delta);
      case 'lost':
        lost = math.max(0.0, lost - delta);
      case 'recovered':
        lost = lost + delta;
      case 'damaged':
        damaged = math.max(0.0, damaged - delta);
      case 'lent':
        lent = math.max(0.0, lent - delta);
      case 'recovered_from_borrower':
        lent = lent + delta;
      case 'acquired':
        acquired = math.max(0.0, acquired - delta);
      case 'packed_outbound':
      case 'unpacked_outbound':
        packedOut = math.max(0.0, math.min(planned, packedOut - delta));
      case 'packed_return':
        packedRet = math.max(0.0, packedRet - delta);
      case 'verified_home':
        verifiedHome = math.max(0.0, verifiedHome - delta);
      default:
        if (ev.beforeSnapshotJson != null) {
          final snap = jsonDecode(ev.beforeSnapshotJson!) as Map<String, dynamic>;
          planned = (snap['plannedQty'] as num).toDouble();
          packedOut = (snap['packedOutboundQty'] as num).toDouble();
          acquired = (snap['acquiredQty'] as num).toDouble();
          consumed = (snap['consumedQty'] as num).toDouble();
          discarded = (snap['discardedQty'] as num).toDouble();
          gifted = (snap['giftedQty'] as num).toDouble();
          leftBehind = (snap['leftBehindQty'] as num).toDouble();
          returnedOwner = (snap['returnedToOwnerQty'] as num).toDouble();
          lost = (snap['lostQty'] as num).toDouble();
          damaged = (snap['damagedQty'] as num).toDouble();
          lent = (snap['lentQty'] as num).toDouble();
          packedRet = (snap['packedReturnQty'] as num).toDouble();
          verifiedHome = (snap['verifiedHomeQty'] as num).toDouble();
        }
    }

    final updated = item.copyWith(
      plannedQty: planned,
      packedOutboundQty: packedOut,
      acquiredQty: acquired,
      consumedQty: consumed,
      discardedQty: discarded,
      giftedQty: gifted,
      leftBehindQty: leftBehind,
      returnedToOwnerQty: returnedOwner,
      lostQty: lost,
      damagedQty: damaged,
      lentQty: lent,
      packedReturnQty: packedRet,
      verifiedHomeQty: verifiedHome,
    );

    await db.transaction(() async {
      await (db.update(db.journeyItems)..where((t) => t.id.equals(item.id))).write(
        JourneyItemsCompanion(
          plannedQty: Value(planned),
          packedOutboundQty: Value(packedOut),
          acquiredQty: Value(acquired),
          consumedQty: Value(consumed),
          discardedQty: Value(discarded),
          giftedQty: Value(gifted),
          leftBehindQty: Value(leftBehind),
          returnedToOwnerQty: Value(returnedOwner),
          lostQty: Value(lost),
          damagedQty: Value(damaged),
          lentQty: Value(lent),
          packedReturnQty: Value(packedRet),
          verifiedHomeQty: Value(verifiedHome),
          version: Value(item.version + 1),
          updatedAt: Value(now),
        ),
      );

      await (db.update(db.inventoryEvents)..where((t) => t.id.equals(eventId))).write(
        const InventoryEventsCompanion(isReversed: Value(true)),
      );

      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: item.journeyId,
              journeyItemId: item.id,
              eventType: 'undo',
              quantityDelta: Value(-ev.quantityDelta),
              beforeSnapshotJson: Value(beforeJson),
              afterSnapshotJson: Value(_itemQuantitiesJson(updated)),
              note: Value('Undid ${ev.eventType.replaceAll('_', ' ')}'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );
    });
  }

  Future<void> updateJourneyItem(JourneyItem item) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.journeyItems)..where((t) => t.id.equals(item.id))).write(
      JourneyItemsCompanion(
        name: Value(item.name.trim()),
        categoryId: Value(item.categoryId),
        unit: Value(item.unit),
        itemType: Value(item.itemType),
        priority: Value(item.priority),
        returnRequirement: Value(item.returnRequirement),
        ownerType: Value(item.ownerType),
        ownerName: Value(item.ownerName),
        isLastMinute: Value(item.isLastMinute),
        plannedQty: Value(math.max(0.0, item.plannedQty)),
        unitWeightGrams: Value(item.unitWeightGrams),
        purchasePrice: Value(item.purchasePrice),
        currency: Value(item.currency),
        purchaseLocation: Value(item.purchaseLocation),
        merchant: Value(item.merchant),
        description: Value(item.description),
        notes: Value(item.notes),
        photoPath: Value(item.photoPath),
        receiptPath: Value(item.receiptPath),
        version: Value(item.version + 1),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> permanentlyDeleteItem(String journeyItemId) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).write(
      JourneyItemsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> duplicateItem(String journeyItemId) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingleOrNull();
    if (item == null) return;
    await addPackingItem(
      journeyId: item.journeyId,
      name: '${item.name} (Copy)',
      categoryId: item.categoryId,
      quantity: item.plannedQty > 0 ? item.plannedQty : 1.0,
      unit: item.unit,
      itemType: item.itemType,
      priority: item.priority,
      returnRequirement: item.returnRequirement,
      isLastMinute: item.isLastMinute,
      unitWeightGrams: item.unitWeightGrams,
      notes: item.notes,
    );
  }

  Future<void> bulkUpdateCategory(List<String> itemIds, String categoryId) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.journeyItems)..where((t) => t.id.isIn(itemIds))).write(
      JourneyItemsCompanion(categoryId: Value(categoryId), updatedAt: Value(now)),
    );
  }

  Future<void> bulkDeleteItems(List<String> itemIds) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.journeyItems)..where((t) => t.id.isIn(itemIds))).write(
      JourneyItemsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  String _itemQuantitiesJson(JourneyItem item) {
    return jsonEncode({
      'plannedQty': item.plannedQty,
      'packedOutboundQty': item.packedOutboundQty,
      'acquiredQty': item.acquiredQty,
      'consumedQty': item.consumedQty,
      'discardedQty': item.discardedQty,
      'giftedQty': item.giftedQty,
      'leftBehindQty': item.leftBehindQty,
      'returnedToOwnerQty': item.returnedToOwnerQty,
      'lostQty': item.lostQty,
      'damagedQty': item.damagedQty,
      'lentQty': item.lentQty,
      'packedReturnQty': item.packedReturnQty,
      'verifiedHomeQty': item.verifiedHomeQty,
    });
  }

  // --------------------------------------------------------------------------
  // LUGGAGE, COMPARTMENTS & QUANTITY SPLITTING
  // --------------------------------------------------------------------------

  Stream<List<Bag>> watchBags(String journeyId) {
    return (db.select(db.bags)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Stream<List<Compartment>> watchCompartmentsForBag(String bagId) {
    return (db.select(db.compartments)
          ..where((t) => t.bagId.equals(bagId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .watch();
  }

  Stream<List<Compartment>> watchJourneyCompartments(String journeyId) {
    final query = db.select(db.compartments).join([
      innerJoin(db.bags, db.bags.id.equalsExp(db.compartments.bagId)),
    ])
      ..where(db.bags.journeyId.equals(journeyId) &
          db.bags.deletedAt.isNull() &
          db.compartments.deletedAt.isNull())
      ..orderBy([OrderingTerm.asc(db.compartments.sortOrder)]);

    return query.watch().map((rows) => rows.map((r) => r.readTable(db.compartments)).toList());
  }

  Stream<List<ItemAllocation>> watchJourneyAllocations(String journeyId) {
    final query = db.select(db.itemAllocations).join([
      innerJoin(db.bags, db.bags.id.equalsExp(db.itemAllocations.bagId)),
    ])
      ..where(db.bags.journeyId.equals(journeyId) &
          db.bags.deletedAt.isNull() &
          db.itemAllocations.deletedAt.isNull());

    return query.watch().map((rows) => rows.map((r) => r.readTable(db.itemAllocations)).toList());
  }

  Future<String> createBag({
    required String journeyId,
    required String name,
    String bagType = 'Backpack',
    double? emptyWeightGrams,
    double? maxWeightGrams,
    bool isCabin = true,
    String ownership = 'owned',
    String? ownerName,
    List<String> initialCompartments = const [],
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await db.transaction(() async {
      await db.into(db.bags).insert(
            BagsCompanion.insert(
              id: id,
              journeyId: journeyId,
              name: name.trim(),
              bagType: Value(bagType),
              emptyWeightGrams: Value(emptyWeightGrams),
              maxWeightGrams: Value(maxWeightGrams),
              isCabin: Value(isCabin),
              ownership: Value(ownership),
              ownerName: Value(ownerName?.trim()),
              qrToken: 'TC-BAG-$id',
              createdAt: now,
              updatedAt: now,
            ),
          );
      for (var i = 0; i < initialCompartments.length; i++) {
        final compName = initialCompartments[i].trim();
        if (compName.isEmpty) continue;
        await db.into(db.compartments).insert(
              CompartmentsCompanion.insert(
                id: _uuid.v4(),
                bagId: id,
                name: compName,
                sortOrder: Value(i),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
    });
    return id;
  }

  Future<void> addCompartment({required String bagId, required String name}) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final now = DateTime.now().toUtc();
    await db.into(db.compartments).insert(
          CompartmentsCompanion.insert(
            id: _uuid.v4(),
            bagId: bagId,
            name: clean,
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> updateBag({
    required String bagId,
    required String name,
    String? bagType,
    double? emptyWeightGrams,
    double? maxWeightGrams,
    bool? isCabin,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final now = DateTime.now().toUtc();
    await (db.update(db.bags)..where((t) => t.id.equals(bagId))).write(
      BagsCompanion(
        name: Value(clean),
        bagType: bagType != null ? Value(bagType) : const Value.absent(),
        emptyWeightGrams: Value(emptyWeightGrams),
        maxWeightGrams: Value(maxWeightGrams),
        isCabin: isCabin != null ? Value(isCabin) : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deleteBag(String bagId) async {
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await (db.update(db.itemAllocations)
            ..where((t) => t.bagId.equals(bagId) & t.deletedAt.isNull()))
          .write(ItemAllocationsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (db.update(db.compartments)
            ..where((t) => t.bagId.equals(bagId) & t.deletedAt.isNull()))
          .write(CompartmentsCompanion(deletedAt: Value(now), updatedAt: Value(now)));
      await (db.update(db.bags)..where((t) => t.id.equals(bagId))).write(
        BagsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
    });
  }

  Future<void> updateCompartment({required String compartmentId, required String name}) async {
    final clean = name.trim();
    if (clean.isEmpty) return;
    final now = DateTime.now().toUtc();
    await (db.update(db.compartments)..where((t) => t.id.equals(compartmentId))).write(
      CompartmentsCompanion(name: Value(clean), updatedAt: Value(now)),
    );
  }

  Future<void> deleteCompartment(String compartmentId) async {
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await (db.update(db.itemAllocations)
            ..where((t) => t.compartmentId.equals(compartmentId) & t.deletedAt.isNull()))
          .write(ItemAllocationsCompanion(compartmentId: const Value(null), updatedAt: Value(now)));
      await (db.update(db.compartments)..where((t) => t.id.equals(compartmentId))).write(
        CompartmentsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
    });
  }

  Future<void> assignItemToBag({
    required String journeyItemId,
    required String bagId,
    String? compartmentId,
    required double quantity,
  }) async {
    final safeQty = math.max(0.001, quantity);
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      final existing = await (db.select(db.itemAllocations)
            ..where((t) =>
                t.journeyItemId.equals(journeyItemId) &
                t.bagId.equals(bagId) &
                (compartmentId == null
                    ? t.compartmentId.isNull()
                    : t.compartmentId.equals(compartmentId)) &
                t.deletedAt.isNull()))
          .getSingleOrNull();
      if (existing != null) {
        await (db.update(db.itemAllocations)..where((t) => t.id.equals(existing.id))).write(
          ItemAllocationsCompanion(quantity: Value(safeQty), updatedAt: Value(now)),
        );
      } else {
        await db.into(db.itemAllocations).insert(
              ItemAllocationsCompanion.insert(
                id: _uuid.v4(),
                journeyItemId: journeyItemId,
                bagId: bagId,
                compartmentId: Value(compartmentId),
                quantity: Value(safeQty),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
    });
  }

  Future<void> updateAllocation({
    required String allocationId,
    required String bagId,
    String? compartmentId,
    required double quantity,
  }) async {
    final safeQty = math.max(0.001, quantity);
    final now = DateTime.now().toUtc();
    await (db.update(db.itemAllocations)..where((t) => t.id.equals(allocationId))).write(
      ItemAllocationsCompanion(
        bagId: Value(bagId),
        compartmentId: Value(compartmentId),
        quantity: Value(safeQty),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> deleteAllocation(String allocationId) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.itemAllocations)..where((t) => t.id.equals(allocationId))).write(
      ItemAllocationsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> updateBagStatus(String bagId, String status) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.bags)..where((t) => t.id.equals(bagId))).write(
      BagsCompanion(status: Value(status), updatedAt: Value(now)),
    );
  }

  /// Replaces an item's bag/compartment allocations (e.g., 2 pairs in Backpack, 2 pairs in Suitcase).
  Future<void> setItemAllocations({
    required String journeyItemId,
    required List<({String bagId, String? compartmentId, double quantity})> splits,
  }) async {
    final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(journeyItemId))).getSingle();
    final now = DateTime.now().toUtc();

    await db.transaction(() async {
      await (db.update(db.itemAllocations)
            ..where((t) => t.journeyItemId.equals(journeyItemId) & t.deletedAt.isNull()))
          .write(ItemAllocationsCompanion(deletedAt: Value(now), updatedAt: Value(now)));

      for (final split in splits) {
        if (split.quantity <= 0) continue;
        await db.into(db.itemAllocations).insert(
              ItemAllocationsCompanion.insert(
                id: _uuid.v4(),
                journeyItemId: journeyItemId,
                bagId: split.bagId,
                compartmentId: Value(split.compartmentId),
                quantity: Value(split.quantity),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }

      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: item.journeyId,
              journeyItemId: journeyItemId,
              eventType: 'bag_transfer',
              quantityDelta: const Value(0.0),
              note: Value('Updated bag allocation across ${splits.length} container(s)'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );
    });
  }

  Future<void> bulkAssignBag(List<String> itemIds, String bagId, {String? compartmentId}) async {
    for (final id in itemIds) {
      final item = await (db.select(db.journeyItems)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (item == null) continue;
      final qty = item.quantities.availableActiveQty > 0
          ? item.quantities.availableActiveQty
          : item.plannedQty;
      await setItemAllocations(
        journeyItemId: id,
        splits: [(bagId: bagId, compartmentId: compartmentId, quantity: math.max(1.0, qty))],
      );
    }
  }

  List<BagWeightSummary> computeBagWeights({
    required List<Bag> bagsList,
    required List<JourneyItem> itemsList,
    required List<ItemAllocation> allocations,
  }) {
    final itemById = {for (final i in itemsList) i.id: i};
    return bagsList.map((bag) {
      final bagAllocs = allocations.where((a) => a.bagId == bag.id && a.deletedAt == null).toList();
      var contentsGrams = 0.0;
      var unknownCount = 0;
      var unitCount = 0.0;
      for (final alloc in bagAllocs) {
        final item = itemById[alloc.journeyItemId];
        if (item == null || item.deletedAt != null) continue;
        unitCount += alloc.quantity;
        if (item.unitWeightGrams == null) {
          unknownCount++;
        } else {
          contentsGrams += item.unitWeightGrams! * alloc.quantity;
        }
      }
      final empty = bag.emptyWeightGrams ?? 0.0;
      return BagWeightSummary(
        bag: bag,
        emptyGrams: empty,
        contentsGrams: contentsGrams,
        totalGrams: empty + contentsGrams,
        unknownWeightItemCount: unknownCount,
        allocatedEntryCount: bagAllocs.length,
        allocatedUnitCount: unitCount,
      );
    }).toList();
  }

  // --------------------------------------------------------------------------
  // MULTI-DESTINATION CHECKPOINTS (Independent Historical Snapshots)
  // --------------------------------------------------------------------------

  Stream<List<Checkpoint>> watchCheckpoints(String journeyId) {
    return (db.select(db.checkpoints)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder), (t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Stream<List<CheckpointVerification>> watchCheckpointVerifications(String checkpointId) {
    return (db.select(db.checkpointVerifications)
          ..where((t) => t.checkpointId.equals(checkpointId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.itemNameSnapshot)]))
        .watch();
  }

  /// Resolves active items and their expected quantity for a checkpoint.
  /// For selective (fresh-up) stops with selected bags, expected quantity reflects
  /// the split allocation inside those opened bags (capped at availableActiveQty)
  /// rather than the item's full quantity across unopened suitcases.
  Future<List<({JourneyItem item, double expectedQty})>> _resolveCheckpointTargets({
    required String journeyId,
    required SelectiveCheckpointScope scope,
  }) async {
    final items = await (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    final active = items.where((i) => i.quantities.availableActiveQty > 1e-6).toList();
    if (!scope.isSelective) {
      return active.map((i) => (item: i, expectedQty: i.quantities.availableActiveQty)).toList();
    }

    final bagSet = scope.bagIds.toSet();
    final itemSet = scope.itemIds.toSet();
    final splitQtyByItem = <String, double>{};
    if (bagSet.isNotEmpty) {
      final allocs = await (db.select(db.itemAllocations)
            ..where((t) => t.bagId.isIn(bagSet.toList()) & t.deletedAt.isNull()))
          .get();
      for (final a in allocs) {
        splitQtyByItem[a.journeyItemId] = (splitQtyByItem[a.journeyItemId] ?? 0.0) + a.quantity;
      }
    }

    final targets = <({JourneyItem item, double expectedQty})>[];
    for (final item in active) {
      final avail = item.quantities.availableActiveQty;
      if (itemSet.contains(item.id)) {
        targets.add((item: item, expectedQty: avail));
      } else if (splitQtyByItem.containsKey(item.id)) {
        final splitQty = math.min(avail, splitQtyByItem[item.id]!);
        if (splitQty > 1e-6) {
          targets.add((item: item, expectedQty: splitQty));
        }
      }
    }
    return targets;
  }

  /// Creates a checkpoint (at the end or inserted at [insertAtIndex] between existing stops)
  /// and snapshots matching active inventory (all items or selective bags/items for fresh-ups).
  Future<String> createCheckpoint({
    required String journeyId,
    required String name,
    String? location,
    String? notes,
    DateTime? scheduledAt,
    int? insertAtIndex,
    List<String> selectiveBagIds = const [],
    List<String> selectiveItemIds = const [],
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final serializedNotes = SelectiveCheckpointScope.serialize(
      displayNotes: notes,
      bagIds: selectiveBagIds,
      itemIds: selectiveItemIds,
    );
    final scope = SelectiveCheckpointScope(
      bagIds: selectiveBagIds,
      itemIds: selectiveItemIds,
      displayNotes: notes?.trim(),
    );

    await db.transaction(() async {
      final existing = await (db.select(db.checkpoints)
            ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
          .get();

      final targetOrder = insertAtIndex != null
          ? insertAtIndex.clamp(0, existing.length)
          : existing.length;

      // Shift subsequent checkpoints down when inserting in between
      for (final cp in existing) {
        if (cp.sortOrder >= targetOrder) {
          await (db.update(db.checkpoints)..where((t) => t.id.equals(cp.id))).write(
            CheckpointsCompanion(
              sortOrder: Value(cp.sortOrder + 1),
              updatedAt: Value(now),
            ),
          );
        }
      }

      final targets = await _resolveCheckpointTargets(journeyId: journeyId, scope: scope);

      await db.into(db.checkpoints).insert(
            CheckpointsCompanion.insert(
              id: id,
              journeyId: journeyId,
              name: name.trim(),
              location: Value(location?.trim()),
              notes: Value(serializedNotes),
              scheduledAt: Value(scheduledAt?.toUtc()),
              totalExpectedItemsSnapshot: Value(targets.length),
              verifiedItemsSnapshot: const Value(0),
              missingItemsSnapshot: const Value(0),
              sortOrder: Value(targetOrder),
              createdAt: now,
              updatedAt: now,
            ),
          );

      for (final target in targets) {
        final expectedQty = target.expectedQty;
        if (expectedQty <= 1e-6) continue;
        await db.into(db.checkpointVerifications).insert(
              CheckpointVerificationsCompanion.insert(
                id: _uuid.v4(),
                checkpointId: id,
                journeyItemId: target.item.id,
                itemNameSnapshot: target.item.name,
                expectedQtySnapshot: expectedQty,
                status: const Value('pending'),
                createdAt: now,
                updatedAt: now,
              ),
            );
      }
    });

    return id;
  }

  Future<void> updateCheckpoint({
    required String checkpointId,
    required String name,
    String? location,
    String? notes,
    List<String> selectiveBagIds = const [],
    List<String> selectiveItemIds = const [],
  }) async {
    final cp = await (db.select(db.checkpoints)..where((t) => t.id.equals(checkpointId))).getSingleOrNull();
    if (cp == null) return;
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;
    final parsed = SelectiveCheckpointScope.parse(cp.notes);
    final nextNotes = SelectiveCheckpointScope.serialize(
      displayNotes: notes ?? parsed.displayNotes,
      bagIds: selectiveBagIds,
      itemIds: selectiveItemIds,
    );
    await (db.update(db.checkpoints)..where((t) => t.id.equals(checkpointId))).write(
      CheckpointsCompanion(
        name: Value(cleanName),
        location: Value(location?.trim().isEmpty == true ? null : location?.trim()),
        notes: Value(nextNotes),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    if (cp.completedAt == null) {
      await syncPendingCheckpointItems(checkpointId);
    }
  }

  Future<void> reorderCheckpoints(String journeyId, List<String> orderedIds) async {
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        await (db.update(db.checkpoints)
              ..where((t) => t.id.equals(orderedIds[i]) & t.journeyId.equals(journeyId)))
            .write(CheckpointsCompanion(sortOrder: Value(i), updatedAt: Value(now)));
      }
    });
  }

  Future<void> updateCheckpointSelectiveScope({
    required String checkpointId,
    List<String> selectiveBagIds = const [],
    List<String> selectiveItemIds = const [],
  }) async {
    final cp = await (db.select(db.checkpoints)..where((t) => t.id.equals(checkpointId))).getSingleOrNull();
    if (cp == null || cp.completedAt != null) return;
    final parsed = SelectiveCheckpointScope.parse(cp.notes);
    final nextNotes = SelectiveCheckpointScope.serialize(
      displayNotes: parsed.displayNotes,
      bagIds: selectiveBagIds,
      itemIds: selectiveItemIds,
    );
    await (db.update(db.checkpoints)..where((t) => t.id.equals(checkpointId))).write(
      CheckpointsCompanion(notes: Value(nextNotes), updatedAt: Value(DateTime.now().toUtc())),
    );
    await syncPendingCheckpointItems(checkpointId);
  }

  Future<void> deleteCheckpoint(String checkpointId) async {
    final cp = await (db.select(db.checkpoints)..where((t) => t.id.equals(checkpointId))).getSingleOrNull();
    if (cp == null) return;
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await (db.update(db.checkpoints)..where((t) => t.id.equals(checkpointId))).write(
        CheckpointsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
      );
      final remaining = await (db.select(db.checkpoints)
            ..where((t) => t.journeyId.equals(cp.journeyId) & t.deletedAt.isNull())
            ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
          .get();
      for (var i = 0; i < remaining.length; i++) {
        await (db.update(db.checkpoints)..where((t) => t.id.equals(remaining[i].id))).write(
          CheckpointsCompanion(sortOrder: Value(i), updatedAt: Value(now)),
        );
      }
    });
  }

  Future<void> moveCheckpoint(String checkpointId, int direction) async {
    final cp = await (db.select(db.checkpoints)..where((t) => t.id.equals(checkpointId))).getSingleOrNull();
    if (cp == null) return;
    final list = await (db.select(db.checkpoints)
          ..where((t) => t.journeyId.equals(cp.journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
    final idx = list.indexWhere((c) => c.id == checkpointId);
    final swapIdx = idx + direction;
    if (idx < 0 || swapIdx < 0 || swapIdx >= list.length) return;
    final now = DateTime.now().toUtc();
    await db.transaction(() async {
      await (db.update(db.checkpoints)..where((t) => t.id.equals(list[idx].id))).write(
        CheckpointsCompanion(sortOrder: Value(swapIdx), updatedAt: Value(now)),
      );
      await (db.update(db.checkpoints)..where((t) => t.id.equals(list[swapIdx].id))).write(
        CheckpointsCompanion(sortOrder: Value(idx), updatedAt: Value(now)),
      );
    });
  }

  Future<void> verifyAllRemainingAtCheckpoint(String checkpointId) async {
    final cp = await (db.select(db.checkpoints)..where((t) => t.id.equals(checkpointId))).getSingleOrNull();
    if (cp == null || cp.completedAt != null) return;
    final pending = await (db.select(db.checkpointVerifications)
          ..where((t) =>
              t.checkpointId.equals(checkpointId) &
              t.status.equals('pending') &
              t.deletedAt.isNull()))
        .get();
    for (final v in pending) {
      await setCheckpointVerificationStatus(verificationId: v.id, status: 'verified');
    }
  }

  /// Refreshes pending items in an uncompleted checkpoint so items packed from A
  /// and items purchased up to this stop appear automatically, while consumed/disposed
  /// items are cleared—without touching completed historical checkpoints.
  Future<void> syncPendingCheckpointItems(String checkpointId) async {
    final cp = await (db.select(db.checkpoints)..where((t) => t.id.equals(checkpointId))).getSingleOrNull();
    if (cp == null || cp.completedAt != null) return;

    final now = DateTime.now().toUtc();
    final existingVerifs = await (db.select(db.checkpointVerifications)
          ..where((t) => t.checkpointId.equals(checkpointId) & t.deletedAt.isNull()))
        .get();
    final verifByItem = {for (final v in existingVerifs) v.journeyItemId: v};

    final scope = SelectiveCheckpointScope.parse(cp.notes);
    final targets = await _resolveCheckpointTargets(journeyId: cp.journeyId, scope: scope);
    final targetById = <String, ({JourneyItem item, double expectedQty})>{
      for (final t in targets) t.item.id: t,
    };

    await db.transaction(() async {
      // Add newly packed / newly purchased items with bag-split-aware expected quantity
      for (final entry in targetById.entries) {
        final item = entry.value.item;
        final expectedQty = entry.value.expectedQty;
        final existing = verifByItem[item.id];
        if (existing == null) {
          await db.into(db.checkpointVerifications).insert(
                CheckpointVerificationsCompanion.insert(
                  id: _uuid.v4(),
                  checkpointId: checkpointId,
                  journeyItemId: item.id,
                  itemNameSnapshot: item.name,
                  expectedQtySnapshot: expectedQty,
                  status: const Value('pending'),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        } else if ((existing.expectedQtySnapshot - expectedQty).abs() > 1e-6) {
          await (db.update(db.checkpointVerifications)..where((t) => t.id.equals(existing.id))).write(
            CheckpointVerificationsCompanion(
              expectedQtySnapshot: Value(expectedQty),
              updatedAt: Value(now),
            ),
          );
        }
      }

      // Soft-remove depleted/consumed/deleted or out-of-scope items from pending checkpoints
      for (final existing in existingVerifs) {
        if (!targetById.containsKey(existing.journeyItemId)) {
          await (db.update(db.checkpointVerifications)..where((t) => t.id.equals(existing.id))).write(
            CheckpointVerificationsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
          );
        }
      }

      final updatedList = await (db.select(db.checkpointVerifications)
            ..where((t) => t.checkpointId.equals(checkpointId) & t.deletedAt.isNull()))
          .get();
      await (db.update(db.checkpoints)..where((t) => t.id.equals(checkpointId))).write(
        CheckpointsCompanion(
          totalExpectedItemsSnapshot: Value(updatedList.length),
          verifiedItemsSnapshot: Value(updatedList.where((v) => v.status == 'verified').length),
          missingItemsSnapshot: Value(updatedList.where((v) => v.status == 'missing').length),
          updatedAt: Value(now),
        ),
      );
    });
  }

  Future<void> setCheckpointVerificationStatus({
    required String verificationId,
    required String status, // pending, verified, missing
    double? verifiedQty,
    String? note,
  }) async {
    final verif = await (db.select(db.checkpointVerifications)
          ..where((t) => t.id.equals(verificationId)))
        .getSingle();
    final now = DateTime.now().toUtc();
    final qty = verifiedQty ?? (status == 'verified' ? verif.expectedQtySnapshot : 0.0);

    await db.transaction(() async {
      await (db.update(db.checkpointVerifications)..where((t) => t.id.equals(verificationId))).write(
        CheckpointVerificationsCompanion(
          status: Value(status),
          verifiedQty: Value(qty),
          note: Value(note),
          verifiedAt: Value(status == 'pending' ? null : now),
          version: Value(verif.version + 1),
          updatedAt: Value(now),
        ),
      );

      final cp = await (db.select(db.checkpoints)..where((t) => t.id.equals(verif.checkpointId))).getSingle();
      final all = await (db.select(db.checkpointVerifications)
            ..where((t) => t.checkpointId.equals(verif.checkpointId) & t.deletedAt.isNull()))
          .get();
      final verifiedCount = all.where((v) => v.status == 'verified').length;
      final missingCount = all.where((v) => v.status == 'missing').length;

      await (db.update(db.checkpoints)..where((t) => t.id.equals(cp.id))).write(
        CheckpointsCompanion(
          totalExpectedItemsSnapshot: Value(all.length),
          verifiedItemsSnapshot: Value(verifiedCount),
          missingItemsSnapshot: Value(missingCount),
          updatedAt: Value(now),
        ),
      );

      await db.into(db.inventoryEvents).insert(
            InventoryEventsCompanion.insert(
              id: _uuid.v4(),
              journeyId: cp.journeyId,
              journeyItemId: verif.journeyItemId,
              eventType: 'checkpoint_verification',
              quantityDelta: Value(qty),
              note: Value('${cp.name}: $status (${formatQty(qty)})'),
              idempotencyKey: _uuid.v4(),
              occurredAt: now,
            ),
          );
    });
  }

  Future<void> completeCheckpoint(String checkpointId) async {
    final now = DateTime.now().toUtc();
    final all = await (db.select(db.checkpointVerifications)
          ..where((t) => t.checkpointId.equals(checkpointId) & t.deletedAt.isNull()))
        .get();
    await (db.update(db.checkpoints)..where((t) => t.id.equals(checkpointId))).write(
      CheckpointsCompanion(
        completedAt: Value(now),
        totalExpectedItemsSnapshot: Value(all.length),
        verifiedItemsSnapshot: Value(all.where((v) => v.status == 'verified').length),
        missingItemsSnapshot: Value(all.where((v) => v.status == 'missing').length),
        updatedAt: Value(now),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // PRE-TRAVEL SHOPPING LIST
  // --------------------------------------------------------------------------

  Stream<List<ShoppingItem>> watchShoppingItems(String journeyId) {
    return (db.select(db.shoppingItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.isPurchased), (t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<void> addShoppingItem({
    required String journeyId,
    required String name,
    String? categoryId,
    double quantity = 1.0,
    String unit = 'pieces',
    double? estimatedPrice,
    String currency = 'INR',
    DateTime? deadlineAt,
    String? assignedTo,
    String? notes,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.shoppingItems).insert(
          ShoppingItemsCompanion.insert(
            id: _uuid.v4(),
            journeyId: journeyId,
            name: name.trim(),
            categoryId: Value(categoryId ?? 'cat_misc'),
            quantity: Value(math.max(0.001, quantity)),
            unit: Value(unit),
            estimatedPrice: Value(estimatedPrice),
            currency: Value(currency),
            deadlineAt: Value(deadlineAt?.toUtc()),
            assignedTo: Value(assignedTo?.trim()),
            notes: Value(notes?.trim()),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> markShoppingPurchasedAndMoveToPacking({
    required String shoppingItemId,
    bool moveToPacking = true,
    bool createExpense = false,
    double? actualPrice,
  }) async {
    final s = await (db.select(db.shoppingItems)..where((t) => t.id.equals(shoppingItemId))).getSingle();
    final now = DateTime.now().toUtc();

    await db.transaction(() async {
      String? linkedItemId = s.linkedJourneyItemId;
      if (moveToPacking && !s.movedToPacking && linkedItemId == null) {
        linkedItemId = await addPackingItem(
          journeyId: s.journeyId,
          name: s.name,
          categoryId: s.categoryId,
          quantity: s.quantity,
          unit: s.unit,
          notes: s.notes,
        );
      }

      await (db.update(db.shoppingItems)..where((t) => t.id.equals(shoppingItemId))).write(
        ShoppingItemsCompanion(
          isPurchased: const Value(true),
          movedToPacking: Value(moveToPacking || s.movedToPacking),
          linkedJourneyItemId: Value(linkedItemId),
          updatedAt: Value(now),
        ),
      );

      if (createExpense) {
        final price = actualPrice ?? s.estimatedPrice;
        if (price != null && price > 0) {
          // Guard against double-counting if expense already exists for this shopping item
          final existingExp = await (db.select(db.expenses)
                ..where((t) => t.linkedShoppingItemId.equals(s.id) & t.deletedAt.isNull()))
              .getSingleOrNull();
          if (existingExp == null) {
            await db.into(db.expenses).insert(
                  ExpensesCompanion.insert(
                    id: _uuid.v4(),
                    journeyId: s.journeyId,
                    title: s.name,
                    category: const Value('Pre-Travel Shopping'),
                    phase: const Value('pre_travel'),
                    amount: price,
                    quantity: Value(s.quantity),
                    unitPrice: Value(price / s.quantity),
                    currency: Value(s.currency),
                    linkedShoppingItemId: Value(s.id),
                    linkedJourneyItemId: Value(linkedItemId),
                    spentAt: now,
                    createdAt: now,
                    updatedAt: now,
                  ),
                );
          }
        }
      }
    });
  }

  Future<void> deleteShoppingItem(String id) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.shoppingItems)..where((t) => t.id.equals(id))).write(
      ShoppingItemsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  // --------------------------------------------------------------------------
  // PRE-DEPARTURE & POST-TRAVEL TASKS
  // --------------------------------------------------------------------------

  Stream<List<JourneyTask>> watchTasks(String journeyId) {
    return (db.select(db.journeyTasks)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.isCompleted), (t) => OrderingTerm.asc(t.createdAt)]))
        .watch();
  }

  Future<void> addTask({
    required String journeyId,
    required String title,
    required String phase,
    DateTime? dueAt,
    String? assignedTo,
    String? notes,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.journeyTasks).insert(
          JourneyTasksCompanion.insert(
            id: _uuid.v4(),
            journeyId: journeyId,
            title: title.trim(),
            phase: Value(phase),
            dueAt: Value(dueAt?.toUtc()),
            assignedTo: Value(assignedTo?.trim()),
            notes: Value(notes?.trim()),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> toggleTask(String taskId) async {
    final task = await (db.select(db.journeyTasks)..where((t) => t.id.equals(taskId))).getSingle();
    final now = DateTime.now().toUtc();
    await (db.update(db.journeyTasks)..where((t) => t.id.equals(taskId))).write(
      JourneyTasksCompanion(
        isCompleted: Value(!task.isCompleted),
        completedAt: Value(!task.isCompleted ? now : null),
        updatedAt: Value(now),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // EXPENSES & BORROWED/LENT RECORDS & DOCUMENTS
  // --------------------------------------------------------------------------

  Stream<List<Expense>> watchExpenses(String journeyId) {
    return (db.select(db.expenses)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.spentAt)]))
        .watch();
  }

  Future<void> addExpense({
    required String journeyId,
    required String title,
    required double amount,
    String category = 'General',
    String phase = 'during_travel',
    double quantity = 1.0,
    String currency = 'INR',
    String? paymentMethod,
    String? merchant,
    String? notes,
    DateTime? spentAt,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.expenses).insert(
          ExpensesCompanion.insert(
            id: _uuid.v4(),
            journeyId: journeyId,
            title: title.trim(),
            category: Value(category),
            phase: Value(phase),
            amount: amount,
            quantity: Value(quantity),
            unitPrice: Value(quantity > 0 ? amount / quantity : amount),
            currency: Value(currency),
            paymentMethod: Value(paymentMethod?.trim()),
            merchant: Value(merchant?.trim()),
            notes: Value(notes?.trim()),
            spentAt: (spentAt ?? now).toUtc(),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> deleteExpense(String id) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.expenses)..where((t) => t.id.equals(id))).write(
      ExpensesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Stream<List<BorrowRecord>> watchBorrowRecords(String journeyId) {
    return (db.select(db.borrowRecords)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.isSettled), (t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Stream<List<Document>> watchDocuments(String journeyId) {
    return (db.select(db.documents)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.createdAt)]))
        .watch();
  }

  Future<void> addDocument({
    required String journeyId,
    required String title,
    String docCategory = 'Ticket',
    String? filePath,
    String? mimeType,
    String? referenceCode,
    String? notes,
    bool isSensitive = false,
  }) async {
    final now = DateTime.now().toUtc();
    await db.into(db.documents).insert(
          DocumentsCompanion.insert(
            id: _uuid.v4(),
            journeyId: journeyId,
            title: title.trim(),
            docCategory: Value(docCategory),
            filePath: Value(filePath),
            mimeType: Value(mimeType),
            referenceCode: Value(referenceCode?.trim()),
            notes: Value(notes?.trim()),
            isSensitive: Value(isSensitive),
            createdAt: now,
            updatedAt: now,
          ),
        );
  }

  Future<void> deleteDocument(String id) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.documents)..where((t) => t.id.equals(id))).write(
      DocumentsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  // --------------------------------------------------------------------------
  // REMINDERS
  // --------------------------------------------------------------------------

  Stream<List<Reminder>> watchAllReminders() {
    return (db.select(db.reminders)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.remindAt)]))
        .watch();
  }

  Stream<List<Reminder>> watchJourneyReminders(String journeyId) {
    return (db.select(db.reminders)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.remindAt)]))
        .watch();
  }

  Future<Reminder> createReminder({
    required String journeyId,
    String? journeyItemId,
    String? checkpointId,
    required String title,
    String? body,
    String reminderType = 'custom',
    required DateTime remindAt,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    final notifId = (now.microsecondsSinceEpoch % 2000000000).abs();
    await db.into(db.reminders).insert(
          RemindersCompanion.insert(
            id: id,
            journeyId: journeyId,
            journeyItemId: Value(journeyItemId),
            checkpointId: Value(checkpointId),
            title: title.trim(),
            body: Value(body?.trim()),
            reminderType: Value(reminderType),
            remindAt: remindAt.toUtc(),
            notificationId: notifId,
            createdAt: now,
            updatedAt: now,
          ),
        );
    return (db.select(db.reminders)..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> dismissReminder(String id) async {
    final now = DateTime.now().toUtc();
    await (db.update(db.reminders)..where((t) => t.id.equals(id))).write(
      RemindersCompanion(isDismissed: const Value(true), updatedAt: Value(now)),
    );
  }

  Future<void> snoozeReminder(String id, Duration duration) async {
    final rem = await (db.select(db.reminders)..where((t) => t.id.equals(id))).getSingle();
    final now = DateTime.now().toUtc();
    await (db.update(db.reminders)..where((t) => t.id.equals(id))).write(
      RemindersCompanion(
        remindAt: Value(now.add(duration)),
        isDismissed: const Value(false),
        updatedAt: Value(now),
        version: Value(rem.version + 1),
      ),
    );
  }

  // --------------------------------------------------------------------------
  // REUSABLE MASTER ITEM LIBRARY & TEMPLATES
  // --------------------------------------------------------------------------

  Stream<List<LibraryItem>> watchLibraryItems() {
    return (db.select(db.libraryItems)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.desc(t.isFavorite), (t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<String> addLibraryItem({
    required String name,
    String? categoryId,
    double defaultQuantity = 1.0,
    String unit = 'pieces',
    String itemType = 'reusable',
    String priority = 'normal',
    String returnRequirement = 'must_return',
    bool isFavorite = false,
    bool defaultLastMinute = false,
    double? unitWeightGrams,
    List<String> associatedTripTypes = const [],
    String? notes,
  }) async {
    final now = DateTime.now().toUtc();
    final id = _uuid.v4();
    await db.into(db.libraryItems).insert(
          LibraryItemsCompanion.insert(
            id: id,
            name: name.trim(),
            categoryId: Value(categoryId ?? 'cat_misc'),
            defaultQuantity: Value(defaultQuantity),
            unit: Value(unit),
            itemType: Value(itemType),
            priority: Value(priority),
            returnRequirement: Value(returnRequirement),
            isFavorite: Value(isFavorite),
            defaultLastMinute: Value(defaultLastMinute),
            unitWeightGrams: Value(unitWeightGrams),
            associatedTripTypesJson: Value(jsonEncode(associatedTripTypes)),
            notes: Value(notes?.trim()),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<void> toggleLibraryFavorite(String id) async {
    final item = await (db.select(db.libraryItems)..where((t) => t.id.equals(id))).getSingle();
    final now = DateTime.now().toUtc();
    await (db.update(db.libraryItems)..where((t) => t.id.equals(id))).write(
      LibraryItemsCompanion(isFavorite: Value(!item.isFavorite), updatedAt: Value(now)),
    );
  }

  Future<void> addLibraryItemsToJourney(String journeyId, List<LibraryItem> libItems) async {
    final now = DateTime.now().toUtc();
    for (final li in libItems) {
      await addPackingItem(
        journeyId: journeyId,
        name: li.name,
        categoryId: li.categoryId,
        quantity: li.defaultQuantity,
        unit: li.unit,
        itemType: li.itemType,
        priority: li.priority,
        returnRequirement: li.returnRequirement,
        isLastMinute: li.defaultLastMinute,
        unitWeightGrams: li.unitWeightGrams,
        notes: li.notes,
        libraryItemId: li.id,
      );
      await (db.update(db.libraryItems)..where((t) => t.id.equals(li.id))).write(
        LibraryItemsCompanion(lastUsedAt: Value(now), updatedAt: Value(now)),
      );
    }
  }

  Future<void> saveJourneyItemToLibrary(JourneyItem item) async {
    if (item.libraryItemId != null) {
      final existing = await (db.select(db.libraryItems)
            ..where((t) => t.id.equals(item.libraryItemId!) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (existing != null) {
        await (db.update(db.libraryItems)..where((t) => t.id.equals(existing.id))).write(
          LibraryItemsCompanion(
            name: Value(item.name),
            categoryId: Value(item.categoryId),
            defaultQuantity: Value(item.plannedQty > 0 ? item.plannedQty : 1.0),
            unit: Value(item.unit),
            itemType: Value(item.itemType),
            priority: Value(item.priority),
            returnRequirement: Value(item.returnRequirement),
            defaultLastMinute: Value(item.isLastMinute),
            unitWeightGrams: Value(item.unitWeightGrams),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
        return;
      }
    }
    await addLibraryItem(
      name: item.name,
      categoryId: item.categoryId,
      defaultQuantity: item.plannedQty > 0 ? item.plannedQty : 1.0,
      unit: item.unit,
      itemType: item.itemType,
      priority: item.priority,
      returnRequirement: item.returnRequirement,
      defaultLastMinute: item.isLastMinute,
      unitWeightGrams: item.unitWeightGrams,
      notes: item.notes,
    );
  }

  Stream<List<Template>> watchTemplates() {
    return (db.select(db.templates)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm.asc(t.isBuiltIn), (t) => OrderingTerm.asc(t.name)]))
        .watch();
  }

  Future<List<TemplateItem>> getTemplateItems(String templateId) {
    return (db.select(db.templateItems)
          ..where((t) => t.templateId.equals(templateId))
          ..orderBy([(t) => OrderingTerm.asc(t.sortOrder)]))
        .get();
  }

  Future<List<TemplateMergeCandidate>> previewTemplatesForJourney({
    required String journeyId,
    required List<String> templateIds,
  }) async {
    final existing = await (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    final existingByName = <String, JourneyItem>{
      for (final item in existing) item.name.toLowerCase().trim(): item,
    };

    final seenInPreview = <String, TemplateItem>{};
    final result = <TemplateMergeCandidate>[];

    for (final tid in templateIds) {
      final items = await getTemplateItems(tid);
      for (final ti in items) {
        final key = ti.name.toLowerCase().trim();
        final match = existingByName[key];
        if (seenInPreview.containsKey(key) && match == null) {
          // Duplicate across selected templates — surface as merge candidate
          result.add(TemplateMergeCandidate(templateItem: ti, existingItem: null));
        } else {
          seenInPreview[key] = ti;
          result.add(TemplateMergeCandidate(templateItem: ti, existingItem: match));
        }
      }
    }
    return result;
  }

  Future<void> applyTemplateItemsToJourney({
    required String journeyId,
    required List<({TemplateItem item, double qty, bool mergeIfDuplicate})> selections,
  }) async {
    final existing = await (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    final byKey = <String, JourneyItem>{
      for (final i in existing) '${i.name.toLowerCase().trim()}::${i.unit}': i,
    };

    for (final sel in selections) {
      final key = '${sel.item.name.toLowerCase().trim()}::${sel.item.unit}';
      final match = byKey[key];
      if (sel.mergeIfDuplicate && match != null) {
        final updated = match.copyWith(plannedQty: match.plannedQty + sel.qty);
        await updateJourneyItem(updated);
        byKey[key] = updated;
      } else {
        final id = await addPackingItem(
          journeyId: journeyId,
          name: sel.item.name,
          categoryId: sel.item.categoryId,
          quantity: sel.qty,
          unit: sel.item.unit,
          itemType: sel.item.itemType,
          priority: sel.item.priority,
          returnRequirement: sel.item.returnRequirement,
          isLastMinute: sel.item.isLastMinute,
        );
        final created = await (db.select(db.journeyItems)..where((t) => t.id.equals(id))).getSingle();
        byKey[key] = created;
      }
    }
  }

  Future<String> saveJourneyAsTemplate({
    required String journeyId,
    required String templateName,
    String? description,
  }) async {
    final journey = await (db.select(db.journeys)..where((t) => t.id.equals(journeyId))).getSingle();
    final items = await (db.select(db.journeyItems)
          ..where((t) =>
              t.journeyId.equals(journeyId) &
              t.source.equals('home') &
              t.deletedAt.isNull()))
        .get();
    final now = DateTime.now().toUtc();
    final templateId = _uuid.v4();

    await db.transaction(() async {
      await db.into(db.templates).insert(
            TemplatesCompanion.insert(
              id: templateId,
              name: templateName.trim(),
              tripType: Value(journey.tripType),
              description: Value(description?.trim()),
              isBuiltIn: const Value(false),
              createdAt: now,
              updatedAt: now,
            ),
          );
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        await db.into(db.templateItems).insert(
              TemplateItemsCompanion.insert(
                id: _uuid.v4(),
                templateId: templateId,
                name: item.name,
                categoryId: Value(item.categoryId),
                quantity: Value(item.plannedQty > 0 ? item.plannedQty : 1.0),
                unit: Value(item.unit),
                itemType: Value(item.itemType),
                priority: Value(item.priority),
                returnRequirement: Value(item.returnRequirement),
                isLastMinute: Value(item.isLastMinute),
                sortOrder: Value(i),
              ),
            );
      }
    });
    return templateId;
  }

  // --------------------------------------------------------------------------
  // REPORTS & MULTI-JOURNEY STATISTICS
  // --------------------------------------------------------------------------

  Future<JourneyReportSummary> buildJourneyReport(String journeyId) async {
    final items = await (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    final events = await (db.select(db.inventoryEvents)
          ..where((t) => t.journeyId.equals(journeyId) & t.isReversed.equals(false)))
        .get();
    final cps = await (db.select(db.checkpoints)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    final exps = await (db.select(db.expenses)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();

    var plannedEntries = 0;
    var plannedUnits = 0.0;
    var packedOutbound = 0.0;
    var acquired = 0.0;
    var consumed = 0.0;
    var discarded = 0.0;
    var gifted = 0.0;
    var lost = 0.0;
    var damaged = 0.0;
    var returnedToOwner = 0.0;
    var verifiedHome = 0.0;
    var notBroughtBack = 0.0;

    for (final item in items) {
      if (item.source == 'home') {
        plannedEntries++;
        plannedUnits += item.plannedQty;
      }
      packedOutbound += item.packedOutboundQty;
      acquired += item.acquiredQty;
      consumed += item.consumedQty;
      discarded += item.discardedQty;
      gifted += item.giftedQty;
      lost += item.lostQty;
      damaged += item.damagedQty;
      returnedToOwner += item.returnedToOwnerQty;
      verifiedHome += item.verifiedHomeQty;
      notBroughtBack += item.quantities.remainingToVerifyHome + item.lostQty + item.leftBehindQty;
    }

    final preExp = exps.where((e) => e.phase == 'pre_travel').fold(0.0, (s, e) => s + e.amount);
    final durExp = exps.where((e) => e.phase != 'pre_travel').fold(0.0, (s, e) => s + e.amount);

    return JourneyReportSummary(
      plannedEntries: plannedEntries,
      plannedUnits: plannedUnits,
      packedOutboundUnits: packedOutbound,
      acquiredUnits: acquired,
      consumedUnits: consumed,
      discardedUnits: discarded,
      giftedUnits: gifted,
      lostUnits: lost,
      recoveredEvents: events.where((e) => e.eventType == 'recovered').length,
      damagedUnits: damaged,
      returnedToOwnerUnits: returnedToOwner,
      verifiedHomeUnits: verifiedHome,
      notBroughtBackUnits: notBroughtBack,
      completedCheckpoints: cps.where((c) => c.completedAt != null).length,
      totalCheckpoints: cps.length,
      totalExpenses: preExp + durExp,
      preTravelExpenses: preExp,
      duringTravelExpenses: durExp,
    );
  }

  Future<Map<String, dynamic>> buildCrossTripAnalytics() async {
    final items = await (db.select(db.journeyItems)..where((t) => t.deletedAt.isNull())).get();
    final packedFreq = <String, int>{};
    final forgottenFreq = <String, int>{};
    final consumedFreq = <String, double>{};

    for (final item in items) {
      final key = item.name.trim();
      if (item.packedOutboundQty > 0) {
        packedFreq[key] = (packedFreq[key] ?? 0) + 1;
      }
      if (item.source == 'home' && item.plannedQty > 0 && item.packedOutboundQty == 0) {
        forgottenFreq[key] = (forgottenFreq[key] ?? 0) + 1;
      }
      if (item.lostQty > 0) {
        forgottenFreq[key] = (forgottenFreq[key] ?? 0) + 1;
      }
      if (item.consumedQty > 0) {
        consumedFreq[key] = (consumedFreq[key] ?? 0) + item.consumedQty;
      }
    }

    List<MapEntry<String, num>> topN(Map<String, num> map) {
      final list = map.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
      return list.take(5).toList();
    }

    return {
      'topPacked': topN(packedFreq),
      'topForgottenOrLost': topN(forgottenFreq),
      'topConsumed': topN(consumedFreq),
    };
  }
}
