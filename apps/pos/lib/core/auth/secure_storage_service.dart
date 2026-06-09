import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

import '../../shared/constants/app_constants.dart';
import '../database/local_database.dart';

class SecureStorageService {
  SecureStorageService._();
  static final SecureStorageService instance = SecureStorageService._();

  static const _storage = FlutterSecureStorage(
    wOptions: WindowsOptions(useBackwardCompatibility: false),
  );

  // ── Device identity ───────────────────────────────────────────────────────

  Future<String> getOrCreateHardwareId() async {
    var id = await _read(AppConstants.keyHardwareId);
    if (id == null) {
      id = const Uuid().v4();
      await _write(AppConstants.keyHardwareId, id);
    }
    return id;
  }

  Future<String?> getDevicePublicId() => _read(AppConstants.keyDevicePublicId);
  Future<void> setDevicePublicId(String id) => _write(AppConstants.keyDevicePublicId, id);

  // ── License token ─────────────────────────────────────────────────────────

  Future<String?> getLicenseToken() => _read(AppConstants.keyLicenseToken);
  Future<void> setLicenseToken(String token) => _write(AppConstants.keyLicenseToken, token);
  Future<void> clearLicenseToken() => _delete(AppConstants.keyLicenseToken);

  // ── Session token ─────────────────────────────────────────────────────────

  Future<String?> getSessionToken() => _read(AppConstants.keySessionToken);
  Future<void> setSessionToken(String token) => _write(AppConstants.keySessionToken, token);
  Future<void> clearSessionToken() => _delete(AppConstants.keySessionToken);

  // ── License key ───────────────────────────────────────────────────────────

  Future<String?> getLicenseKey() => _read(AppConstants.keyLicenseKey);
  Future<void> setLicenseKey(String key) => _write(AppConstants.keyLicenseKey, key);

  // ── Business context ──────────────────────────────────────────────────────
  // Written during activation, read on every sale/customer/product operation.
  // Uses BOTH SecureStorage AND SQLite config as backup — so it survives
  // any SecureStorage read failures on Windows.

  Future<void> setBusinessContext({
    required String businessId,
    required String businessName,
    required String branchId,
  }) async {
    await Future.wait([
      _write(AppConstants.keyBusinessId,   businessId),
      _write(AppConstants.keyBusinessName, businessName),
      _write(AppConstants.keyBranchId,     branchId),
    ]);
    // Also persist to SQLite config as a reliable fallback
    final db = LocalDatabase.instance;
    for (final entry in {
      AppConstants.keyBusinessId:   businessId,
      AppConstants.keyBusinessName: businessName,
      AppConstants.keyBranchId:     branchId,
    }.entries) {
      await db.rawQuery(
        'INSERT OR REPLACE INTO config (key, value) VALUES (?, ?)',
        [entry.key, entry.value],
      );
    }
  }

  Future<String?> getBusinessId() =>
      _readWithFallback(AppConstants.keyBusinessId);

  Future<String?> getBusinessName() =>
      _readWithFallback(AppConstants.keyBusinessName);

  Future<String?> getBranchId() =>
      _readWithFallback(AppConstants.keyBranchId);

  // ── Last sync ─────────────────────────────────────────────────────────────

  Future<DateTime?> getLastSyncAt() async {
    final val = await _read(AppConstants.keyLastSyncAt);
    if (val == null) return null;
    return DateTime.fromMillisecondsSinceEpoch(int.parse(val));
  }

  Future<void> setLastSyncAt(DateTime dt) =>
      _write(AppConstants.keyLastSyncAt, dt.millisecondsSinceEpoch.toString());

  // ── PIN hashing ───────────────────────────────────────────────────────────

  static String hashPin(String pin) {
    final bytes = utf8.encode(pin);
    return sha256.convert(bytes).toString();
  }

  static bool verifyPin(String pin, String hash) => hashPin(pin) == hash;

  // ── Full clear ────────────────────────────────────────────────────────────

  Future<void> clearAll() => _storage.deleteAll();

  // ── Internal helpers ──────────────────────────────────────────────────────

  /// Read from SecureStorage; fall back to SQLite config if null or error.
  Future<String?> _readWithFallback(String key) async {
    final val = await _read(key);
    if (val != null) return val;

    // Fallback: read from SQLite config table
    try {
      final db   = LocalDatabase.instance;
      final rows = await db.query('config', where: 'key = ?', whereArgs: [key]);
      if (rows.isNotEmpty) {
        final v = rows.first['value'] as String?;
        if (v != null) {
          // Restore to SecureStorage for next time
          await _write(key, v);
        }
        return v;
      }
    } catch (e) {
      debugPrint('[Storage] SQLite fallback failed for $key: $e');
    }
    return null;
  }

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (e) {
      debugPrint('[Storage] Read failed for $key: $e');
      return null;
    }
  }

  Future<void> _write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (e) {
      debugPrint('[Storage] Write failed for $key: $e');
    }
  }

  Future<void> _delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (e) {
      debugPrint('[Storage] Delete failed for $key: $e');
    }
  }
}
