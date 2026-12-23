class ApiConfig {
  ApiConfig._();

  // HP Fisik via adb reverse tcp:8000 tcp:8000 pakai 127.0.0.1 | Emulator Android pakai 10.0.2.2
  static const String baseUrl = 'http://127.0.0.1:8000/api';
  static const Duration timeout = Duration(seconds: 25);
}
