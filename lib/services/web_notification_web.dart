import 'dart:html' as html;
import 'dart:js_util' as js_util;

/// Ponte para a API de notificações do navegador.
/// Só é carregada na compilação Web.
class WebNotificationBridge {
  /// A API Notification não existe em todos os navegadores/contextos.
  /// No iOS, por exemplo, o suporte depende da versão e do modo de instalação.
  static Object? get _notificationApi =>
      js_util.getProperty<Object?>(html.window, 'Notification');

  static bool get supported => _notificationApi != null;

  static String get permission {
    final api = _notificationApi;
    if (api == null) return 'unsupported';

    try {
      final value = js_util.getProperty<Object?>(api, 'permission');
      return value?.toString() ?? 'default';
    } catch (_) {
      return 'unsupported';
    }
  }

  static Future<String> requestPermission() async {
    final api = _notificationApi;
    if (api == null) return 'unsupported';

    try {
      final result = js_util.callMethod<Object?>(
        api,
        'requestPermission',
        const [],
      );
      final permission = await js_util.promiseToFuture<Object?>(result);
      return permission?.toString() ?? 'default';
    } catch (_) {
      // Alguns navegadores só permitem solicitar permissão em contextos
      // específicos ou diretamente após uma interação do usuário.
      return 'unsupported';
    }
  }

  static void show(String title, String body) {
    final api = _notificationApi;
    if (api == null || permission != 'granted') return;

    try {
      js_util.callConstructor<Object?>(
        api,
        [
          title,
          js_util.jsify({'body': body}),
        ],
      );
    } catch (_) {
      // Uma falha da API do navegador não pode interromper o Alfred.
    }
  }
}
