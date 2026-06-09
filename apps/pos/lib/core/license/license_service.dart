import 'package:dart_jsonwebtoken/dart_jsonwebtoken.dart';
import 'package:flutter/foundation.dart';

import '../../shared/constants/app_constants.dart';
import '../../shared/constants/app_config.dart';
import '../auth/secure_storage_service.dart';

enum LicenseState {
  valid,       // Token present and not expired
  expiringSoon, // Valid but within 2 days of grace expiry
  expired,     // Grace window exceeded — soft lock
  notActivated, // No token at all
  revoked,     // Server told us it's revoked on last sync
}

class LicenseCapabilities {
  final int maxBranches;
  final int maxUsers;
  final int maxDevices;
  final bool deliveryEnabled;
  final bool shiftReportsEnabled;
  final bool promotionsEnabled;
  final bool advancedReportsEnabled;
  final bool branchManagementEnabled;

  const LicenseCapabilities({
    required this.maxBranches,
    required this.maxUsers,
    required this.maxDevices,
    required this.deliveryEnabled,
    required this.shiftReportsEnabled,
    required this.promotionsEnabled,
    required this.advancedReportsEnabled,
    required this.branchManagementEnabled,
  });

  factory LicenseCapabilities.fromMap(Map<String, dynamic> map) {
    return LicenseCapabilities(
      maxBranches:              map['maxBranches'] as int,
      maxUsers:                 map['maxUsers'] as int,
      maxDevices:               map['maxDevices'] as int,
      deliveryEnabled:          map['deliveryEnabled'] as bool,
      shiftReportsEnabled:      map['shiftReportsEnabled'] as bool,
      promotionsEnabled:        map['promotionsEnabled'] as bool,
      advancedReportsEnabled:   map['advancedReportsEnabled'] as bool,
      branchManagementEnabled:  map['branchManagementEnabled'] as bool,
    );
  }

  bool get isUnlimitedBranches => maxBranches == -1;
  bool get isUnlimitedUsers    => maxUsers == -1;
}

class LicenseStatus {
  final LicenseState state;
  final LicenseCapabilities? capabilities;
  final String? businessId;
  final String? plan;
  final DateTime? expiresAt;

  const LicenseStatus({
    required this.state,
    this.capabilities,
    this.businessId,
    this.plan,
    this.expiresAt,
  });

  bool get canOperate =>
      state == LicenseState.valid || state == LicenseState.expiringSoon;

  Duration? get timeUntilExpiry =>
      expiresAt?.difference(DateTime.now());
}

class LicenseService {
  LicenseService._();
  static final LicenseService instance = LicenseService._();

  // NOTE: In production use RS256 with your public key here.
  // For HS256 (current backend config), use the shared secret.
  // Keep this in a config file that's not committed to git.
  // Must match JWT_SECRET in apps/api/.env — see lib/shared/constants/app_config.dart

  /// Validates the stored license token fully offline.
  /// Called on every app startup before showing the PIN screen.
  Future<LicenseStatus> validateLocally() async {
    final token = await SecureStorageService.instance.getLicenseToken();

    if (token == null) {
      return const LicenseStatus(state: LicenseState.notActivated);
    }

    try {
      final jwt = JWT.verify(token, SecretKey(AppConfig.jwtSecret));
      final payload = jwt.payload as Map<String, dynamic>;

      final expiresAt = DateTime.fromMillisecondsSinceEpoch(
        (payload['expiresAt'] as int) * 1000,
      );

      final now = DateTime.now();
      final timeLeft = expiresAt.difference(now);

      LicenseState state;
      if (timeLeft.isNegative) {
        state = LicenseState.expired;
      } else if (timeLeft.inDays <= 2) {
        state = LicenseState.expiringSoon;
      } else {
        state = LicenseState.valid;
      }

      final caps = LicenseCapabilities.fromMap(
        Map<String, dynamic>.from(payload['capabilities'] as Map),
      );

      return LicenseStatus(
        state: state,
        capabilities: caps,
        businessId: payload['businessId'] as String?,
        plan: payload['plan'] as String?,
        expiresAt: expiresAt,
      );
    } on JWTExpiredException {
      return const LicenseStatus(state: LicenseState.expired);
    } on JWTException catch (e) {
      debugPrint('[License] JWT validation failed: $e');
      return const LicenseStatus(state: LicenseState.expired);
    }
  }

  /// Whether a specific feature is enabled (from validated token).
  Future<bool> isFeatureEnabled(String feature) async {
    final status = await validateLocally();
    if (!status.canOperate || status.capabilities == null) return false;
    final caps = status.capabilities!;
    switch (feature) {
      case 'delivery':         return caps.deliveryEnabled;
      case 'shiftReports':     return caps.shiftReportsEnabled;
      case 'promotions':       return caps.promotionsEnabled;
      case 'advancedReports':  return caps.advancedReportsEnabled;
      case 'branchManagement': return caps.branchManagementEnabled;
      default: return false;
    }
  }
}
