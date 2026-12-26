import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'models.dart';
import 'theme.dart';

// ======================================================================
// Contenedores basicos
// ======================================================================
class Tarjeta extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  final VoidCallback? onTap;
  final Gradient? degradado;
  const Tarjeta(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(18),
      this.color = C.surface,
      this.onTap,
      this.degradado});

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: degradado == null ? color : null,
        gradient: degradado,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: C.stroke),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
          borderRadius: BorderRadius.circular(26), onTap: onTap, child: box),
    );
  }
}

class Pastilla extends StatelessWidget {
  final String texto;
  final Color color;
  final Color? fondo;
  final IconData? icono;
  final bool punto;
  const Pastilla(this.texto,
      {super.key, this.color = C.muted, this.fondo, this.icono, this.punto = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: fondo ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(100),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (punto) ...[
          Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
        ],
        if (icono != null) ...[
          Icon(icono, size: 14, color: color),
          const SizedBox(width: 5),
        ],
        Text(texto, style: tx(12, w: FontWeight.w600, c: color)),
      ]),
    );
  }
}

class IconoRedondo extends StatelessWidget {
  final IconData icono;
  final Color color;
  final Color? fondo;
  final double tam;
  const IconoRedondo(this.icono,
      {super.key, this.color = C.text, this.fondo, this.tam = 40});
  @override
  Widget build(BuildContext context) => Container(
        width: tam,
        height: tam,
        decoration: BoxDecoration(
            color: fondo ?? C.surface2,
            shape: BoxShape.circle,
            border: Border.all(color: C.stroke)),
        child: Icon(icono, size: tam * 0.48, color: color),
      );
}

class Etiqueta extends StatelessWidget {
  final String texto;
  const Etiqueta(this.texto, {super.key});
  @override
  Widget build(BuildContext context) =>
      Text(texto, style: tx(13, w: FontWeight.w600, c: C.muted, ls: 0.2));
}

// ======================================================================
// Medidor de humedad: arco de 270 grados hecho de rayitas
// ======================================================================
class MedidorHumedad extends StatelessWidget {
  final int valor;
  final int umbral;
  final int alto;
  final bool sensorMal;
  final double tam;
  const MedidorHumedad(
      {super.key,
      required this.valor,
      required this.umbral,
      this.alto = 60,
      this.sensorMal = false,
      this.tam = 230});

  @override
  Widget build(BuildContext context) {
    final color = colorHumedad(valor, umbral, sensorMal: sensorMal);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: sensorMal ? 0 : valor.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, v, _) => SizedBox(
        width: tam,
        height: tam,
        child: CustomPaint(
          painter: _MedidorPainter(v, umbral, alto, color),
          child: Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sensorMal ? '--' : v.round().toString(),
                        style: tx(tam * 0.3, w: FontWeight.w600, ls: -3, h: 1)),
                    Padding(
                      padding: EdgeInsets.only(top: tam * 0.04),
                      child: Text('%',
                          style: tx(tam * 0.1, w: FontWeight.w500, c: C.muted)),
                    ),
                  ]),
              const SizedBox(height: 6),
              Text(zonaHumedad(valor, umbral, sensorMal: sensorMal),
                  style: tx(15, w: FontWeight.w600, c: color)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _MedidorPainter extends CustomPainter {
  final double v;
  final int umbral, alto;
  final Color color;
  _MedidorPainter(this.v, this.umbral, this.alto, this.color);

  static const inicio = pi * 0.75; // 135 grados
  static const barrido = pi * 1.5; // 270 grados
  static const rayas = 56;

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final rOut = s.width / 2 - 6;
    final rIn = rOut - 18;
    for (var i = 0; i <= rayas; i++) {
      final f = i / rayas;
      final a = inicio + barrido * f;
      final activa = f * 100 <= v + 0.01 && v > 0;
      final larga = i % 7 == 0;
      final p = Paint()
        ..strokeWidth = larga ? 3.2 : 2.4
        ..strokeCap = StrokeCap.round
        ..color = activa
            ? Color.lerp(color.withValues(alpha: 0.35), color, f.clamp(0.0, 1.0))!
            : C.strokeStrong;
      final r1 = larga ? rIn - 4 : rIn;
      canvas.drawLine(c + Offset(cos(a), sin(a)) * r1,
          c + Offset(cos(a), sin(a)) * rOut, p);
    }
    // marcas de umbral (empieza a regar) y objetivo (deja de regar)
    void marca(int pct, Color col) {
      final a = inicio + barrido * pct / 100;
      final pos = c + Offset(cos(a), sin(a)) * (rOut + 1);
      canvas.drawCircle(pos, 5.5, Paint()..color = C.bg);
      canvas.drawCircle(pos, 3.5, Paint()..color = col);
    }

    marca(umbral, C.amber);
    marca(alto, C.water);
  }

  @override
  bool shouldRepaint(_MedidorPainter o) =>
      o.v != v || o.color != color || o.umbral != umbral;
}

