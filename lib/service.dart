import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:mqtt_client/mqtt_client.dart';
import 'package:mqtt_client/mqtt_server_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';
import 'notif.dart';

enum Conexion { conectando, conectado, desconectado }

/// Todo lo que la app sabe de la planta. Se conecta al mismo servidor MQTT
/// que la Pico W (main.py) y avisa a las pantallas cuando algo cambia.
class Planta extends ChangeNotifier {
  Planta._();
  static final Planta i = Planta._();

  static const umbralAlto = 60;
  static const remojoSeg = 30;
  static const maxChorros = 15;

  // ---- configuracion ----
  String broker = 'broker.hivemq.com';
  int puerto = 1883;
  String tema = 'uni-if471/riego-4bddc7';
  double caudal = 1.5; // litros por minuto de la bomba (aprox.)
  bool notificaciones = true;
  bool bienvenidaVista = false;

  // ---- estado ----
  MqttServerClient? _c;
  Conexion conexion = Conexion.conectando;
  String estadoBase = '?'; // online / offline / sin_nodo
  Lectura? ultima;
  bool enVivo = false;
  DateTime? recibidoEn;
  final List<Punto> vivo = []; // cada paquete (~2 s), ultima hora
  List<Punto> historial = []; // de la Pico, cada 5 min
  List<Riego> riegos = [];
  String? comandoPendiente;
  DateTime? _comandoEnviado;
  final _avisos = StreamController<String>.broadcast();
  Stream<String> get avisos => _avisos.stream;

  // sesion de riego manual (para sugerir otro pulso o parar)
  DateTime? ultimoPulso;
  bool _sesionManual = false;
  bool _bombaAntes = false;

  // para no repetir notificaciones
  bool _notifSugerir = false;
  bool _notifParar = false;
  String _alertaAntes = 'OK';
  String _baseAntes = '?';

  Timer? _tick;

