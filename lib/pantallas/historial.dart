import 'dart:math';

import 'package:flutter/material.dart';

import '../models.dart';
import '../service.dart';
import '../theme.dart';
import '../widgets.dart';

class PantallaHistorial extends StatefulWidget {
  const PantallaHistorial({super.key});
  @override
  State<PantallaHistorial> createState() => _PantallaHistorialState();
}

class _PantallaHistorialState extends State<PantallaHistorial> {
  int rango = 1; // indice de _rangos
  static const _rangos = [
    ('1 h', Duration(hours: 1)),
    ('6 h', Duration(hours: 6)),
    ('12 h', Duration(hours: 12)),
    ('24 h', Duration(hours: 24)),
  ];

  @override
  Widget build(BuildContext context) {
    final p = Planta.i;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final pts = p.puntos(_rangos[rango].$2);
        final hs = pts.map((e) => e.h).toList();
        final temps = pts.where((e) => e.temp != null).toList();
        final aire = pts.where((e) => e.humAire != null).toList();
        final umbral = p.ultima?.umbral ?? 35;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
          children: [
            Text('Historial', style: tx(26, w: FontWeight.w700, ls: -0.8)),
            const SizedBox(height: 4),
            Text('Cómo ha cambiado tu planta', style: tx(14, c: C.muted)),
            const SizedBox(height: 18),
            _SelectorRango(
              opciones: [for (final r in _rangos) r.$1],
              activo: rango,
              alCambiar: (i) => setState(() => rango = i),
            ),
            const SizedBox(height: 14),
            Tarjeta(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const IconoRedondo(Icons.water_drop_outlined,
                      color: C.lime, fondo: C.limeDeep, tam: 34),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Humedad del suelo', style: tx(15, w: FontWeight.w600))),
                  if (p.ultima != null)
                    Text('${p.ultima!.hum} %', style: tx(20, w: FontWeight.w700, ls: -0.5)),
                ]),
                const SizedBox(height: 12),
                if (hs.isNotEmpty)
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    Pastilla('Prom ${(hs.reduce((a, b) => a + b) / hs.length).round()} %'),
                    Pastilla('Mín ${hs.reduce(min).round()} %'),
                    Pastilla('Máx ${hs.reduce(max).round()} %'),
                  ]),
                const SizedBox(height: 10),
                GraficaLinea(
                  puntos: pts,
                  valor: (e) => e.h,
                  color: C.lime,
                  lineas: [(umbral.toDouble(), C.amber), (60.0, C.water)],
                  alto: 210,
                ),
                const SizedBox(height: 8),
                Row(children: [
                  _Ley(color: C.amber, texto: 'Empieza a regar ($umbral %)'),
                  const SizedBox(width: 14),
                  const _Ley(color: C.water, texto: 'Deja de regar (60 %)'),
                ]),
              ]),
            ),
            const SizedBox(height: 14),
            Tarjeta(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  IconoRedondo(Icons.thermostat_rounded,
                      color: C.amber, fondo: C.amber.withValues(alpha: 0.12), tam: 34),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Temperatura', style: tx(15, w: FontWeight.w600))),
                  if (p.ultima?.temp != null)
                    Text('${p.ultima!.temp!.toStringAsFixed(1)} °C',
                        style: tx(20, w: FontWeight.w700, ls: -0.5)),
                ]),
                const SizedBox(height: 10),
                GraficaLinea(
                  puntos: temps,
                  valor: (e) => e.temp!,
                  color: C.amber,
                  minY: temps.isEmpty ? 0 : (temps.map((e) => e.temp!).reduce(min) - 3).floorToDouble(),
                  maxY: temps.isEmpty ? 40 : (temps.map((e) => e.temp!).reduce(max) + 3).ceilToDouble(),
                  unidad: '°',
                  alto: 160,
                ),
              ]),
            ),
            const SizedBox(height: 14),
            Tarjeta(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  const IconoRedondo(Icons.air_rounded,
                      color: C.water, fondo: C.waterDeep, tam: 34),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Humedad del aire', style: tx(15, w: FontWeight.w600))),
                  if (p.ultima?.humAire != null)
                    Text('${p.ultima!.humAire!.round()} %',
                        style: tx(20, w: FontWeight.w700, ls: -0.5)),
                ]),
                const SizedBox(height: 10),
                GraficaLinea(
                  puntos: aire,
                  valor: (e) => e.humAire!,
                  color: C.water,
                  alto: 160,
                ),
              ]),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                  p.historial.isEmpty
                      ? 'Mostrando datos en vivo desde que abriste la app'
                      : 'Historial guardado por la Pico W · cada 5 min',
                  style: tx(12, c: C.faint)),
            ),
          ],
        );
      },
    );
  }
}

class _Ley extends StatelessWidget {
  final Color color;
  final String texto;
  const _Ley({required this.color, required this.texto});
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(width: 14, height: 2, color: color),
        const SizedBox(width: 6),
        Text(texto, style: tx(11.5, c: C.muted)),
      ]);
}

class _SelectorRango extends StatelessWidget {
  final List<String> opciones;
  final int activo;
  final ValueChanged<int> alCambiar;
  const _SelectorRango(
      {required this.opciones, required this.activo, required this.alCambiar});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: C.surface,
          borderRadius: BorderRadius.circular(100),
          border: Border.all(color: C.stroke)),
      child: Row(children: [
        for (var i = 0; i < opciones.length; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => alCambiar(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: i == activo ? C.surface3 : Colors.transparent,
                  borderRadius: BorderRadius.circular(100),
                ),
                child: Center(
                    child: Text(opciones[i],
                        style: tx(13,
                            w: FontWeight.w700,
                            c: i == activo ? C.text : C.muted))),
              ),
            ),
          ),
      ]),
    );
  }
}

// usado por otras pantallas
String resumenPunto(Punto p) => '${p.h.round()} % · ${horaCorta(p.t)}';
