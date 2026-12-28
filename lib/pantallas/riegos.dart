import 'dart:math';

import 'package:flutter/material.dart';

import '../models.dart';
import '../service.dart';
import '../theme.dart';
import '../widgets.dart';

class PantallaRiegos extends StatelessWidget {
  const PantallaRiegos({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Planta.i;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final hoy = DateTime.now();
        final dias = [for (var k = 6; k >= 0; k--) hoy.subtract(Duration(days: k))];
        final porDia = [for (final d in dias) p.riegosDelDia(d).toDouble()];
        final maximo = max(4.0, porDia.reduce(max));
        final litrosHoy = p.litrosDelDia(hoy);
        final ultimo = p.riegos.isEmpty ? null : p.riegos.first;

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
          children: [
            Text('Riegos', style: tx(26, w: FontWeight.w700, ls: -0.8)),
            const SizedBox(height: 4),
            Text('Registro de cada vez que se regó', style: tx(14, c: C.muted)),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                  child: _Resumen(
                      titulo: 'Hoy',
                      valor: '${p.riegosDelDia(hoy)}',
                      unidad: p.riegosDelDia(hoy) == 1 ? 'riego' : 'riegos',
                      icono: Icons.water_drop_outlined,
                      color: C.lime)),
              const SizedBox(width: 12),
              Expanded(
                  child: _Resumen(
                      titulo: 'Agua usada hoy',
                      valor: litrosHoy < 1
                          ? (litrosHoy * 1000).round().toString()
                          : litrosHoy.toStringAsFixed(1),
                      unidad: litrosHoy < 1 ? 'mL' : 'L',
                      icono: Icons.water_rounded,
                      color: C.water)),
            ]),
            const SizedBox(height: 14),
            Tarjeta(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                      child: Text('Riegos de la semana',
                          style: tx(15, w: FontWeight.w600))),
                  if (ultimo != null)
                    Pastilla('Último ${hace(ultimo.inicio)}', color: C.lime),
                ]),
                const SizedBox(height: 18),
                MatrizPuntos(
                  valores: porDia,
                  etiquetas: [for (final d in dias) diaSemana(d)],
                  maximo: maximo,
                ),
              ]),
            ),
            const SizedBox(height: 22),
            Text('Actividad reciente', style: tx(17, w: FontWeight.w700, ls: -0.3)),
            const SizedBox(height: 12),
            if (p.riegos.isEmpty)
              Tarjeta(
                child: Column(children: [
                  const SizedBox(height: 10),
                  const IconoRedondo(Icons.history_rounded, color: C.muted, tam: 52),
                  const SizedBox(height: 14),
                  Text('Todavía no hay riegos', style: tx(15, w: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('Cuando la planta se riegue, aparecerá aquí con la hora,\nel modo y cuánto subió la humedad.',
                      textAlign: TextAlign.center, style: tx(13, c: C.muted, h: 1.4)),
                  const SizedBox(height: 10),
                ]),
              )
            else
              ..._lista(p),
          ],
        );
      },
    );
  }

  List<Widget> _lista(Planta p) {
    final out = <Widget>[];
    String? diaActual;
    for (final r in p.riegos) {
      final dia = fechaCorta(r.inicio);
      if (dia != diaActual) {
        diaActual = dia;
        out.add(Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8, left: 4),
          child: Text(dia.toUpperCase(),
              style: tx(11.5, w: FontWeight.w700, c: C.faint, ls: 1)),
        ));
      }
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: _FilaRiego(r: r, caudal: p.caudal),
      ));
    }
    return out;
  }
}

class _Resumen extends StatelessWidget {
  final String titulo, valor, unidad;
  final IconData icono;
  final Color color;
  const _Resumen(
      {required this.titulo,
      required this.valor,
      required this.unidad,
      required this.icono,
      required this.color});
  @override
  Widget build(BuildContext context) => Tarjeta(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconoRedondo(icono, color: color, fondo: color.withValues(alpha: 0.12), tam: 34),
          const SizedBox(height: 14),
          Text(titulo, style: tx(12.5, c: C.muted)),
          const SizedBox(height: 2),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(valor, style: tx(30, w: FontWeight.w700, ls: -1)),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 5),
              child: Text(unidad, style: tx(14, c: C.muted)),
            ),
          ]),
        ]),
      );
}

class _FilaRiego extends StatelessWidget {
  final Riego r;
  final double caudal;
  const _FilaRiego({required this.r, required this.caudal});
  @override
  Widget build(BuildContext context) {
    final auto = r.modo == 'AUTO';
    final color = auto ? C.lime : C.water;
    final ml = (r.litros(caudal) * 1000).round();
    return Tarjeta(
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        IconoRedondo(auto ? Icons.autorenew_rounded : Icons.touch_app_outlined,
            color: color, fondo: color.withValues(alpha: 0.12), tam: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(auto ? 'Riego automático' : 'Riego manual',
                style: tx(14.5, w: FontWeight.w700)),
            const SizedBox(height: 3),
            Text(
                '${horaCorta(r.inicio)} · ${auto ? '${r.pulsos} ${r.pulsos == 1 ? 'chorro' : 'chorros'}' : duracionRiego(r.segundos)} · ≈ $ml mL',
                style: tx(12.5, c: C.muted)),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(children: [
            Text('${r.h0}%', style: tx(13, c: C.muted)),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Icon(Icons.arrow_forward_rounded, size: 14, color: C.faint),
            ),
            Text('${r.h1}%', style: tx(15, w: FontWeight.w700, c: color)),
          ]),
          const SizedBox(height: 4),
          Pastilla('+${max(0, r.h1 - r.h0)} pts', color: color),
        ]),
      ]),
    );
  }
}
