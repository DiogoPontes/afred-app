/// Implementação vazia usada fora do Flutter Web.
class WebNotificationBridge {
  static bool get supported => false;

  static String get permission => 'unsupported';

  static Future<String> requestPermission() async => 'unsupported';

  static void show(String title, String body) {}
}
