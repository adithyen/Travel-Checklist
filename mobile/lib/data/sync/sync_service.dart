import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../core/security/e2ee_service.dart';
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
    this.e2eeActive = false,
    this.vaultVersion,
  });

  final SyncStatusState status;
  final int pendingCount;
  final int conflictCount;
  final DateTime? lastSyncedAt;
  final String? lastError;
  final bool e2eeActive;
  final int? vaultVersion;
}

class SyncService {
  SyncService(this.db, this.backupService);

  final AppDatabase db;
  final BackupService backupService;
  static const _uuid = Uuid();

  static const defaultServerUrl = 'https://travel-checklist-livid.vercel.app';

  static const _kServerUrlKey = 'sync_server_url';
  static const _kAuthTokenKey = 'sync_auth_token';
  static const _kUserEmailKey = 'sync_user_email';
  static const _kUserNameKey = 'sync_user_name';
  static const _kLastCursorKey = 'sync_last_cursor';
  static const _kLastSyncedAtKey = 'sync_last_synced_at';
  static const _kDeviceIdKey = 'sync_device_id';
  static const _kE2eePassphraseKey = 'sync_e2ee_passphrase';
  static const _kVaultVersionKey = 'sync_vault_version';

  Future<String> getOrCreateDeviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_kDeviceIdKey);
    if (id == null || id.isEmpty) {
      id = _uuid.v4();
      await prefs.setString(_kDeviceIdKey, id);
    }
    return id;
  }

  Future<({
    String? serverUrl,
    String? token,
    String? email,
    String? name,
    DateTime? lastSyncedAt,
    String? savedPassphrase,
    int? vaultVersion,
  })> getSessionInfo() async {
    final prefs = await SharedPreferences.getInstance();
    final syncedStr = prefs.getString(_kLastSyncedAtKey);
    return (
      serverUrl: prefs.getString(_kServerUrlKey) ?? defaultServerUrl,
      token: prefs.getString(_kAuthTokenKey),
      email: prefs.getString(_kUserEmailKey),
      name: prefs.getString(_kUserNameKey),
      lastSyncedAt: syncedStr != null ? DateTime.tryParse(syncedStr) : null,
      savedPassphrase: prefs.getString(_kE2eePassphraseKey),
      vaultVersion: prefs.getInt(_kVaultVersionKey),
    );
  }

  Future<void> setServerUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrlKey, url.trim().replaceAll(RegExp(r'/+$'), ''));
  }

  Future<void> saveE2eePassphrase(String? passphrase) async {
    final prefs = await SharedPreferences.getInstance();
    if (passphrase == null || passphrase.isEmpty) {
      await prefs.remove(_kE2eePassphraseKey);
    } else {
      await prefs.setString(_kE2eePassphraseKey, passphrase);
    }
  }

  Future<void> signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kAuthTokenKey);
    await prefs.remove(_kUserEmailKey);
    await prefs.remove(_kUserNameKey);
    await prefs.remove(_kLastCursorKey);
    await prefs.remove(_kVaultVersionKey);
  }

  /// Signs in via Google OAuth 2.0 using Chrome Custom Tabs -> `repack://auth`.
  Future<void> signInWithGoogle({String serverUrl = defaultServerUrl}) async {
    final cleanUrl = serverUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final authUrl = '$cleanUrl/api/auth/google?platform=mobile';
    final result = await FlutterWebAuth2.authenticate(
      url: authUrl,
      callbackUrlScheme: 'repack',
    );
    final uri = Uri.parse(result);
    final token = uri.queryParameters['token'];
    final email = uri.queryParameters['email'];
    final name = uri.queryParameters['name'];
    if (token == null || token.isEmpty) {
      throw Exception('Google sign-in did not return a session token.');
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kServerUrlKey, cleanUrl);
    await prefs.setString(_kAuthTokenKey, token);
    if (email != null) await prefs.setString(_kUserEmailKey, email);
    if (name != null) await prefs.setString(_kUserNameKey, name);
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
    if (body['user']?['name'] is String) {
      await prefs.setString(_kUserNameKey, body['user']['name'] as String);
    }
  }

  /// Zero-Knowledge E2EE Vault Sync:
  /// 1. Pulls `/api/vault` (`e2eeSalt`, `e2eeVerifier`, encrypted `vault`).
  /// 2. Derives AES-256-GCM key locally from [passphrase] (never transmitted!).
  /// 3. Verifies passphrase locally against `e2eeVerifier` if present.
  /// 4. Decrypts remote vault locally and merges into SQLite without wiping offline data.
  /// 5. Encrypts updated local snapshot locally and uploads ONLY ciphertext (`PUT /api/vault`).
  Future<SyncStateSnapshot> syncEncryptedVault({
    required String passphrase,
    bool rememberPassphraseOnDevice = true,
  }) async {
    final session = await getSessionInfo();
    final pendingRows = await (db.select(db.syncOutbox)..where((t) => t.syncedAt.isNull())).get();
    final unresolvedConflicts =
        await (db.select(db.syncConflicts)..where((t) => t.isResolved.equals(false))).get();

    if (session.serverUrl == null || session.token == null) {
      return SyncStateSnapshot(
        status: SyncStatusState.offline,
        pendingCount: pendingRows.length,
        conflictCount: unresolvedConflicts.length,
        lastSyncedAt: session.lastSyncedAt,
      );
    }

    if (passphrase.trim().length < 6) {
      throw Exception('Encryption passphrase must be at least 6 characters.');
    }

    final prefs = await SharedPreferences.getInstance();
    if (rememberPassphraseOnDevice) {
      await prefs.setString(_kE2eePassphraseKey, passphrase);
    }

    final getRes = await http.get(
      Uri.parse('${session.serverUrl}/api/vault'),
      headers: {'Authorization': 'Bearer ${session.token}'},
    );
    if (getRes.statusCode < 200 || getRes.statusCode >= 300) {
      throw Exception('Failed to load encrypted vault (${getRes.statusCode}).');
    }

    final remoteData = jsonDecode(getRes.body) as Map<String, dynamic>;
    final salt = (remoteData['e2eeSalt'] as String?) ?? E2eeService.generateSaltBase64();
    final verifier = remoteData['e2eeVerifier'] as String?;
    final remoteVault = remoteData['vault'] as Map<String, dynamic>?;

    final key = await E2eeService.deriveMasterKey(
      passphrase: passphrase,
      saltBase64: salt,
    );

    if (verifier != null) {
      final ok = await E2eeService.verifyKeyAgainstVerifier(key: key, verifierJson: verifier);
      if (!ok) {
        throw Exception('Incorrect encryption passphrase. Unable to unlock your E2EE vault.');
      }
    }

    int? expectedVersion;
    if (remoteVault != null) {
      expectedVersion = remoteVault['version'] as int?;
      final plaintextJson = await E2eeService.decryptString(
        ivBase64: remoteVault['iv'] as String,
        ciphertextBase64: remoteVault['ciphertext'] as String,
        key: key,
      );
      final preview = await backupService.validateAndPreviewBackup(plaintextJson);
      await backupService.restoreFromPreview(preview, skipExisting: false);
    }

    // Encrypt full local snapshot strictly on-device before uploading
    final localSnapshot = await backupService.buildJsonBackup();
    final encrypted = await E2eeService.encryptString(
      plaintext: jsonEncode(localSnapshot),
      key: key,
    );
    final newVerifier = verifier ?? await E2eeService.createKeyVerifier(key);

    final putRes = await http.put(
      Uri.parse('${session.serverUrl}/api/vault'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${session.token}',
      },
      body: jsonEncode({
        'iv': encrypted.iv,
        'ciphertext': encrypted.ciphertext,
        'e2eeSalt': salt,
        'e2eeVerifier': newVerifier,
        'expectedVersion': ?expectedVersion,
      }),
    );

    if (putRes.statusCode < 200 || putRes.statusCode >= 300) {
      throw Exception('Failed to upload encrypted vault (${putRes.statusCode}).');
    }

    final putBody = jsonDecode(putRes.body) as Map<String, dynamic>;
    final now = DateTime.now().toUtc();
    if (pendingRows.isNotEmpty) {
      await (db.update(db.syncOutbox)
            ..where((t) => t.id.isIn(pendingRows.map((r) => r.id).toList())))
          .write(SyncOutboxCompanion(syncedAt: Value(now)));
    }

    final version = putBody['version'] as int?;
    if (version != null) await prefs.setInt(_kVaultVersionKey, version);
    await prefs.setString(_kLastSyncedAtKey, now.toIso8601String());

    return SyncStateSnapshot(
      status: SyncStatusState.synced,
      pendingCount: 0,
      conflictCount: unresolvedConflicts.length,
      lastSyncedAt: now,
      e2eeActive: true,
      vaultVersion: version,
    );
  }

  Future<SyncStateSnapshot> syncNow({bool uploadLocalSnapshot = false}) async {
    final session = await getSessionInfo();
    if (session.token != null &&
        session.savedPassphrase != null &&
        session.savedPassphrase!.length >= 6) {
      try {
        return await syncEncryptedVault(
          passphrase: session.savedPassphrase!,
          rememberPassphraseOnDevice: true,
        );
      } catch (e) {
        final pendingRows = await (db.select(db.syncOutbox)..where((t) => t.syncedAt.isNull())).get();
        return SyncStateSnapshot(
          status: SyncStatusState.failed,
          pendingCount: pendingRows.length,
          conflictCount: 0,
          lastSyncedAt: session.lastSyncedAt,
          lastError: e.toString(),
        );
      }
    }

    final pendingRows = await (db.select(db.syncOutbox)..where((t) => t.syncedAt.isNull())).get();
    final unresolvedConflicts =
        await (db.select(db.syncConflicts)..where((t) => t.isResolved.equals(false))).get();

    return SyncStateSnapshot(
      status: session.token == null ? SyncStatusState.offline : SyncStatusState.pending,
      pendingCount: pendingRows.length,
      conflictCount: unresolvedConflicts.length,
      lastSyncedAt: session.lastSyncedAt,
      e2eeActive: session.savedPassphrase != null,
      vaultVersion: session.vaultVersion,
    );
  }
}
