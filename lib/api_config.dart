class ApiConfig {
  ApiConfig._();

  // Emulator Android pakai 10.0.2.2 | HP Fisik pakai IP Wi-Fi laptop
  static const String baseUrl = 'http://10.0.2.2:8000/api';
  static const Duration timeout = Duration(seconds: 25);
}