  // ================================================================
  Future<void> iniciar() async {
    final p = await SharedPreferences.getInstance();
    broker = p.getString('broker') ?? broker;
    puerto = p.getInt('puerto') ?? puerto;
    tema = p.getString('tema') ?? tema;
    caudal = p.getDouble('caudal') ?? caudal;
    notificaciones = p.getBool('notif') ?? true;
    bienvenidaVista = p.getBool('bienvenida') ?? false;
    await Notif.init();
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _cadaSegundo());
    conectar();
  }

  Future<void> guardar() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('broker', broker);
    await p.setInt('puerto', puerto);
    await p.setString('tema', tema);
    await p.setDouble('caudal', caudal);
    await p.setBool('notif', notificaciones);
    await p.setBool('bienvenida', bienvenidaVista);
    notifyListeners();
  }

  Future<void> conectar() async {
    try {
      _c?.disconnect();
    } catch (_) {}
    conexion = Conexion.conectando;
    notifyListeners();

    final id = 'aquauni-${Random().nextInt(0xFFFFFF).toRadixString(16)}';
    final c = MqttServerClient.withPort(broker, id, puerto);
    c.logging(on: false);
    c.keepAlivePeriod = 30;
    c.autoReconnect = true;
    c.resubscribeOnAutoReconnect = true;
    c.connectTimeoutPeriod = 8000;
    c.onConnected = () {
      conexion = Conexion.conectado;
      notifyListeners();
    };
    c.onAutoReconnected = () {
      conexion = Conexion.conectado;
      notifyListeners();
    };
    c.onAutoReconnect = () {
      conexion = Conexion.conectando;
      notifyListeners();
    };
    c.onDisconnected = () {
      conexion = Conexion.desconectado;
      notifyListeners();
    };
    c.connectionMessage =
        MqttConnectMessage().withClientIdentifier(id).startClean();
    _c = c;

    try {
      await c.connect();
    } catch (_) {
      conexion = Conexion.desconectado;
      notifyListeners();
      Future.delayed(const Duration(seconds: 5), () {
        if (conexion == Conexion.desconectado && identical(_c, c)) conectar();
      });
      return;
    }
    if (c.connectionStatus?.state != MqttConnectionState.connected) {
      conexion = Conexion.desconectado;
      notifyListeners();
      return;
    }
    conexion = Conexion.conectado;
    for (final t in ['datos', 'estado', 'ack', 'historial', 'riegos']) {
      c.subscribe('$tema/$t', MqttQos.atMostOnce);
    }
    c.updates?.listen(_alRecibir);
    notifyListeners();
  }

  void _alRecibir(List<MqttReceivedMessage<MqttMessage>> lista) {
    for (final m in lista) {
      final pub = m.payload as MqttPublishMessage;
      final texto =
          MqttPublishPayload.bytesToStringAsString(pub.payload.message);
      final retenido = pub.header?.retain ?? false;
      final sub = m.topic.substring(tema.length + 1);
      try {
        switch (sub) {
          case 'datos':
            _datos(jsonDecode(texto) as Map<String, dynamic>, retenido);
            break;
          case 'estado':
            estadoBase = texto;
            break;
          case 'ack':
            _ack(jsonDecode(texto) as Map<String, dynamic>);
            break;
          case 'historial':
            final p = (jsonDecode(texto) as Map<String, dynamic>)['p'] as List;
            historial = p.map((e) {
              final l = e as List;
              return Punto(
                DateTime.fromMillisecondsSinceEpoch((l[0] as num).toInt() * 1000),
                (l[1] as num).toDouble(),
                l.length > 2 && l[2] is num ? (l[2] as num).toDouble() : null,
                l.length > 3 && l[3] is num ? (l[3] as num).toDouble() : null,
              );
            }).toList();
            break;
          case 'riegos':
            final r = (jsonDecode(texto) as Map<String, dynamic>)['r'] as List;
            riegos = r
                .map((e) => Riego.fromJson(e as Map<String, dynamic>))
                .toList()
              ..sort((a, b) => b.inicio.compareTo(a.inicio));
            break;
        }
      } catch (_) {}
    }
    _revisarAvisos();
    notifyListeners();
  }

  void _datos(Map<String, dynamic> j, bool retenido) {
    final l = Lectura.fromJson(j);
    ultima = l;
    enVivo = !retenido;
    recibidoEn = DateTime.now();
    if (enVivo) {
      vivo.add(Punto(DateTime.now(), l.hum.toDouble(), l.temp, l.humAire));
      final limite = DateTime.now().subtract(const Duration(hours: 1));
      while (vivo.isNotEmpty && vivo.first.t.isBefore(limite)) {
        vivo.removeAt(0);
      }
      // detectar fin de un pulso
      if (_bombaAntes && !l.bomba) {
        ultimoPulso = DateTime.now();
        if (!l.auto) _sesionManual = true;
      }
      if (!_bombaAntes && l.bomba && l.auto && l.pulsos == 0 && notificaciones) {
        Notif.mostrar('Riego automático', 'AquaUNI está regando tu planta (${l.hum} %).',
            importante: false);
      }
      _bombaAntes = l.bomba;
    }
  }

  void _ack(Map<String, dynamic> j) {
    final cmd = j['cmd']?.toString();
    if (comandoPendiente != null && cmd == comandoPendiente) {
      final ok = j['ok'] == true;
      _avisos.add(ok
          ? '${_nombreCmd(cmd!)}: la planta lo confirmó'
          : 'La planta no respondió. Intenta otra vez.');
      comandoPendiente = null;
    }
  }

  String _nombreCmd(String c) => switch (c) {
        'AUTO' => 'Modo automático',
        'MANUAL' => 'Modo manual',
        'REGAR' => 'Riego',
        'PARAR' => 'Detener',
        _ => c,
      };

  /// Envia AUTO / MANUAL / REGAR / PARAR a la planta.
  bool enviar(String cmd) {
    final c = _c;
    if (c == null || c.connectionStatus?.state != MqttConnectionState.connected) {
      _avisos.add('Sin conexión al servidor');
      return false;
    }
    final b = MqttClientPayloadBuilder()..addString(cmd);
    c.publishMessage('$tema/cmd', MqttQos.atMostOnce, b.payload!);
    comandoPendiente = cmd;
    _comandoEnviado = DateTime.now();
    if (cmd == 'REGAR') {
      _sesionManual = true;
      _notifParar = false;
    }
    if (cmd == 'AUTO') _sesionManual = false;
    notifyListeners();
    return true;
  }

  void _cadaSegundo() {
    if (comandoPendiente != null &&
        _comandoEnviado != null &&
        DateTime.now().difference(_comandoEnviado!).inSeconds > 12) {
      _avisos.add('Sin respuesta de la base. ¿La Pico W está encendida?');
      comandoPendiente = null;
    }
    if (_sesionManual &&
        ultimoPulso != null &&
        DateTime.now().difference(ultimoPulso!).inMinutes > 20) {
      _sesionManual = false;
    }
    notifyListeners();
  }

  // ================================================================
  bool get plantaEnLinea =>
      enVivo &&
      recibidoEn != null &&
      DateTime.now().difference(recibidoEn!).inSeconds < 12 &&
      estadoBase != 'offline';

  String get textoEstadoPlanta {
    if (conexion != Conexion.conectado) return 'Sin servidor';
    if (estadoBase == 'offline') return 'Base apagada';
    if (estadoBase == 'sin_nodo') return 'Sin señal';
    if (plantaEnLinea) return 'En línea';
    if (ultima != null) return 'Dato guardado';
    return 'Esperando';
  }

  /// La recomendacion que se muestra en Inicio.
  Sugerencia get sugerencia {
    final l = ultima;
    if (l == null) {
      return const Sugerencia(TipoSugerencia.sinDatos, 'Esperando datos',
          'Enciende la planta y la Pico W para ver la humedad.');
    }
    if (l.sensorMal) {
      return const Sugerencia(TipoSugerencia.alerta, 'Revisa el sensor de suelo',
          'Parece fuera de la tierra o desconectado. No se riega por seguridad.');
    }
    if (l.sinAgua) {
      return const Sugerencia(TipoSugerencia.alerta, 'El balde está vacío',
          'Rellénalo con agua. La bomba no se encenderá sin agua.');
    }
    if (l.alerta == 'LIMITE') {
      return const Sugerencia(TipoSugerencia.alerta, 'Pausa de seguridad',
          'Se dieron ${Planta.maxChorros} chorros sin llegar al 60 %. Revisa la manguera o el sensor.');
    }
    if (l.regando) {
      if (l.auto) {
        return Sugerencia(TipoSugerencia.regando, 'Regando ahora',
            'La bomba está encendida · humedad ${l.hum} %.');
      }
      if (l.hum >= umbralAlto) {
        return Sugerencia(TipoSugerencia.regando, 'Ya puedes parar',
            'La tierra llegó a ${l.hum} %. Presiona Parar riego cuando quieras.');
      }
      return Sugerencia(TipoSugerencia.regando, 'Regando ahora',
          'Humedad ${l.hum} %, objetivo $umbralAlto %. Chorros de 1.5 s hasta que presiones Parar riego.');
    }
    if (l.auto) {
      if (l.estado == 'REMOJO') {
        return Sugerencia(TipoSugerencia.auto, 'Repartiendo el agua',
            'Chorro ${l.pulsos} listo. Midiendo la humedad para ver si hace falta otro.');
      }
      return Sugerencia(
          TipoSugerencia.auto,
          'Riego automático activo',
          l.hum < l.umbral
              ? 'La tierra está seca: el sistema empezará a regar.'
              : 'El sistema regará solo cuando baje de ${l.umbral} %.');
    }
    // ---- modo manual ----
    if (_sesionManual && ultimoPulso != null) {
      final pasado = DateTime.now().difference(ultimoPulso!).inSeconds;
      if (pasado < remojoSeg) {
        return Sugerencia(TipoSugerencia.esperar, 'Deja que el agua baje',
            'Espera a que se reparta antes de medir otra vez.',
            segundos: remojoSeg - pasado);
      }
      if (l.hum >= umbralAlto) {
        return Sugerencia(TipoSugerencia.parar, 'Listo, ya está bien regada',
            'La tierra llegó a ${l.hum} %. No hace falta más agua.');
      }
      return Sugerencia(TipoSugerencia.otroRiego, 'Aún le falta agua',
          'Va en ${l.hum} % y el objetivo es $umbralAlto %. Dale otro riego.');
    }
    if (l.hum < l.umbral) {
      return Sugerencia(TipoSugerencia.regar, 'Tu planta necesita agua',
          'Humedad ${l.hum} %, por debajo de ${l.umbral} %. Te recomiendo regar.');
    }
    if (l.hum >= umbralAlto) {
      return Sugerencia(TipoSugerencia.ok, 'No riegues',
          'La tierra está húmeda (${l.hum} %).');
    }
    return Sugerencia(TipoSugerencia.ok, 'Todo en orden',
        'Humedad entre ${l.umbral} % y $umbralAlto %. No hace falta regar.');
  }

  /// Todos los puntos disponibles (historial de la Pico + datos en vivo).
  List<Punto> puntos(Duration rango) {
    final desde = DateTime.now().subtract(rango);
    final out = <Punto>[
      ...historial.where((p) => p.t.isAfter(desde)),
    ];
    final ultimoHist = out.isEmpty ? desde : out.last.t;
    out.addAll(vivo.where((p) => p.t.isAfter(ultimoHist)));
    out.sort((a, b) => a.t.compareTo(b.t));
    return out;
  }

  /// Estima cuanto falta para que la humedad baje del umbral (tendencia de 3 h).
  Duration? get proximoRiego {
    final l = ultima;
    if (l == null || l.sensorMal) return null;
    if (l.hum < l.umbral) return Duration.zero;
    final p = puntos(const Duration(hours: 3));
    if (p.length < 4) return null;
    final t0 = p.first.t.millisecondsSinceEpoch / 3600000.0;
    double sx = 0, sy = 0, sxx = 0, sxy = 0;
    for (final q in p) {
      final x = q.t.millisecondsSinceEpoch / 3600000.0 - t0;
      sx += x;
      sy += q.h;
      sxx += x * x;
      sxy += x * q.h;
    }
    final n = p.length.toDouble();
    final den = n * sxx - sx * sx;
    if (den.abs() < 1e-9) return null;
    final pendiente = (n * sxy - sx * sy) / den; // % por hora
    if (pendiente > -0.2) return null; // no esta bajando
    final horas = (l.hum - l.umbral) / -pendiente;
    if (horas > 72) return null;
    return Duration(minutes: (horas * 60).round());
  }

  int riegosDelDia(DateTime dia) => riegos
      .where((r) =>
          r.inicio.year == dia.year &&
          r.inicio.month == dia.month &&
          r.inicio.day == dia.day)
      .length;

  double litrosDelDia(DateTime dia) => riegos
      .where((r) =>
          r.inicio.year == dia.year &&
          r.inicio.month == dia.month &&
          r.inicio.day == dia.day)
      .fold(0.0, (s, r) => s + r.litros(caudal));

  // ================================================================
  void _revisarAvisos() {
    final l = ultima;
    if (l == null || !notificaciones) return;
    if (!enVivo) return;

    // sugerencia de riego en manual
    final s = sugerencia;
    final quiereRegar =
        !l.auto && (s.tipo == TipoSugerencia.regar || s.tipo == TipoSugerencia.otroRiego);
    if (quiereRegar && !_notifSugerir) {
      Notif.mostrar('Tu planta necesita agua',
          'Humedad ${l.hum} %. Abre AquaUNI y presiona Regar.');
    }
    _notifSugerir = quiereRegar;

    final quiereParar = !l.auto && l.regando && l.hum >= umbralAlto;
    if (quiereParar && !_notifParar) {
      Notif.mostrar('Ya puedes parar el riego',
          'La tierra llegó a ${l.hum} %. Abre AquaUNI y presiona Parar riego.');
    }
    _notifParar = quiereParar;

    if (l.alerta != _alertaAntes) {
      switch (l.alerta) {
        case 'SIN_AGUA':
          Notif.mostrar('El balde está vacío', 'Rellénalo para que la bomba pueda regar.');
          break;
        case 'SENSOR':
          Notif.mostrar('Revisa el sensor de suelo', 'Parece desconectado o fuera de la tierra.');
          break;
        case 'LIMITE':
          Notif.mostrar('Pausa de seguridad', 'Se dieron $maxChorros chorros sin llegar al 60 %. Revisa la manguera o el sensor.');
          break;
      }
      _alertaAntes = l.alerta;
    }

    if (estadoBase != _baseAntes) {
      if (estadoBase == 'sin_nodo') {
        Notif.mostrar('Se perdió la señal', 'La base no recibe datos de la planta.');
      } else if (estadoBase == 'offline' && _baseAntes == 'online') {
        Notif.mostrar('Base desconectada', 'La Pico W perdió la conexión a internet.');
      }
      _baseAntes = estadoBase;
    }
  }
}
