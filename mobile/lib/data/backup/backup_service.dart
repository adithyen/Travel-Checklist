import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/domain/inventory_math.dart';
import '../local/database.dart';

class BackupPreview {
  const BackupPreview({
    required this.schemaVersion,
    required this.exportedAt,
    required this.journeyCount,
    required this.itemCount,
    required this.templateCount,
    required this.libraryCount,
    required this.duplicateJourneyNames,
    required this.rawPayload,
  });

  final int schemaVersion;
  final DateTime exportedAt;
  final int journeyCount;
  final int itemCount;
  final int templateCount;
  final int libraryCount;
  final List<String> duplicateJourneyNames;
  final Map<String, dynamic> rawPayload;
}

class BackupService {
  BackupService(this.db);

  final AppDatabase db;
  static const int currentBackupVersion = 1;

  Future<Map<String, dynamic>> buildJsonBackup({String? onlyJourneyId}) async {
    final journeys = await (db.select(db.journeys)
          ..where((t) {
            final base = t.deletedAt.isNull();
            return onlyJourneyId != null ? base & t.id.equals(onlyJourneyId) : base;
          }))
        .get();
    final journeyIds = journeys.map((j) => j.id).toList();

    final destinations = journeyIds.isEmpty
        ? <JourneyDestination>[]
        : await (db.select(db.journeyDestinations)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final companions = journeyIds.isEmpty
        ? <TravelCompanion>[]
        : await (db.select(db.travelCompanions)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final bags = journeyIds.isEmpty
        ? <Bag>[]
        : await (db.select(db.bags)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final bagIds = bags.map((b) => b.id).toList();
    final compartments = bagIds.isEmpty
        ? <Compartment>[]
        : await (db.select(db.compartments)
              ..where((t) => t.bagId.isIn(bagIds) & t.deletedAt.isNull()))
            .get();
    final items = journeyIds.isEmpty
        ? <JourneyItem>[]
        : await (db.select(db.journeyItems)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final itemIds = items.map((i) => i.id).toList();
    final allocations = itemIds.isEmpty
        ? <ItemAllocation>[]
        : await (db.select(db.itemAllocations)
              ..where((t) => t.journeyItemId.isIn(itemIds) & t.deletedAt.isNull()))
            .get();
    final events = journeyIds.isEmpty
        ? <InventoryEvent>[]
        : await (db.select(db.inventoryEvents)
              ..where((t) => t.journeyId.isIn(journeyIds)))
            .get();
    final checkpoints = journeyIds.isEmpty
        ? <Checkpoint>[]
        : await (db.select(db.checkpoints)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final cpIds = checkpoints.map((c) => c.id).toList();
    final verifications = cpIds.isEmpty
        ? <CheckpointVerification>[]
        : await (db.select(db.checkpointVerifications)
              ..where((t) => t.checkpointId.isIn(cpIds) & t.deletedAt.isNull()))
            .get();
    final shopping = journeyIds.isEmpty
        ? <ShoppingItem>[]
        : await (db.select(db.shoppingItems)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final tasks = journeyIds.isEmpty
        ? <JourneyTask>[]
        : await (db.select(db.journeyTasks)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final expenses = journeyIds.isEmpty
        ? <Expense>[]
        : await (db.select(db.expenses)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final borrows = journeyIds.isEmpty
        ? <BorrowRecord>[]
        : await (db.select(db.borrowRecords)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final documents = journeyIds.isEmpty
        ? <Document>[]
        : await (db.select(db.documents)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();
    final reminders = journeyIds.isEmpty
        ? <Reminder>[]
        : await (db.select(db.reminders)
              ..where((t) => t.journeyId.isIn(journeyIds) & t.deletedAt.isNull()))
            .get();

    final categories = await (db.select(db.categories)..where((t) => t.deletedAt.isNull())).get();
    final library = onlyJourneyId == null
        ? await (db.select(db.libraryItems)..where((t) => t.deletedAt.isNull())).get()
        : <LibraryItem>[];
    final templates = onlyJourneyId == null
        ? await (db.select(db.templates)
              ..where((t) => t.deletedAt.isNull() & t.isBuiltIn.equals(false)))
            .get()
        : <Template>[];
    final templateIds = templates.map((t) => t.id).toList();
    final templateItems = templateIds.isEmpty
        ? <TemplateItem>[]
        : await (db.select(db.templateItems)..where((t) => t.templateId.isIn(templateIds))).get();

    return {
      'app': 'TravelChecklist',
      'schemaVersion': currentBackupVersion,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'scope': onlyJourneyId != null ? 'single_journey' : 'full',
      'categories': categories.map((e) => e.toJson()).toList(),
      'libraryItems': library.map((e) => e.toJson()).toList(),
      'templates': templates.map((e) => e.toJson()).toList(),
      'templateItems': templateItems.map((e) => e.toJson()).toList(),
      'journeys': journeys.map((e) => e.toJson()).toList(),
      'destinations': destinations.map((e) => e.toJson()).toList(),
      'companions': companions.map((e) => e.toJson()).toList(),
      'bags': bags.map((e) => e.toJson()).toList(),
      'compartments': compartments.map((e) => e.toJson()).toList(),
      'journeyItems': items.map((e) => e.toJson()).toList(),
      'itemAllocations': allocations.map((e) => e.toJson()).toList(),
      'inventoryEvents': events.map((e) => e.toJson()).toList(),
      'checkpoints': checkpoints.map((e) => e.toJson()).toList(),
      'checkpointVerifications': verifications.map((e) => e.toJson()).toList(),
      'shoppingItems': shopping.map((e) => e.toJson()).toList(),
      'journeyTasks': tasks.map((e) => e.toJson()).toList(),
      'expenses': expenses.map((e) => e.toJson()).toList(),
      'borrowRecords': borrows.map((e) => e.toJson()).toList(),
      'documents': documents.map((e) => e.toJson()).toList(),
      'reminders': reminders.map((e) => e.toJson()).toList(),
    };
  }

  /// Validates a backup JSON string and returns a preview before modifying any local data.
  Future<BackupPreview> validateAndPreviewBackup(String jsonContent) async {
    dynamic decoded;
    try {
      decoded = jsonDecode(jsonContent);
    } catch (_) {
      throw const FormatException('Invalid JSON backup file.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Backup root must be a JSON object.');
    }
    if (decoded['app'] != 'TravelChecklist') {
      throw const FormatException('Unrecognized backup format (missing TravelChecklist header).');
    }
    final version = decoded['schemaVersion'];
    if (version is! int || version < 1 || version > currentBackupVersion) {
      throw FormatException('Incompatible backup version: $version.');
    }
    final journeysList = decoded['journeys'];
    final itemsList = decoded['journeyItems'];
    if (journeysList is! List || itemsList is! List) {
      throw const FormatException('Backup is missing required journeys or journeyItems arrays.');
    }

    // Validate required fields and non-negative quantities
    final existingJourneys = await db.select(db.journeys).get();
    final existingIds = existingJourneys.map((j) => j.id).toSet();
    final dupNames = <String>[];

    for (final rawJ in journeysList) {
      if (rawJ is! Map<String, dynamic> || rawJ['id'] is! String || rawJ['name'] is! String) {
        throw const FormatException('Malformed journey entry in backup.');
      }
      if (existingIds.contains(rawJ['id'])) {
        dupNames.add(rawJ['name'] as String);
      }
    }

    for (final rawItem in itemsList) {
      if (rawItem is! Map<String, dynamic> ||
          rawItem['id'] is! String ||
          rawItem['journeyId'] is! String ||
          rawItem['name'] is! String) {
        throw const FormatException('Malformed item entry in backup.');
      }
      for (final qtyKey in [
        'plannedQty',
        'packedOutboundQty',
        'acquiredQty',
        'consumedQty',
        'discardedQty',
        'lostQty',
      ]) {
        final v = rawItem[qtyKey];
        if (v is num && v < 0) {
          throw FormatException('Negative quantity ($qtyKey=$v) detected in backup.');
        }
      }
    }

    return BackupPreview(
      schemaVersion: version,
      exportedAt: DateTime.tryParse(decoded['exportedAt']?.toString() ?? '') ?? DateTime.now(),
      journeyCount: journeysList.length,
      itemCount: itemsList.length,
      templateCount: (decoded['templates'] as List?)?.length ?? 0,
      libraryCount: (decoded['libraryItems'] as List?)?.length ?? 0,
      duplicateJourneyNames: dupNames,
      rawPayload: decoded,
    );
  }

  /// Restores a validated backup. When [skipExisting] is true, existing records are preserved
  /// and only missing records are imported; otherwise matching IDs are updated safely.
  Future<int> restoreFromPreview(
    BackupPreview preview, {
    bool skipExisting = true,
  }) async {
    final payload = preview.rawPayload;
    final mode = skipExisting ? InsertMode.insertOrIgnore : InsertMode.insertOrReplace;
    var importedJourneys = 0;

    await db.transaction(() async {
      for (final raw in (payload['categories'] as List? ?? [])) {
        await db.into(db.categories).insert(Category.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['libraryItems'] as List? ?? [])) {
        await db.into(db.libraryItems).insert(LibraryItem.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['templates'] as List? ?? [])) {
        await db.into(db.templates).insert(Template.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['templateItems'] as List? ?? [])) {
        await db.into(db.templateItems).insert(TemplateItem.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['journeys'] as List? ?? [])) {
        final j = Journey.fromJson(raw as Map<String, dynamic>);
        final exists = await (db.select(db.journeys)..where((t) => t.id.equals(j.id))).getSingleOrNull();
        if (exists == null || !skipExisting) {
          await db.into(db.journeys).insert(j, mode: mode);
          importedJourneys++;
        }
      }
      for (final raw in (payload['destinations'] as List? ?? [])) {
        await db.into(db.journeyDestinations).insert(JourneyDestination.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['companions'] as List? ?? [])) {
        await db.into(db.travelCompanions).insert(TravelCompanion.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['bags'] as List? ?? [])) {
        await db.into(db.bags).insert(Bag.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['compartments'] as List? ?? [])) {
        await db.into(db.compartments).insert(Compartment.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['journeyItems'] as List? ?? [])) {
        await db.into(db.journeyItems).insert(JourneyItem.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['itemAllocations'] as List? ?? [])) {
        await db.into(db.itemAllocations).insert(ItemAllocation.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['inventoryEvents'] as List? ?? [])) {
        await db.into(db.inventoryEvents).insert(InventoryEvent.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['checkpoints'] as List? ?? [])) {
        await db.into(db.checkpoints).insert(Checkpoint.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['checkpointVerifications'] as List? ?? [])) {
        await db.into(db.checkpointVerifications).insert(CheckpointVerification.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['shoppingItems'] as List? ?? [])) {
        await db.into(db.shoppingItems).insert(ShoppingItem.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['journeyTasks'] as List? ?? [])) {
        await db.into(db.journeyTasks).insert(JourneyTask.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['expenses'] as List? ?? [])) {
        await db.into(db.expenses).insert(Expense.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['borrowRecords'] as List? ?? [])) {
        await db.into(db.borrowRecords).insert(BorrowRecord.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['documents'] as List? ?? [])) {
        await db.into(db.documents).insert(Document.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
      for (final raw in (payload['reminders'] as List? ?? [])) {
        await db.into(db.reminders).insert(Reminder.fromJson(raw as Map<String, dynamic>), mode: mode);
      }
    });

    return importedJourneys;
  }

  Future<String> exportJourneyCsv(String journeyId) async {
    final items = await (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();
    final cats = await db.select(db.categories).get();
    final catMap = {for (final c in cats) c.id: c.name};

    final rows = <List<dynamic>>[
      [
        'Item Name',
        'Category',
        'Source',
        'Unit',
        'Priority',
        'Planned Qty',
        'Packed Outbound',
        'Acquired On-the-Go',
        'Consumed',
        'Discarded',
        'Lost',
        'Active Available',
        'Return Required',
        'Packed Return',
        'Verified Home',
        'Status',
      ],
    ];

    for (final item in items) {
      final q = item.quantities;
      rows.add([
        item.name,
        catMap[item.categoryId] ?? 'Uncategorized',
        item.source,
        item.unit,
        item.priority,
        item.plannedQty,
        item.packedOutboundQty,
        item.acquiredQty,
        item.consumedQty,
        item.discardedQty,
        item.lostQty,
        q.availableActiveQty,
        item.returnRequirement,
        item.packedReturnQty,
        item.verifiedHomeQty,
        q.lifecycleStatusLabel,
      ]);
    }
    return const ListToCsvConverter().convert(rows);
  }

  Future<String> exportJourneyPlainText(String journeyId) async {
    final journey = await (db.select(db.journeys)..where((t) => t.id.equals(journeyId))).getSingle();
    final items = await (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();

    final buf = StringBuffer()
      ..writeln('${journey.name} (${journey.tripType})')
      ..writeln('--- PACKING LIST (FROM HOME) ---');

    for (final i in items.where((x) => x.source == 'home')) {
      final mark = i.quantities.isOutboundFullyPacked ? '[x]' : '[ ]';
      buf.writeln('$mark ${formatQty(i.plannedQty, i.unit)} ${i.name}');
    }

    final acquired = items.where((x) => x.acquiredQty > 0).toList();
    if (acquired.isNotEmpty) {
      buf.writeln('\n--- ON-THE-GO ACQUISITIONS ---');
      for (final i in acquired) {
        buf.writeln('- ${formatQty(i.acquiredQty, i.unit)} ${i.name} (${i.source})');
      }
    }

    final toReturn = items.where((x) => x.quantities.returnChecklistQty > 0 || x.lostQty > 0).toList();
    if (toReturn.isNotEmpty) {
      buf.writeln('\n--- RETURN CHECKLIST ---');
      for (final i in toReturn) {
        final q = i.quantities;
        final mark = q.isVerifiedHomeComplete ? '[HOME]' : (q.isReturnFullyPacked ? '[PACKED]' : '[ ]');
        final lostNote = i.lostQty > 0 ? ' (LOST: ${formatQty(i.lostQty)})' : '';
        buf.writeln('$mark ${formatQty(q.returnChecklistQty, i.unit)} ${i.name}$lostNote');
      }
    }
    return buf.toString();
  }

  Future<Uint8List> exportJourneyPdfBytes(String journeyId) async {
    final journey = await (db.select(db.journeys)..where((t) => t.id.equals(journeyId))).getSingle();
    final items = await (db.select(db.journeyItems)
          ..where((t) => t.journeyId.equals(journeyId) & t.deletedAt.isNull()))
        .get();

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(journey.name, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 4),
                pw.Text('Type: ${journey.tripType}  |  Status: ${journey.status}'),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text('Packing List (From Home)', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Item', 'Planned', 'Packed', 'Status'],
            data: items
                .where((i) => i.source == 'home')
                .map((i) => [
                      i.name,
                      formatQty(i.plannedQty, i.unit),
                      formatQty(i.packedOutboundQty, i.unit),
                      i.quantities.lifecycleStatusLabel,
                    ])
                .toList(),
          ),
          pw.SizedBox(height: 16),
          pw.Text('Return Checklist (Auto-Generated)', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Item', 'Active Qty', 'Return Packed', 'Verified Home', 'Status'],
            data: items
                .where((i) => i.quantities.returnChecklistQty > 0 || i.lostQty > 0)
                .map((i) => [
                      i.name,
                      formatQty(i.quantities.returnChecklistQty, i.unit),
                      formatQty(i.packedReturnQty, i.unit),
                      formatQty(i.verifiedHomeQty, i.unit),
                      i.quantities.lifecycleStatusLabel,
                    ])
                .toList(),
          ),
        ],
      ),
    );
    return doc.save();
  }

  Future<File> writeExportFile(String filename, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, filename));
    return file.writeAsBytes(bytes, flush: true);
  }
}
