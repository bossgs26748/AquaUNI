double? _d(dynamic v) => v is num ? v.toDouble() : null;
int _i(dynamic v, [int def = 0]) => v is num ? v.toInt() : def;

/// Un paquete de datos de la planta (lo publica la Pico W en <tema>/datos).
class Lectura {
  final int n;
  final double? temp;
  final double? humAire;
  final int hum;
  final int adc;
  final String modo;
  final bool bomba;
  final String estado;
  bool get regando => bomba || estado == 'REGANDO';
  final int pulsos;
  final String alerta;
  final bool sugerir;
  final int umbral;
  final int ack;
  final int recibidos;
  final int perdidos;
  final int errores;
  final double pdr;
  final DateTime hora;

  Lectura({
    required this.n,
    required this.temp,
    required this.humAire,
    required this.hum,
    required this.adc,
    required this.modo,
    required this.bomba,
    required this.estado,
    required this.pulsos,
    required this.alerta,
    required this.sugerir,
    required this.umbral,
    required this.ack,
    required this.recibidos,
    required this.perdidos,
    required this.errores,
    required this.pdr,
    required this.hora,
  });

  factory Lectura.fromJson(Map<String, dynamic> j) {
    final ts = _i(j['ts']);
    return Lectura(
      n: _i(j['n']),
      temp: _d(j['t']),
      humAire: _d(j['ha']),
      hum: _i(j['h']),
      adc: _i(j['adc']),
      modo: (j['modo'] ?? 'AUTO').toString(),
      bomba: j['bomba'] == true,
      estado: (j['estado'] ?? 'REPOSO').toString(),
      pulsos: _i(j['pulsos']),
      alerta: (j['alerta'] ?? 'OK').toString(),
      sugerir: j['sugerir'] == true,
      umbral: _i(j['umbral'], 35),
      ack: _i(j['ack']),
      recibidos: _i(j['recibidos']),
      perdidos: _i(j['perdidos']),
      errores: _i(j['errores']),
      pdr: _d(j['pdr']) ?? 100,
      hora: ts > 1600000000
          ? DateTime.fromMillisecondsSinceEpoch(ts * 1000)
          : DateTime.now(),
    );
  }

  bool get auto => modo == 'AUTO';
  bool get sensorMal => alerta == 'SENSOR';
  bool get sinAgua => alerta == 'SIN_AGUA';
}

/// Un punto del historial de humedad.
class Punto {
  final DateTime t;
  final double h;
  final double? temp;
  final double? humAire;
  Punto(this.t, this.h, this.temp, this.humAire);
}

/// Un riego registrado (uno o varios pulsos seguidos).
class Riego {
  final DateTime inicio;
  final String modo;
  final int pulsos;
  final int h0;
  final int h1;
  final int segundos;
  Riego(this.inicio, this.modo, this.pulsos, this.h0, this.h1, this.segundos);

  factory Riego.fromJson(Map<String, dynamic> j) => Riego(
        DateTime.fromMillisecondsSinceEpoch(_i(j['ts']) * 1000),
        (j['modo'] ?? 'AUTO').toString(),
        _i(j['pulsos'], 1),
        _i(j['h0']),
        _i(j['h1']),
        _i(j['seg'], 5),
      );

  double litros(double caudalLmin) => segundos / 60.0 * caudalLmin;
}

/// Que le dice la app al usuario en este momento.
enum TipoSugerencia { regar, esperar, otroRiego, parar, ok, regando, alerta, auto, sinDatos }

class Sugerencia {
  final TipoSugerencia tipo;
  final String titulo;
  final String detalle;
  final int segundos; // cuenta regresiva (esperar)
  const Sugerencia(this.tipo, this.titulo, this.detalle, {this.segundos = 0});
  bool get conBotonRegar =>
      tipo == TipoSugerencia.regar || tipo == TipoSugerencia.otroRiego;
}

// ---------- formato de tiempo (sin paquetes extra) ----------
const _meses = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];

String dos(int v) => v.toString().padLeft(2, '0');
String horaCorta(DateTime d) => '${dos(d.hour)}:${dos(d.minute)}';
String duracionRiego(int s) => s < 60 ? '$s s' : '${s ~/ 60} min ${dos(s % 60)} s';
String fechaCorta(DateTime d) => '${_dias[d.weekday - 1]} ${d.day} ${_meses[d.month - 1]}';
String diaSemana(DateTime d) => _dias[d.weekday - 1];

String hace(DateTime d) {
  final s = DateTime.now().difference(d).inSeconds;
  if (s < 5) return 'ahora';
  if (s < 60) return 'hace $s s';
  if (s < 3600) return 'hace ${s ~/ 60} min';
  if (s < 86400) return 'hace ${s ~/ 3600} h';
  return fechaCorta(d);
}

String duracion(Duration d) {
  if (d.inMinutes < 1) return 'menos de 1 min';
  if (d.inHours < 1) return '${d.inMinutes} min';
  final m = d.inMinutes % 60;
  return m == 0 ? '${d.inHours} h' : '${d.inHours} h $m min';
}
