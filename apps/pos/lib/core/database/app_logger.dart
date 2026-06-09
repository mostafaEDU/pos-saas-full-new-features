import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../database/local_database.dart';
import '../auth/secure_storage_service.dart';

enum LogLevel { info, warn, error }

enum LogEvent {
  saleCreated,
  saleRefunded,
  syncSuccess,
  syncFailed,
  loginSuccess,
  loginFailed,
  pinReset,
  licenseValidated,
  licenseExpired,
  inventoryAdjusted,
  debtPayment,
  appError,
}

extension LogEventName on LogEvent {
  String get name {
    switch (this) {
      case LogEvent.saleCreated:       return 'SALE_CREATED';
      case LogEvent.saleRefunded:      return 'SALE_REFUNDED';
      case LogEvent.syncSuccess:       return 'SYNC_SUCCESS';
      case LogEvent.syncFailed:        return 'SYNC_FAILED';
      case LogEvent.loginSuccess:      return 'LOGIN_SUCCESS';
      case LogEvent.loginFailed:       return 'LOGIN_FAILED';
      case LogEvent.pinReset:          return 'PIN_RESET';
      case LogEvent.licenseValidated:  return 'LICENSE_VALIDATED';
      case LogEvent.licenseExpired:    return 'LICENSE_EXPIRED';
      case LogEvent.inventoryAdjusted: return 'INVENTORY_ADJUSTED';
      case LogEvent.debtPayment:       return 'DEBT_PAYMENT';
      case LogEvent.appError:          return 'APP_ERROR';
    }
  }
}

class AppLogger {
  AppLogger._();
  static final AppLogger instance = AppLogger._();

  final _db   = LocalDatabase.instance;
  final _uuid = const Uuid();

  // Core log method — async, writes to local SQLite
  Future<void> log(
    LogLevel level,
    LogEvent event, {
    String? detail,
  }) async {
    final businessId = await SecureStorageService.instance.getBusinessId() ?? '';
    final branchId   = await SecureStorageService.instance.getBranchId();

    final levelStr = {
      LogLevel.info:  'INFO',
      LogLevel.warn:  'WARN',
      LogLevel.error: 'ERROR',
    }[level]!;

    if (kDebugMode) {
      debugPrint('[$levelStr] ${event.name}${detail != null ? ': $detail' : ''}');
    }

    try {
      await _db.insert('app_logs', {
        'id':          _uuid.v4(),
        'business_id': businessId,
        'branch_id':   branchId,
        'level':       levelStr,
        'event':       event.name,
        'detail':      detail,
        'created_at':  DateTime.now().millisecondsSinceEpoch,
        'sync_status': 'pending',
        'synced_at':   null,
      });
    } catch (e) {
      debugPrint('[Logger] Failed to write log: $e');
    }
  }

  // These return Future<void> so callers can safely await them.
  // The previous void return type caused "This expression has type 'void'
  // and can't be used" errors at every await call site.
  Future<void> info(LogEvent event, {String? detail}) =>
      log(LogLevel.info, event, detail: detail);

  Future<void> warn(LogEvent event, {String? detail}) =>
      log(LogLevel.warn, event, detail: detail);

  Future<void> error(LogEvent event, {String? detail}) =>
      log(LogLevel.error, event, detail: detail);
}
