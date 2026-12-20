import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../backup/backup_service.dart';
import '../local/database.dart';

enum SyncStatusState { offline, synced, pending, syncing, conflict, failed }

class SyncStateSnapshot {
  const SyncStateSnapshot({
    required this.status,
    required this.pendingCount,
    required this.conflictCount,
    this.lastSyncedAt,
    this.lastError,
  });

  final SyncStatusState status;
  final int pendingCount;
  final int conflictCount;
  final DateTime? lastSyncedAt;
  final String? lastError;
}

class SyncService {
  SyncService(this.db, this.backupService);

  final AppDatabase db;
  final BackupService backupService;
  static const _uuid = Uuid();

  static const _kServerUrlKey = 'sync_server_url';
  static const _kAuthTokenKey = 'sync_auth_token';
  static const _kUserEmailKey = 'sync_user_email';
  static const _kLastCursorKey = 'sync_last_cursor';
  static const _kLastSyncedAtKey = 'sync_last_synced_at';
  static const _kDeviceIdKey = 'sync_device_id';

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_kDeviceIdKey);
    if (id == null || id.isEmpty) {
      id = _uuid.v4();
      await prefs.setString(_kDeviceIdKey, id);
    }
    return id;
  }

  Future<({String? serverUrl, String? token, String? email, DateTime? lastSyncedAt})>
      getSessionInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final syncedStr = prefs.getString(_kLastSyncedAtKey);
    return (
      serverUrl: prefs.getString(_kServerUrlKey),
      token: prefs.getString(_kAuthTokenKey),
      email: prefs.getString(_kUserEmailKey),
      lastSyncedAt: syncedStr != null ? DateTime.tryParse(syncedStr) : null,
    );
  }

  Future<void> setServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrlKey, url.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAuthTokenKey);
    await prefs.remove(_kUserEmailKey);
    await prefs.remove(_kLastCursorKey);
  }

  Future<void> authenticate({
    required String serverUrl,
    required String email,
    required String password,
    required bool isSignUp,
    String? name,
  }) async {
    final cleanUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final endpoint = isSignUp ? '$cleanUrl/api/auth/register' : '$cleanUrl/api/auth/login';
    final res = await http.post(
      Uri.parse(endpoint),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'email': email.trim(),
        'password': password,
        if (name != null && name.trim().isNotEmpty) 'name': name.trim(),
      }),
    );
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(body['error'] ?? 'Authentication failed (${res.statusCode})');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrlKey, cleanUrl);
    await prefs.setString(_kAuthTokenKey, body['token'] as String);
    await prefs.setString(_kUserEmailKey, (body['user']?['email'] as String?) ?? email.trim());
  }

  Future<SyncStateSnapshot> syncNow({bool uploadLocalSnapshot = false}) async {
    final session = await getSessionInfo();
    final pendingRows = await (db.select(db.syncOutbox)
          ..where((t) => t.syncedAt.isNull()))
        .get();
    final unresolvedConflicts = await (db.select(db.syncConflicts)
          ..where((t) => t.isResolved.equals(false)))
        .get();

    if (session.serverUrl == null || session.token == null) {
      return SyncStateSnapshot(
        status: SyncStatusState.offline,
        pendingCount: pendingRows.length,
        conflictCount: unresolvedConflicts.length,
        lastSyncedAt: session.lastSyncedAt,
      );
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final deviceId = await getOrCreateDeviceId();
      final cursor = prefs.getString(_kLastCursorKey);

      final snapshot = await backupService.buildJsonBackup();
      final res = await http.post(
        Uri.parse('${session.serverUrl}/api/sync'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${session.token}',
        },
        body: jsonEncode({
          'deviceId': deviceId,
          'cursor': cursor,
          'uploadLocalSnapshot': uploadLocalSnapshot || cursor == null,
          'snapshot': snapshot,
          'outbox': pendingRows
              .map((r) => {
                    'id': r.id,
                    'entityType': r.entityType,
                    'entityId': r.entityId,
                    'operation': r.operation,
                    'payload': jsonDecode(r.payloadJson),
                    'idempotencyKey': r.idempotencyKey,
                    'createdAt': r.createdAt.toIso8601String(),
                  })
              .toList(),
        }),
      );

      if (res.statusCode < 200 || res.statusCode >= 300) {
        return SyncStateSnapshot(
          status: SyncStatusState.failed,
          pendingCount: pendingRows.length,
          conflictCount: unresolvedConflicts.length,
          lastSyncedAt: session.lastSyncedAt,
          lastError: 'Server returned ${res.statusCode}',
        );
      }

      final data = jsonDecode(res.body) as Map<String, dynamic>;
      final now = DateTime.now().toUtc();

      // Mark pushed outbox rows synced
      if (pendingRows.isNotEmpty) {
        await (db.update(db.syncOutbox)
              ..where((t) => t.id.isIn(pendingRows.map((r) => r.id).toList())))
            .write(SyncOutboxCompanion(syncedAt: Value(now)));
      }

      // Record any detected conflicts without silent data loss
      final conflicts = (data['conflicts'] as List?) ?? [];
      for (final c in conflicts) {
        final cm = c as Map<String, dynamic>;
        await db.into(db.syncConflicts).insert(
              SyncConflictsCompanion.insert(
                id: cm['id'] as String? ?? _uuid.v4(),
                entityType: cm['entityType'] as String? ?? 'journey_item',
                entityId: cm['entityId'] as String? ?? '',
                title: cm['title'] as String? ?? 'Sync conflict',
                localJson: jsonEncode(cm['local'] ?? {}),
                remoteJson: jsonEncode(cm['remote'] ?? {}),
                reason: cm['reason'] as String? ?? 'Concurrent edit detected',
                createdAt: now,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }

      // Merge remote snapshot safely if present
      if (data['remoteSnapshot'] is Map<String, dynamic>) {
        final remote = data['remoteSnapshot'] as Map<String, dynamic>;
        final preview = await backupService.validateAndPreviewBackup(jsonEncode(remote));
        await backupService.restoreFromPreview(preview, skipExisting: false);
      }

      if (data['nextCursor'] is String) {
        await prefs.setString(_kLastCursorKey, data['nextCursor'] as String);
      }
      await prefs.setString(_kLastSyncedAtKey, now.toIso8601String());

      final remainingConflicts = await (db.select(db.syncConflicts)
            ..where((t) => t.isResolved.equals(false)))
          .get();

      return SyncStateSnapshot(
        status: remainingConflicts.isNotEmpty
            ? SyncStatusState.conflict
            : SyncStatusState.synced,
        pendingCount: 0,
        conflictCount: remainingConflicts.length,
        lastSyncedAt: now,
      );
    } catch (e) {
      return SyncStateSnapshot(
        status: SyncStatusState.failed,
        pendingCount: pendingRows.length,
        conflictCount: unresolvedConflicts.length,
        lastSyncedAt: session.lastSyncedAt,
        lastError: e.toString(),
      );
    }
  }
}
