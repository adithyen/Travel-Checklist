import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../core/constants/app_constants.dart';
import '../../core/constants/template_seeds.dart';
import '../../core/domain/inventory_math.dart';

part 'database.g.dart';

// ============================================================================
// DRIFT TABLE DEFINITIONS (Mirrors Phase 2 Neon PostgreSQL Schema)
// ============================================================================

class Journeys extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get tripType => text().withDefault(const Constant('vacation'))();
  TextColumn get customTripType => text().nullable()();
  TextColumn get description => text().nullable()();
  DateTimeColumn get startAt => dateTime()();
  DateTimeColumn get expectedReturnAt => dateTime().nullable()();
  TextColumn get status => text().withDefault(const Constant('planning'))();
  TextColumn get coverImagePath => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get expenseTrackingEnabled => boolean().withDefault(const Constant(true))();
  RealColumn get budgetAmount => real().nullable()();
  TextColumn get currency => text().withDefault(const Constant('INR'))();
  BoolColumn get isShared => boolean().withDefault(const Constant(false))();
  TextColumn get ownerUserId => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class JourneyDestinations extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get accommodation => text().nullable()();
  DateTimeColumn get arrivalAt => dateTime().nullable()();
  DateTimeColumn get departureAt => dateTime().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class TravelCompanions extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get email => text().nullable()();
  TextColumn get role => text().withDefault(const Constant('companion'))();
  TextColumn get phone => text().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Categories extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get iconKey => text().withDefault(const Constant('category'))();
  TextColumn get colorHex => text().withDefault(const Constant('#94A3B8'))();
  IntColumn get sortOrder => integer().withDefault(const Constant(100))();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Bags extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get bagType => text().withDefault(const Constant('Backpack'))();
  RealColumn get emptyWeightGrams => real().nullable()();
  RealColumn get maxWeightGrams => real().nullable()();
  BoolColumn get isCabin => boolean().withDefault(const Constant(true))();
  TextColumn get ownership => text().withDefault(const Constant('owned'))();
  TextColumn get ownerName => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('ok'))();
  TextColumn get photoPath => text().nullable()();
  TextColumn get qrToken => text()();
  TextColumn get notes => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Compartments extends Table {
  TextColumn get id => text()();
  TextColumn get bagId => text().references(Bags, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class JourneyItems extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get categoryId => text().nullable()();
  TextColumn get unit => text().withDefault(const Constant('pieces'))();
  TextColumn get itemType => text().withDefault(const Constant('reusable'))();
  TextColumn get priority => text().withDefault(const Constant('normal'))();
  TextColumn get source => text().withDefault(const Constant('home'))();
  TextColumn get returnRequirement => text().withDefault(const Constant('must_return'))();
  TextColumn get ownerType => text().withDefault(const Constant('self'))();
  TextColumn get ownerName => text().nullable()();
  BoolColumn get isLastMinute => boolean().withDefault(const Constant(false))();
  BoolColumn get isSharedGroupItem => boolean().withDefault(const Constant(false))();

  // Quantities (Single Unified Inventory Source of Truth)
  RealColumn get plannedQty => real().withDefault(const Constant(1.0))();
  RealColumn get packedOutboundQty => real().withDefault(const Constant(0.0))();
  RealColumn get acquiredQty => real().withDefault(const Constant(0.0))();
  RealColumn get consumedQty => real().withDefault(const Constant(0.0))();
  RealColumn get discardedQty => real().withDefault(const Constant(0.0))();
  RealColumn get giftedQty => real().withDefault(const Constant(0.0))();
  RealColumn get leftBehindQty => real().withDefault(const Constant(0.0))();
  RealColumn get returnedToOwnerQty => real().withDefault(const Constant(0.0))();
  RealColumn get lostQty => real().withDefault(const Constant(0.0))();
  RealColumn get damagedQty => real().withDefault(const Constant(0.0))();
  RealColumn get lentQty => real().withDefault(const Constant(0.0))();
  RealColumn get packedReturnQty => real().withDefault(const Constant(0.0))();
  RealColumn get verifiedHomeQty => real().withDefault(const Constant(0.0))();

  // Optional Details & Acquisition Metadata
  RealColumn get unitWeightGrams => real().nullable()();
  RealColumn get purchasePrice => real().nullable()();
  TextColumn get currency => text().nullable()();
  DateTimeColumn get acquiredAt => dateTime().nullable()();
  TextColumn get purchaseLocation => text().nullable()();
  TextColumn get merchant => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get notes => text().nullable()();
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();
  TextColumn get photoPath => text().nullable()();
  TextColumn get receiptPath => text().nullable()();
  TextColumn get libraryItemId => text().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ItemAllocations extends Table {
  TextColumn get id => text()();
  TextColumn get journeyItemId => text().references(JourneyItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get bagId => text().references(Bags, #id, onDelete: KeyAction.cascade)();
  TextColumn get compartmentId => text().nullable()();
  RealColumn get quantity => real().withDefault(const Constant(1.0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class InventoryEvents extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get journeyItemId => text().references(JourneyItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get eventType => text()();
  RealColumn get quantityDelta => real().withDefault(const Constant(0.0))();
  TextColumn get beforeSnapshotJson => text().nullable()();
  TextColumn get afterSnapshotJson => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get actorName => text().nullable()();
  TextColumn get idempotencyKey => text()();
  BoolColumn get isReversed => boolean().withDefault(const Constant(false))();
  DateTimeColumn get occurredAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

class Checkpoints extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get location => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get scheduledAt => dateTime().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  IntColumn get totalExpectedItemsSnapshot => integer().nullable()();
  IntColumn get verifiedItemsSnapshot => integer().nullable()();
  IntColumn get missingItemsSnapshot => integer().nullable()();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class CheckpointVerifications extends Table {
  TextColumn get id => text()();
  TextColumn get checkpointId => text().references(Checkpoints, #id, onDelete: KeyAction.cascade)();
  TextColumn get journeyItemId => text().references(JourneyItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get itemNameSnapshot => text()();
  RealColumn get expectedQtySnapshot => real()();
  RealColumn get verifiedQty => real().withDefault(const Constant(0.0))();
  TextColumn get status => text().withDefault(const Constant('pending'))(); // pending, verified, missing, skipped
  TextColumn get note => text().nullable()();
  DateTimeColumn get verifiedAt => dateTime().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ShoppingItems extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get categoryId => text().nullable()();
  RealColumn get quantity => real().withDefault(const Constant(1.0))();
  TextColumn get unit => text().withDefault(const Constant('pieces'))();
  RealColumn get estimatedPrice => real().nullable()();
  TextColumn get currency => text().withDefault(const Constant('INR'))();
  DateTimeColumn get deadlineAt => dateTime().nullable()();
  TextColumn get assignedTo => text().nullable()();
  BoolColumn get isPurchased => boolean().withDefault(const Constant(false))();
  BoolColumn get movedToPacking => boolean().withDefault(const Constant(false))();
  TextColumn get linkedJourneyItemId => text().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class JourneyTasks extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get phase => text().withDefault(const Constant('pre_departure'))(); // pre_departure, during_trip, post_travel
  DateTimeColumn get dueAt => dateTime().nullable()();
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get assignedTo => text().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Expenses extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get category => text().withDefault(const Constant('Shopping'))();
  TextColumn get phase => text().withDefault(const Constant('during_travel'))(); // pre_travel, during_travel
  RealColumn get amount => real()();
  RealColumn get quantity => real().withDefault(const Constant(1.0))();
  RealColumn get unitPrice => real().nullable()();
  RealColumn get discount => real().withDefault(const Constant(0.0))();
  RealColumn get tax => real().withDefault(const Constant(0.0))();
  TextColumn get currency => text().withDefault(const Constant('INR'))();
  TextColumn get paymentMethod => text().nullable()();
  TextColumn get merchant => text().nullable()();
  TextColumn get receiptPath => text().nullable()();
  TextColumn get linkedJourneyItemId => text().nullable()();
  TextColumn get linkedShoppingItemId => text().nullable()();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get spentAt => dateTime()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class BorrowRecords extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get journeyItemId => text().references(JourneyItems, #id, onDelete: KeyAction.cascade)();
  TextColumn get direction => text()(); // borrowed_from_other, lent_to_other, shared
  TextColumn get personName => text()();
  RealColumn get quantity => real().withDefault(const Constant(1.0))();
  DateTimeColumn get expectedReturnAt => dateTime().nullable()();
  TextColumn get currentHolder => text().nullable()();
  TextColumn get lastLocation => text().nullable()();
  BoolColumn get isSettled => boolean().withDefault(const Constant(false))();
  DateTimeColumn get settledAt => dateTime().nullable()();
  TextColumn get notes => text().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Documents extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get title => text()();
  TextColumn get docCategory => text().withDefault(const Constant('Ticket'))();
  TextColumn get filePath => text().nullable()();
  TextColumn get mimeType => text().nullable()();
  TextColumn get referenceCode => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isSensitive => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Reminders extends Table {
  TextColumn get id => text()();
  TextColumn get journeyId => text().references(Journeys, #id, onDelete: KeyAction.cascade)();
  TextColumn get journeyItemId => text().nullable()();
  TextColumn get checkpointId => text().nullable()();
  TextColumn get title => text()();
  TextColumn get body => text().nullable()();
  TextColumn get reminderType => text().withDefault(const Constant('custom'))(); // pre_departure, last_minute, checkout, return_packing, post_travel, borrowed_return, custom
  DateTimeColumn get remindAt => dateTime()();
  BoolColumn get isEnabled => boolean().withDefault(const Constant(true))();
  BoolColumn get isDismissed => boolean().withDefault(const Constant(false))();
  IntColumn get notificationId => integer()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class LibraryItems extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get categoryId => text().nullable()();
  RealColumn get defaultQuantity => real().withDefault(const Constant(1.0))();
  TextColumn get unit => text().withDefault(const Constant('pieces'))();
  TextColumn get itemType => text().withDefault(const Constant('reusable'))();
  TextColumn get priority => text().withDefault(const Constant('normal'))();
  TextColumn get returnRequirement => text().withDefault(const Constant('must_return'))();
  BoolColumn get isFavorite => boolean().withDefault(const Constant(false))();
  BoolColumn get defaultLastMinute => boolean().withDefault(const Constant(false))();
  RealColumn get unitWeightGrams => real().nullable()();
  TextColumn get associatedTripTypesJson => text().withDefault(const Constant('[]'))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get lastUsedAt => dateTime().nullable()();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class Templates extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get tripType => text().withDefault(const Constant('custom'))();
  TextColumn get description => text().nullable()();
  BoolColumn get isBuiltIn => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class TemplateItems extends Table {
  TextColumn get id => text()();
  TextColumn get templateId => text().references(Templates, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();
  TextColumn get categoryId => text().nullable()();
  RealColumn get quantity => real().withDefault(const Constant(1.0))();
  TextColumn get unit => text().withDefault(const Constant('pieces'))();
  TextColumn get itemType => text().withDefault(const Constant('reusable'))();
  TextColumn get priority => text().withDefault(const Constant('normal'))();
  TextColumn get returnRequirement => text().withDefault(const Constant('must_return'))();
  BoolColumn get isLastMinute => boolean().withDefault(const Constant(false))();
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();

  @override
  Set<Column> get primaryKey => {id};
}

class SyncOutbox extends Table {
  TextColumn get id => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()(); // upsert, delete, event
  TextColumn get payloadJson => text()();
  TextColumn get idempotencyKey => text()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get syncedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class SyncConflicts extends Table {
  TextColumn get id => text()();
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get title => text()();
  TextColumn get localJson => text()();
  TextColumn get remoteJson => text()();
  TextColumn get reason => text()();
  BoolColumn get isResolved => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// ============================================================================
// EXTENSION HELPERS FOR DRIFT GENERATED CLASSES
// ============================================================================

extension JourneyItemInventoryExt on JourneyItem {
  InventoryQuantities get quantities => InventoryQuantities(
        plannedQty: plannedQty,
        packedOutboundQty: packedOutboundQty,
        acquiredQty: acquiredQty,
        consumedQty: consumedQty,
        discardedQty: discardedQty,
        giftedQty: giftedQty,
        leftBehindQty: leftBehindQty,
        returnedToOwnerQty: returnedToOwnerQty,
        lostQty: lostQty,
        damagedQty: damagedQty,
        lentQty: lentQty,
        packedReturnQty: packedReturnQty,
        verifiedHomeQty: verifiedHomeQty,
        source: source,
        returnRequirement: returnRequirement,
      );
}

// ============================================================================
// DATABASE CLASS
// ============================================================================

@DriftDatabase(tables: [
  Journeys,
  JourneyDestinations,
  TravelCompanions,
  Categories,
  Bags,
  Compartments,
  JourneyItems,
  ItemAllocations,
  InventoryEvents,
  Checkpoints,
  CheckpointVerifications,
  ShoppingItems,
  JourneyTasks,
  Expenses,
  BorrowRecords,
  Documents,
  Reminders,
  LibraryItems,
  Templates,
  TemplateItems,
  SyncOutbox,
  SyncConflicts,
])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await _seedInitialDefaults();
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<void> _seedInitialDefaults() async {
    final now = DateTime.now().toUtc();
    const uuid = Uuid();

    await batch((b) {
      b.insertAll(
        categories,
        AppConstants.defaultCategories.map((c) => CategoriesCompanion.insert(
              id: c.id,
              name: c.name,
              iconKey: Value(c.iconKey),
              colorHex: Value(c.colorHex),
              sortOrder: Value(c.sortOrder),
              isDefault: const Value(true),
              createdAt: now,
              updatedAt: now,
            )),
        mode: InsertMode.insertOrIgnore,
      );

      b.insertAll(
        libraryItems,
        TemplateSeeds.starterLibraryItems.map((item) => LibraryItemsCompanion.insert(
              id: 'lib_${item.name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}',
              name: item.name,
              categoryId: Value(item.categoryId),
              defaultQuantity: Value(item.quantity),
              unit: Value(item.unit),
              itemType: Value(item.itemType),
              priority: Value(item.priority),
              returnRequirement: Value(item.returnRequirement),
              isFavorite: const Value(true),
              defaultLastMinute: Value(item.isLastMinute),
              createdAt: now,
              updatedAt: now,
            )),
        mode: InsertMode.insertOrIgnore,
      );

      for (final tpl in TemplateSeeds.builtInTemplates) {
        b.insert(
          templates,
          TemplatesCompanion.insert(
            id: tpl.id,
            name: tpl.name,
            tripType: Value(tpl.tripType),
            description: Value(tpl.description),
            isBuiltIn: const Value(true),
            createdAt: now,
            updatedAt: now,
          ),
          mode: InsertMode.insertOrIgnore,
        );

        var idx = 0;
        for (final item in tpl.items) {
          b.insert(
            templateItems,
            TemplateItemsCompanion.insert(
              id: uuid.v4(),
              templateId: tpl.id,
              name: item.name,
              categoryId: Value(item.categoryId),
              quantity: Value(item.quantity),
              unit: Value(item.unit),
              itemType: Value(item.itemType),
              priority: Value(item.priority),
              returnRequirement: Value(item.returnRequirement),
              isLastMinute: Value(item.isLastMinute),
              sortOrder: Value(idx++),
            ),
            mode: InsertMode.insertOrIgnore,
          );
        }
      }
    });
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'travel_checklist_v1.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
