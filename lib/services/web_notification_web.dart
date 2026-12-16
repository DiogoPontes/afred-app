import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Ponte para a API de notificações do navegador.
/// Só é carregada na compilação Web.
class WebNotificationBridge {
  /// A API Notification pode não estar disponível em todos os navegadores.
  static bool get supported {
    try {
      web.Notification.permission;
      return true;
    } catch (_) {
      return false;
    }
  }

  static String get permission {
    try {
      return web.Notification.permission;
    } catch (_) {
      return 'unsupported';
    }
  }

  /// Solicita permissão. Deve ser chamada diretamente por uma ação do usuário.
  static Future<String> requestPermission() async {
    try {
      return (await web.Notification.requestPermission().toDart).toDart;
    } catch (_) {
      // Alguns navegadores exigem contexto seguro e interação do usuário.
      return 'unsupported';
    }
  }

  static void show(String title, String body) {
    if (permission != 'granted') return;

    try {
      web.Notification(title, web.NotificationOptions(body: body));
    } catch (_) {
      // Uma falha da API do navegador não pode interromper o Alfred.
    }
  }
}