// ======================================================================
// Fondo de curvas de nivel (como un mapa topografico)
// ======================================================================
class FondoTopografico extends StatelessWidget {
  final Color color;
  const FondoTopografico({super.key, this.color = C.lime});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _TopoPainter(color), size: Size.infinite);
}

class _TopoPainter extends CustomPainter {
  final Color color;
  _TopoPainter(this.color);
  @override
  void paint(Canvas canvas, Size s) {
    final centro = Offset(s.width * 0.82, s.height * 0.18);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: 0.07);
    for (var k = 1; k <= 14; k++) {
      final path = Path();
      final base = k * 26.0;
      for (var i = 0; i <= 120; i++) {
        final a = i / 120 * 2 * pi;
        final r = base +
            7 * sin(a * 3 + k * 0.7) +
            5 * cos(a * 5 - k * 0.4) +
            k * 2.2 * sin(a * 2 + 1.3);
        final pt = centro + Offset(cos(a) * r * 1.15, sin(a) * r);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_TopoPainter o) => false;
}

// ======================================================================
// Grafica de linea con zonas, toque para ver el valor
// ======================================================================
class GraficaLinea extends StatefulWidget {
  final List<Punto> puntos;
  final double Function(Punto) valor;
  final Color color;
  final double minY, maxY;
  final List<(double, Color)> lineas; // lineas horizontales de referencia
  final String unidad;
  final double alto;
  const GraficaLinea({
    super.key,
    required this.puntos,
    required this.valor,
    this.color = C.lime,
    this.minY = 0,
    this.maxY = 100,
    this.lineas = const [],
    this.unidad = '%',
    this.alto = 190,
  });
  @override
  State<GraficaLinea> createState() => _GraficaLineaState();
}

class _GraficaLineaState extends State<GraficaLinea> {
  int? sel;

  void _toque(Offset pos, double ancho) {
    final n = widget.puntos.length;
    if (n < 2) return;
    const izq = 34.0;
    final f = ((pos.dx - izq) / (ancho - izq - 6)).clamp(0.0, 1.0);
    final t0 = widget.puntos.first.t.millisecondsSinceEpoch;
    final t1 = widget.puntos.last.t.millisecondsSinceEpoch;
    final objetivo = t0 + (t1 - t0) * f;
    var mejor = 0;
    var dist = double.infinity;
    for (var i = 0; i < n; i++) {
      final d = (widget.puntos[i].t.millisecondsSinceEpoch - objetivo).abs().toDouble();
      if (d < dist) {
        dist = d;
        mejor = i;
      }
    }
    setState(() => sel = mejor);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.puntos.length < 2) {
      return SizedBox(
        height: widget.alto,
        child: Center(
            child: Text('Aún no hay suficientes datos',
                style: tx(13, c: C.faint))),
      );
    }
    return LayoutBuilder(builder: (context, cons) {
      return GestureDetector(
        onPanDown: (d) => _toque(d.localPosition, cons.maxWidth),
        onPanUpdate: (d) => _toque(d.localPosition, cons.maxWidth),
        onPanEnd: (_) => setState(() => sel = null),
        onPanCancel: () => setState(() => sel = null),
        child: CustomPaint(
          size: Size(cons.maxWidth, widget.alto),
          painter: _LineaPainter(widget, sel),
        ),
      );
    });
  }
}

class _LineaPainter extends CustomPainter {
  final GraficaLinea w;
  final int? sel;
  _LineaPainter(this.w, this.sel);

