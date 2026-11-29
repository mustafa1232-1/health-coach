class AppConfig {
  /// Override with: flutter run --dart-define=API_URL=http://10.0.2.2:3000
  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'https://api-production-25a80ab1.up.railway.app');
  static const appName = 'Health Coach';
  static const currency = 'IQD';
}
