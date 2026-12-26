import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notificaciones locales del telefono.
class Notif {
  static final FlutterLocalNotificationsPlugin _p = FlutterLocalNotificationsPlugin();
  static bool _listo = false;
  static int _id = 1;

  static Future<void> init() async {
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      await _p.initialize(const InitializationSettings(android: android));
      await _p
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _listo = true;
    } catch (_) {
      _listo = false;
    }
  }

  static Future<void> mostrar(String titulo, String cuerpo,
      {bool importante = true}) async {
    if (!_listo) return;
    final detalles = NotificationDetails(
      android: AndroidNotificationDetails(
        importante ? 'aquauni_alertas' : 'aquauni_info',
        importante ? 'Alertas de riego' : 'Avisos del sistema',
        channelDescription: 'Avisos de AquaUNI sobre tu planta',
        importance: importante ? Importance.high : Importance.defaultImportance,
        priority: importante ? Priority.high : Priority.defaultPriority,
        color: const Color(0xFFC8F169),
      ),
    );
    try {
      await _p.show(_id++, titulo, cuerpo, detalles);
    } catch (_) {}
  }
}
