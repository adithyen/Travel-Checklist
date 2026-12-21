import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travel_checklist/core/parsers/bulk_item_parser.dart';
import 'package:travel_checklist/core/security/e2ee_service.dart';
import 'package:travel_checklist/core/smart/smart_packing_rules.dart';
import 'package:travel_checklist/data/backup/backup_service.dart';
import 'package:travel_checklist/data/local/database.dart';
import 'package:travel_checklist/data/repositories/travel_repository.dart';
import 'package:travel_checklist/app/providers.dart';
import 'package:travel_checklist/main.dart';

void main() {
  late AppDatabase db;
  late TravelRepository repo;
  late BackupService backup;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    repo = TravelRepository(db);
    backup = BackupService(db);
  });

  tearDown(() async {
    await db.close();
  });

  group('Core 3-List & Inventory Lifecycle Rules', () {
    test('Noodles scenario: 5 packed + 3 acquired - 4 consumed - 1 discarded = 3 return', () async {
      final journeyId = await repo.createJourney(
        name: 'North India IV',
        tripType: 'iv_tour',
        startAt: DateTime(2026, 12, 22),
        expectedReturnAt: DateTime(2026, 12, 28),
      );

      final itemId = await repo.addPackingItem(
        journeyId: journeyId,
        name: 'Instant Noodles',
        quantity: 5,
        unit: 'packets',
        itemType: 'consumable',
        returnRequirement: 'must_return',
      );

      // Unpacked items must NOT appear on Return Checklist
      var item = (await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle());
      expect(item.quantities.returnChecklistQty, 0);

      // Pack 5 packets from home
      await repo.setOutboundPackedQty(journeyItemId: itemId, packedQty: 5);
      item = (await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle());
      expect(item.quantities.totalAcquiredInventory, 5);
      expect(item.quantities.returnChecklistQty, 5);

      // Acquire 3 more packets during trip
      await repo.acquireMoreOnExistingItem(journeyItemId: itemId, additionalQty: 3);
      item = (await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle());
      expect(item.quantities.totalAcquiredInventory, 8);

      // Consume 4 packets and discard 1 packet
      final evConsume = await repo.applyDisposition(journeyItemId: itemId, action: 'consumed', delta: 4);
      await repo.applyDisposition(journeyItemId: itemId, action: 'discarded', delta: 1);

      item = (await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle());
      expect(item.quantities.availableActiveQty, 3);
      expect(item.quantities.returnChecklistQty, 3);
      expect(item.quantities.isFullyDepletedInactive, false);

      // Prevent consuming more than available (3) -> throws StateError
      await expectLater(
        () => repo.applyDisposition(journeyItemId: itemId, action: 'consumed', delta: 4),
        throwsStateError,
      );

      // Undo consumption of 4 -> restores to 7 active
      await repo.undoEvent(evConsume);
      item = (await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle());
      expect(item.quantities.availableActiveQty, 7);

      // Fully consume remaining 7 -> moves out of active return checklist while preserving history
      await repo.applyDisposition(journeyItemId: itemId, action: 'consumed', delta: 7);
      item = (await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle());
      expect(item.quantities.availableActiveQty, 0);
      expect(item.quantities.returnChecklistQty, 0);
      expect(item.quantities.isFullyDepletedInactive, true);
    });

    test('Independent outbound, return packing, and verified-home confirmations', () async {
      final journeyId = await repo.createJourney(
        name: 'Goa Trip',
        tripType: 'vacation',
        startAt: DateTime(2026, 12, 22),
      );
      final itemId = await repo.addPackingItem(
        journeyId: journeyId,
        name: 'Winter Jacket',
        quantity: 2,
        unit: 'pieces',
      );

      // Partial outbound pack: 1 of 2
      await repo.setOutboundPackedQty(journeyItemId: itemId, packedQty: 1);
      var item = await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle();
      expect(item.quantities.isOutboundPartiallyPacked, true);
      expect(item.quantities.returnChecklistQty, 1);
      expect(item.packedReturnQty, 0);
      expect(item.verifiedHomeQty, 0);

      // Pack for return without marking verified home
      await repo.toggleReturnPacked(itemId);
      item = await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle();
      expect(item.quantities.isReturnFullyPacked, true);
      expect(item.quantities.isVerifiedHomeComplete, false);

      // Verify home separately
      await repo.toggleVerifiedHome(itemId);
      item = await (db.select(db.journeyItems)..where((t) => t.id.equals(itemId))).getSingle();
      expect(item.quantities.isVerifiedHomeComplete, true);
    });

    test('Lost/recover, lend/retrieve, and borrow/return lifecycles', () async {
      final jId = await repo.createJourney(
        name: 'Trek',
        tripType: 'trekking',
        startAt: DateTime(2026, 12, 22),
      );

      final cameraId = await repo.addPackingItem(journeyId: jId, name: 'Action Cam', quantity: 1);
      await repo.toggleOutboundPacked(cameraId);

      // Lend to companion
      await repo.applyDisposition(journeyItemId: cameraId, action: 'lent', delta: 1, personName: 'Rahul');
      var cam = await (db.select(db.journeyItems)..where((t) => t.id.equals(cameraId))).getSingle();
      expect(cam.quantities.hasUnresolvedObligations, true);
      expect(cam.quantities.inHandQty, 0);

      // Retrieve from borrower
      await repo.applyDisposition(journeyItemId: cameraId, action: 'recovered_from_borrower', delta: 1);
      cam = await (db.select(db.journeyItems)..where((t) => t.id.equals(cameraId))).getSingle();
      expect(cam.lentQty, 0);
      expect(cam.quantities.inHandQty, 1);

      // Mark lost -> remains unresolved; then recover
      await repo.applyDisposition(journeyItemId: cameraId, action: 'lost', delta: 1);
      cam = await (db.select(db.journeyItems)..where((t) => t.id.equals(cameraId))).getSingle();
      expect(cam.lostQty, 1);
      expect(cam.quantities.hasUnresolvedObligations, true);

      await repo.applyDisposition(journeyItemId: cameraId, action: 'recovered', delta: 1);
      cam = await (db.select(db.journeyItems)..where((t) => t.id.equals(cameraId))).getSingle();
      expect(cam.lostQty, 0);

      // Borrowed item returned to owner
      final tripId = await repo.addOnTheGoItem(
        journeyId: jId,
        name: 'Tripod',
        source: 'borrowed',
        ownerName: 'Sneha',
        quantity: 1,
      );
      await repo.applyDisposition(journeyItemId: tripId, action: 'returned_to_owner', delta: 1);
      final tripod = await (db.select(db.journeyItems)..where((t) => t.id.equals(tripId))).getSingle();
      expect(tripod.quantities.isFullyDepletedInactive, true);
    });

    test('Multi-bag quantity splitting and weight summary', () async {
      final jId = await repo.createJourney(name: 'Split Test', tripType: 'holiday', startAt: DateTime(2026, 12, 22));
      final backpackId = await repo.createBag(journeyId: jId, name: 'Backpack', emptyWeightGrams: 600);
      final suitcaseId = await repo.createBag(journeyId: jId, name: 'Suitcase', emptyWeightGrams: 3000);

      final socksId = await repo.addPackingItem(
        journeyId: jId,
        name: 'Socks',
        quantity: 4,
        unit: 'pairs',
        unitWeightGrams: 50,
      );

      await repo.setItemAllocations(
        journeyItemId: socksId,
        splits: [
          (bagId: backpackId, compartmentId: null, quantity: 2),
          (bagId: suitcaseId, compartmentId: null, quantity: 2),
        ],
      );

      final bags = await (db.select(db.bags)..where((t) => t.journeyId.equals(jId))).get();
      final items = await (db.select(db.journeyItems)..where((t) => t.journeyId.equals(jId))).get();
      final allocs = await db.select(db.itemAllocations).get();
      final summaries = repo.computeBagWeights(bagsList: bags, itemsList: items, allocations: allocs);

      final bp = summaries.firstWhere((s) => s.bag.id == backpackId);
      final sc = summaries.firstWhere((s) => s.bag.id == suitcaseId);
      expect(bp.totalGrams, 700); // 600 + 2*50
      expect(sc.totalGrams, 3100); // 3000 + 2*50

      // Edit/delete bags, compartments, and allocated items
      await repo.addCompartment(bagId: backpackId, name: 'Front Pocket');
      var comps = await repo.watchCompartmentsForBag(backpackId).first;
      expect(comps.length, 1);
      await repo.updateCompartment(compartmentId: comps.first.id, name: 'Top Zip');
      comps = await repo.watchCompartmentsForBag(backpackId).first;
      expect(comps.first.name, 'Top Zip');

      await repo.assignItemToBag(
        journeyItemId: socksId,
        bagId: backpackId,
        compartmentId: comps.first.id,
        quantity: 1,
      );
      var liveAllocs = await repo.watchJourneyAllocations(jId).first;
      final topZipAlloc = liveAllocs.firstWhere((a) => a.compartmentId == comps.first.id);
      await repo.updateAllocation(
        allocationId: topZipAlloc.id,
        bagId: backpackId,
        compartmentId: comps.first.id,
        quantity: 3,
      );
      liveAllocs = await repo.watchJourneyAllocations(jId).first;
      expect(liveAllocs.firstWhere((a) => a.id == topZipAlloc.id).quantity, 3);

      await repo.deleteCompartment(comps.first.id);
      comps = await repo.watchCompartmentsForBag(backpackId).first;
      expect(comps.isEmpty, true);
      liveAllocs = await repo.watchJourneyAllocations(jId).first;
      expect(liveAllocs.firstWhere((a) => a.id == topZipAlloc.id).compartmentId, null);

      await repo.deleteAllocation(topZipAlloc.id);
      await repo.updateBag(bagId: suitcaseId, name: 'Large Hardcase', maxWeightGrams: 20000);
      var bagsNow = await repo.watchBags(jId).first;
      expect(bagsNow.firstWhere((b) => b.id == suitcaseId).name, 'Large Hardcase');

      await repo.deleteBag(suitcaseId);
      bagsNow = await repo.watchBags(jId).first;
      expect(bagsNow.any((b) => b.id == suitcaseId), false);
    });

    test('Independent checkpoints preserve history after later purchases', () async {
      final jId = await repo.createJourney(
        name: 'IV',
        tripType: 'iv_tour',
        startAt: DateTime(2026, 12, 22),
        autoCreateCheckpoints: false,
      );
      final chargerId = await repo.addPackingItem(journeyId: jId, name: 'Charger', quantity: 1);
      await repo.toggleOutboundPacked(chargerId);

      // Checkpoint 1: Delhi hotel
      final cp1 = await repo.createCheckpoint(journeyId: jId, name: 'Delhi Hotel Checkout');
      final cp1Verifs = await (db.select(db.checkpointVerifications)..where((t) => t.checkpointId.equals(cp1))).get();
      expect(cp1Verifs.length, 1);
      await repo.setCheckpointVerificationStatus(verificationId: cp1Verifs.first.id, status: 'verified');
      await repo.completeCheckpoint(cp1);

      // Purchase souvenir AFTER checkpoint 1
      await repo.addOnTheGoItem(journeyId: jId, name: 'Pashmina Shawl', source: 'souvenir', quantity: 1);

      // Checkpoint 1 must remain 1/1 (historical snapshot unchanged)
      final cp1Done = await (db.select(db.checkpoints)..where((t) => t.id.equals(cp1))).getSingle();
      expect(cp1Done.totalExpectedItemsSnapshot, 1);
      expect(cp1Done.verifiedItemsSnapshot, 1);

      // Checkpoint 2 includes both Charger + Pashmina Shawl independently unverified
      final cp2 = await repo.createCheckpoint(journeyId: jId, name: 'Boarding Return Train');
      final cp2Verifs = await (db.select(db.checkpointVerifications)..where((t) => t.checkpointId.equals(cp2))).get();
      expect(cp2Verifs.length, 2);
      expect(cp2Verifs.every((v) => v.status == 'pending'), true);

      // Insert unplanned checkpoint C2 strictly BETWEEN cp1 (0) and cp2 (1), then delete it
      final cpMid = await repo.createCheckpoint(
        journeyId: jId,
        name: 'Extra Stay C2',
        insertAtIndex: 1,
      );
      var ordered = await repo.watchCheckpoints(jId).first;
      expect(ordered.map((c) => c.id).toList(), [cp1, cpMid, cp2]);

      await repo.deleteCheckpoint(cpMid);
      ordered = await repo.watchCheckpoints(jId).first;
      expect(ordered.map((c) => c.id).toList(), [cp1, cp2]);

      // Selective Repack (Fresh-up stop): add item split across bags directly during addPackingItem
      final daypackId = await repo.createBag(journeyId: jId, name: 'Daypack');
      final suitcaseId = await repo.createBag(journeyId: jId, name: 'Big Suitcase');
      final towelId = await repo.addPackingItem(
        journeyId: jId,
        name: 'Face Towel',
        quantity: 2,
        bagSplits: [
          (bagId: daypackId, compartmentId: null, quantity: 1),
          (bagId: suitcaseId, compartmentId: null, quantity: 1),
        ],
      );
      await repo.toggleOutboundPacked(towelId);
      final winterCoatId = await repo.addPackingItem(
        journeyId: jId,
        name: 'Winter Coat',
        quantity: 1,
        bagId: suitcaseId,
      );
      await repo.toggleOutboundPacked(winterCoatId);
      final selCp = await repo.createCheckpoint(
        journeyId: jId,
        name: 'Fresh-up Highway Stop',
        selectiveBagIds: [daypackId],
      );
      final selVerifs = await repo.watchCheckpointVerifications(selCp).first;
      expect(selVerifs.map((v) => v.journeyItemId).toSet(), {towelId});
      expect(selVerifs.first.expectedQtySnapshot, 1.0); // split qty in daypackId (NOT total 2.0)
      expect(selVerifs.any((v) => v.journeyItemId == winterCoatId), false);

      // Updating split allocation syncs pending selective checkpoint count automatically
      final daypackAlloc = (await repo.watchJourneyAllocations(jId).first)
          .firstWhere((a) => a.journeyItemId == towelId && a.bagId == daypackId);
      await repo.updateAllocation(
        allocationId: daypackAlloc.id,
        bagId: daypackId,
        compartmentId: null,
        quantity: 2,
      );
      await repo.syncPendingCheckpointItems(selCp);
      final resyncedSelVerifs = await repo.watchCheckpointVerifications(selCp).first;
      expect(resyncedSelVerifs.first.expectedQtySnapshot, 2.0);

      // Edit existing checkpoint after creation (rename & switch Full <-> Selective) & reorder stops
      await repo.updateCheckpoint(
        checkpointId: cp2,
        name: 'Updated Return Train Stop',
        selectiveBagIds: [suitcaseId],
      );
      final cp2VerifsUpdated = await repo.watchCheckpointVerifications(cp2).first;
      expect(cp2VerifsUpdated.map((v) => v.journeyItemId).toSet(), {towelId, winterCoatId});

      await repo.reorderCheckpoints(jId, [selCp, cp2, cp1]);
      final reordered = await repo.watchCheckpoints(jId).first;
      expect(reordered.map((c) => c.id).toList(), [selCp, cp2, cp1]);
    });

    test('Journey duplication, completion check, backup & invalid import rejection', () async {
      final jId = await repo.createJourney(name: 'Old Trip', tripType: 'weekend', startAt: DateTime(2026, 12, 1));
      final itemId = await repo.addPackingItem(journeyId: jId, name: 'Wallet', quantity: 1, priority: 'essential');
      await repo.toggleOutboundPacked(itemId);
      await repo.addOnTheGoItem(journeyId: jId, name: 'Coffee Pack', source: 'purchased', quantity: 1);

      // Completion check flags unverified essential Wallet
      final check = await repo.checkCompletionReadiness(jId);
      expect(check.hasWarnings, true);
      expect(check.unverifiedEssentialCount, 1);

      // Duplicate journey resets confirmations and omits on-the-go purchases
      final dupId = await repo.duplicateJourney(
        sourceJourneyId: jId,
        newName: 'New Weekend',
        newStartAt: DateTime(2026, 12, 20),
      );
      final dupItems = await (db.select(db.journeyItems)..where((t) => t.journeyId.equals(dupId))).get();
      expect(dupItems.length, 1);
      expect(dupItems.first.name, 'Wallet');
      expect(dupItems.first.packedOutboundQty, 0);

      // Backup export & validation
      final exported = await backup.buildJsonBackup(onlyJourneyId: jId);
      final preview = await backup.validateAndPreviewBackup(jsonEncode(exported));
      expect(preview.journeyCount, 1);
      expect(preview.duplicateJourneyNames, ['Old Trip']);

      // Invalid import rejection
      await expectLater(
        () => backup.validateAndPreviewBackup('{"bad": true}'),
        throwsFormatException,
      );
    });
  });

  group('Bulk Parser & Smart Rules', () {
    test('Parses multi-line checklist with units', () {
      final parsed = BulkItemParser.parse('3 T-shirts\n2 pairs of jeans\n1 power bank\n5 pairs of socks\n2 water bottles');
      expect(parsed.length, 5);
      expect(parsed[0].name, 'T-shirts');
      expect(parsed[0].quantity, 3);
      expect(parsed[1].unit, 'pairs');
      expect(parsed[1].name, 'Jeans');
      expect(parsed[4].unit, 'bottles');
    });

    test('Rule-based smart suggestions adapt to IV tour', () {
      final suggestions = SmartPackingRules.suggest(
        tripType: 'iv_tour',
        durationDays: 6,
        existingItemNamesLower: {'power bank'},
      );
      expect(suggestions.any((s) => s.name.contains('College ID')), true);
      expect(suggestions.any((s) => s.name == 'Power Bank'), false);
    });

    test('Zero-Knowledge E2EE encrypts/decrypts and rejects wrong passphrase', () async {
      final salt = E2eeService.generateSaltBase64();
      final key = await E2eeService.deriveMasterKey(passphrase: 'pass-123456', saltBase64: salt);
      final verifier = await E2eeService.createKeyVerifier(key);
      expect(await E2eeService.verifyKeyAgainstVerifier(key: key, verifierJson: verifier), true);

      const secret = '{"journeys":[{"name":"Secret Trip"}]}';
      final box = await E2eeService.encryptString(plaintext: secret, key: key);
      expect(box.ciphertext.contains('Secret Trip'), false);
      expect(
        await E2eeService.decryptString(ivBase64: box.iv, ciphertextBase64: box.ciphertext, key: key),
        secret,
      );

      final wrongKey = await E2eeService.deriveMasterKey(passphrase: 'wrong-pass', saltBase64: salt);
      expect(await E2eeService.verifyKeyAgainstVerifier(key: wrongKey, verifierJson: verifier), false);
    });
  });

  testWidgets('App boots offline without account', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
        ],
        child: const TravelChecklistApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Journeys'), findsWidgets);
    expect(find.text('Library'), findsOneWidget);
    // Unmount widget tree so Drift stream timers dispose cleanly before tearDown
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
