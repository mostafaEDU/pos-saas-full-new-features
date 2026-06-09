/// Runtime configuration.
/// In production, consider using --dart-define or flutter_dotenv to inject these.
///
/// For development:
///   1. Copy your JWT_SECRET from apps/api/.env
///   2. Paste it as jwtSecret below
///   3. Do NOT commit real secrets to git
class AppConfig {
  AppConfig._();

  /// Must match JWT_SECRET in apps/api/.env exactly.
  /// Used to verify license tokens locally (offline startup check).
  static const String jwtSecret =
      'change_this_to_a_long_random_secret_before_deploying';

  /// Your backend API base URL.
  /// Change this to your server IP/domain before running on a real device.
  static const String apiBaseUrl = 'http://localhost:3000';
}
