import 'app_config.dart';
class AppConstants {
  AppConstants._();

  // ── API ────────────────────────────────────────────────────────────────────
  // Change this to your server URL before building
  static String get apiBaseUrl => AppConfig.apiBaseUrl;
  static const Duration apiTimeout = Duration(seconds: 30);

  // ── Sync ───────────────────────────────────────────────────────────────────
  // How long between automatic sync attempts when online
  static const Duration syncInterval = Duration(minutes: 5);
  // Warn user if not synced for this long
  static const Duration syncWarnThreshold = Duration(days: 3);
  // License grace window — app soft-locks after this without a sync
  static const Duration licenseGraceWindow = Duration(days: 14);

  // ── Auth ───────────────────────────────────────────────────────────────────
  static const int pinMinLength = 4;
  static const int pinMaxLength = 6;
  // Auto-lock after idle
  static const Duration idleLockDuration = Duration(minutes: 15);

  // ── Secure storage keys ───────────────────────────────────────────────────
  static const String keyDeviceId       = 'device_id';
  static const String keyDevicePublicId = 'device_public_id';
  static const String keyHardwareId     = 'hardware_id';
  static const String keyLicenseToken   = 'license_token';
  static const String keyLicenseKey     = 'license_key';
  static const String keyBusinessId     = 'business_id';
  static const String keyBusinessName   = 'business_name';
  static const String keyBranchId       = 'branch_id';
  static const String keySessionToken   = 'session_token';
  static const String keyLastSyncAt     = 'last_sync_at';

  // ── Database ───────────────────────────────────────────────────────────────
  static const String dbName    = 'pos_local.db';
  static const int    dbVersion = 1;

  // ── Currency ───────────────────────────────────────────────────────────────
  // AFN — whole numbers only, no decimals
  static const String currencySymbol = '؋';
  static const String currencyCode   = 'AFN';
}