  @override
  void paint(Canvas canvas, Size s) {
    const izq = 34.0, der = 6.0, arriba = 26.0, abajo = 22.0;
    final ancho = s.width - izq - der;
    final altoG = s.height - arriba - abajo;
    final pts = w.puntos;
    final t0 = pts.first.t.millisecondsSinceEpoch.toDouble();
    final t1 = max(pts.last.t.millisecondsSinceEpoch.toDouble(), t0 + 1);
    double x(DateTime t) => izq + (t.millisecondsSinceEpoch - t0) / (t1 - t0) * ancho;
    double y(double v) =>
        arriba + (1 - ((v - w.minY) / (w.maxY - w.minY)).clamp(0.0, 1.0)) * altoG;

    // rejilla
    final grid = Paint()
      ..color = C.stroke
      ..strokeWidth = 1;
    for (var k = 0; k <= 4; k++) {
      final v = w.minY + (w.maxY - w.minY) * k / 4;
      final yy = y(v);
      canvas.drawLine(Offset(izq, yy), Offset(s.width - der, yy), grid);
      _texto(canvas, v.round().toString(), Offset(0, yy - 7), 10.5, C.faint);
    }
    // lineas de referencia punteadas
    for (final (v, col) in w.lineas) {
      final yy = y(v);
      final p = Paint()
        ..color = col.withValues(alpha: 0.7)
        ..strokeWidth = 1.2;
      for (double xx = izq; xx < s.width - der; xx += 9) {
        canvas.drawLine(Offset(xx, yy), Offset(min(xx + 4, s.width - der), yy), p);
      }
    }
    // curva suave
    final path = Path();
    final offs = [for (final p in pts) Offset(x(p.t), y(w.valor(p)))];
    path.moveTo(offs.first.dx, offs.first.dy);
    for (var i = 0; i < offs.length - 1; i++) {
      final p0 = i > 0 ? offs[i - 1] : offs[i];
      final p1 = offs[i];
      final p2 = offs[i + 1];
      final p3 = i + 2 < offs.length ? offs[i + 2] : p2;
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    final relleno = Path.from(path)
      ..lineTo(offs.last.dx, arriba + altoG)
      ..lineTo(offs.first.dx, arriba + altoG)
      ..close();
    canvas.drawPath(
        relleno,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, arriba), Offset(0, arriba + altoG),
              [w.color.withValues(alpha: 0.28), w.color.withValues(alpha: 0.0)]));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..color = w.color);

    // eje de tiempo
    _texto(canvas, horaCorta(pts.first.t), Offset(izq, s.height - 15), 10.5, C.faint);
    _texto(canvas, horaCorta(pts.last.t), Offset(s.width - der - 30, s.height - 15),
        10.5, C.faint);

    // punto seleccionado o ultimo
    final i = sel ?? offs.length - 1;
    final o = offs[i];
    if (sel != null) {
      canvas.drawLine(Offset(o.dx, arriba), Offset(o.dx, arriba + altoG),
          Paint()..color = C.strokeStrong);
    }
    canvas.drawCircle(o, 7, Paint()..color = w.color.withValues(alpha: 0.25));
    canvas.drawCircle(o, 4, Paint()..color = w.color);
    if (sel != null) {
      final etiqueta =
          '${w.valor(pts[i]).toStringAsFixed(w.unidad == '%' ? 0 : 1)}${w.unidad} · ${horaCorta(pts[i].t)}';
      final tp = _tp(etiqueta, 11.5, C.bg, FontWeight.w700);
      final bx = (o.dx - tp.width / 2 - 8).clamp(izq, s.width - tp.width - 16);
      final r = RRect.fromRectAndRadius(
          Rect.fromLTWH(bx, 0, tp.width + 16, 22), const Radius.circular(11));
      canvas.drawRRect(r, Paint()..color = w.color);
      tp.paint(canvas, Offset(bx + 8, 4));
    }
  }

  TextPainter _tp(String t, double size, Color c, [FontWeight fw = FontWeight.w500]) {
    final tp = TextPainter(
        text: TextSpan(text: t, style: tx(size, c: c, w: fw)),
        textDirection: TextDirection.ltr)
      ..layout();
    return tp;
  }

  void _texto(Canvas canvas, String t, Offset o, double size, Color c) =>
      _tp(t, size, c).paint(canvas, o);

  @override
  bool shouldRepaint(_LineaPainter o) => true;
}

// ======================================================================
// Mini grafica (sparkline)
// ======================================================================
class MiniGrafica extends StatelessWidget {
  final List<double> valores;
  final Color color;
  const MiniGrafica(this.valores, {super.key, this.color = C.lime});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _MiniPainter(valores, color), size: const Size(double.infinity, 46));
}

class _MiniPainter extends CustomPainter {
  final List<double> v;
  final Color color;
  _MiniPainter(this.v, this.color);
  @override
  void paint(Canvas canvas, Size s) {
    if (v.length < 2) return;
    final mn = v.reduce(min) - 2, mx = v.reduce(max) + 2;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final x = i / (v.length - 1) * s.width;
      final y = s.height - (v[i] - mn) / (mx - mn) * s.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round
          ..color = color);
  }

  @override
  bool shouldRepaint(_MiniPainter o) => true;
}

// ======================================================================
// Matriz de puntos: riegos por dia de la semana
// ======================================================================
class MatrizPuntos extends StatelessWidget {
  final List<double> valores; // 7 dias, del mas antiguo al de hoy
  final List<String> etiquetas;
  final double maximo;
  final int filas;
  const MatrizPuntos(
      {super.key,
      required this.valores,
      required this.etiquetas,
      required this.maximo,
      this.filas = 9});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var d = 0; d < valores.length; d++)
          Expanded(
            child: Column(children: [
              for (var f = filas - 1; f >= 0; f--)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2.2),
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (maximo > 0 &&
                              valores[d] / maximo * filas > f + 0.001)
                          ? (d == valores.length - 1 ? C.lime : C.green)
                          : C.surface3,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(etiquetas[d],
                  style: tx(11,
                      w: FontWeight.w600,
                      c: d == valores.length - 1 ? C.lime : C.faint)),
            ]),
          ),
      ],
    );
  }
}
