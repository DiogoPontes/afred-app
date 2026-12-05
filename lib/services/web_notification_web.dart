import 'dart:html' as html;

/// Ponte para a API de notificações do navegador.
/// Só é carregada na compilação Web.
class WebNotificationBridge {
  static bool get supported => html.Notification.supported;

  static String get permission => html.Notification.permission ?? 'default';

  static Future<String> requestPermission() async {
    if (!supported) return 'unsupported';
    return html.Notification.requestPermission();
  }

  static void show(String title, String body) {
    if (!supported || permission != 'granted') return;
    html.Notification(title, body: body);
  }
}
