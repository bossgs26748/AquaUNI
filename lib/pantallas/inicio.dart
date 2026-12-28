import 'package:flutter/material.dart';

import '../models.dart';
import '../service.dart';
import '../theme.dart';
import '../widgets.dart';

class PantallaInicio extends StatelessWidget {
  const PantallaInicio({super.key});

  String _saludo() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Buenos días';
    if (h < 19) return 'Buenas tardes';
    return 'Buenas noches';
  }

  @override
  Widget build(BuildContext context) {
    final p = Planta.i;
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) {
        final l = p.ultima;
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
          children: [
            _Encabezado(saludo: _saludo()),
            const SizedBox(height: 20),
            _TarjetaHumedad(l: l),
            const SizedBox(height: 14),
            _SelectorModo(l: l),
            const SizedBox(height: 14),
            _TarjetaSugerencia(s: p.sugerencia),
            const SizedBox(height: 14),
            _Rejilla(l: l),
            const SizedBox(height: 14),
            _TarjetaProximo(),
            const SizedBox(height: 14),
            _TarjetaEnlace(l: l),
          ],
        );
      },
    );
  }
}

// ----------------------------------------------------------------------
class _Encabezado extends StatelessWidget {
  final String saludo;
  const _Encabezado({required this.saludo});
  @override
  Widget build(BuildContext context) {
    final p = Planta.i;
    final enLinea = p.plantaEnLinea;
    final color = enLinea
        ? C.lime
        : (p.conexion == Conexion.conectado && p.ultima != null ? C.amber : C.red);
    return Row(children: [
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(saludo, style: tx(14, c: C.muted)),
          const SizedBox(height: 2),
          Text('Mi planta', style: tx(26, w: FontWeight.w700, ls: -0.8)),
        ]),
      ),
      Pastilla(p.textoEstadoPlanta, color: color, punto: true),
      const SizedBox(width: 10),
      const IconoRedondo(Icons.location_on_outlined, color: C.muted, tam: 42),
    ]);
  }
}

// ----------------------------------------------------------------------
class _TarjetaHumedad extends StatelessWidget {
  final Lectura? l;
  const _TarjetaHumedad({required this.l});
  @override
  Widget build(BuildContext context) {
    final p = Planta.i;
    final h = l?.hum ?? 0;
    final umbral = l?.umbral ?? 35;
    final mal = l == null || l!.sensorMal;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: C.stroke),
        color: C.surface,
      ),
      child: Stack(children: [
        const Positioned.fill(child: FondoTopografico()),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(children: [
            Row(children: [
              const IconoRedondo(Icons.water_drop_outlined,
                  color: C.lime, fondo: C.limeDeep, tam: 36),
              const SizedBox(width: 10),
              Expanded(
                  child: Text('Humedad del suelo',
                      style: tx(15, w: FontWeight.w600))),
              Text(p.recibidoEn == null ? '' : hace(p.recibidoEn!),
                  style: tx(12, c: C.faint)),
            ]),
            const SizedBox(height: 8),
            MedidorHumedad(valor: h, umbral: umbral, sensorMal: mal),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              _Leyenda(color: C.amber, texto: 'Riega bajo $umbral %'),
              const SizedBox(width: 16),
              const _Leyenda(color: C.water, texto: 'Objetivo 60 %'),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Leyenda extends StatelessWidget {
  final Color color;
  final String texto;
  const _Leyenda({required this.color, required this.texto});
  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(texto, style: tx(12, c: C.muted)),
      ]);
}

// ----------------------------------------------------------------------
class _SelectorModo extends StatelessWidget {
  final Lectura? l;
  const _SelectorModo({required this.l});

  @override
  Widget build(BuildContext context) {
    final auto = l?.auto ?? true;
    final pendiente = Planta.i.comandoPendiente;
    Widget opcion(String texto, IconData icono, bool activo, String cmd) {
      final cargando = pendiente == cmd;
      return Expanded(
        child: GestureDetector(
          onTap: activo ? null : () => Planta.i.enviar(cmd),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(vertical: 13),
            decoration: BoxDecoration(
              color: activo ? C.lime : Colors.transparent,
              borderRadius: BorderRadius.circular(100),
            ),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (cargando)
                const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: C.muted))
              else
                Icon(icono, size: 18, color: activo ? Colors.black : C.muted),
              const SizedBox(width: 8),
              Text(texto,
                  style: tx(14,
                      w: FontWeight.w700, c: activo ? Colors.black : C.muted)),
            ]),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: C.surface,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: C.stroke),
      ),
      child: Row(children: [
        opcion('Automático', Icons.autorenew_rounded, auto, 'AUTO'),
        opcion('Manual', Icons.touch_app_outlined, !auto, 'MANUAL'),
      ]),
    );
  }
}

// ----------------------------------------------------------------------
class _TarjetaSugerencia extends StatelessWidget {
  final Sugerencia s;
  const _TarjetaSugerencia({required this.s});

  (IconData, Color) _estilo() => switch (s.tipo) {
        TipoSugerencia.regar => (Icons.water_drop_rounded, C.water),
        TipoSugerencia.otroRiego => (Icons.water_drop_rounded, C.water),
        TipoSugerencia.esperar => (Icons.hourglass_bottom_rounded, C.amber),
        TipoSugerencia.parar => (Icons.check_circle_rounded, C.lime),
        TipoSugerencia.ok => (Icons.eco_rounded, C.lime),
        TipoSugerencia.regando => (Icons.waves_rounded, C.water),
        TipoSugerencia.alerta => (Icons.warning_amber_rounded, C.red),
        TipoSugerencia.auto => (Icons.autorenew_rounded, C.lime),
        TipoSugerencia.sinDatos => (Icons.sensors_off_outlined, C.muted),
      };

  @override
  Widget build(BuildContext context) {
    final (icono, color) = _estilo();
    final p = Planta.i;
    final l = p.ultima;
    final manual = l != null && !l.auto;
    final bomba = l?.regando ?? false;
    final sinAgua = l?.sinAgua ?? false;
    return Tarjeta(
      color: color.withValues(alpha: 0.08),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconoRedondo(icono, color: color, fondo: color.withValues(alpha: 0.14), tam: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s.titulo, style: tx(17, w: FontWeight.w700, ls: -0.3)),
              const SizedBox(height: 4),
              Text(s.detalle, style: tx(13.5, c: C.muted, h: 1.35)),
            ]),
          ),
        ]),
        if (s.tipo == TipoSugerencia.esperar) ...[
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: LinearProgressIndicator(
              value: 1 - s.segundos / Planta.remojoSeg,
              minHeight: 8,
              backgroundColor: C.surface3,
              color: C.amber,
            ),
          ),
          const SizedBox(height: 8),
          Text('Vuelve a medir en ${s.segundos ~/ 60}:${dos(s.segundos % 60)}',
              style: tx(12.5, w: FontWeight.w600, c: C.amber)),
        ],
        if (manual && !bomba) ...[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: s.conBotonRegar ? C.water : C.surface3,
                foregroundColor: s.conBotonRegar ? Colors.black : C.water,
                disabledBackgroundColor: C.surface3,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
              ),
              onPressed: p.comandoPendiente == null && !sinAgua ? () => p.enviar('REGAR') : null,
              icon: Icon(sinAgua ? Icons.block_rounded : Icons.water_drop_rounded),
              label: Text(sinAgua ? 'Sin agua en el tanque' : 'Regar',
                  style: tx(15,
                      w: FontWeight.w700,
                      c: sinAgua ? C.muted : (s.conBotonRegar ? Colors.black : C.water))),
            ),
          ),
        ],
        if (bomba) ...[
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: C.red,
                side: const BorderSide(color: C.red),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
              ),
              onPressed: () => p.enviar('PARAR'),
              icon: const Icon(Icons.stop_rounded),
              label: Text('Parar riego', style: tx(15, w: FontWeight.w700, c: C.red)),
            ),
          ),
        ],
      ]),
    );
  }
}

// ----------------------------------------------------------------------
class _Rejilla extends StatelessWidget {
  final Lectura? l;
  const _Rejilla({required this.l});
  @override
  Widget build(BuildContext context) {
    String num(double? v, [int dec = 1]) => v == null ? '--' : v.toStringAsFixed(dec);
    final tanqueOk = !(l?.sinAgua ?? false);
    return Column(children: [
      Row(children: [
        Expanded(
            child: _Dato(
                icono: Icons.thermostat_rounded,
                titulo: 'Temperatura',
                valor: num(l?.temp),
                unidad: '°C',
                color: C.amber)),
        const SizedBox(width: 12),
        Expanded(
            child: _Dato(
                icono: Icons.air_rounded,
                titulo: 'Humedad del aire',
                valor: num(l?.humAire, 0),
                unidad: '%',
                color: C.water)),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
            child: _Dato(
                icono: Icons.propane_tank_outlined,
                titulo: 'Tanque de agua',
                valor: l == null ? '--' : (tanqueOk ? 'Con agua' : 'Vacío'),
                unidad: '',
                color: tanqueOk ? C.lime : C.red,
                chico: true)),
        const SizedBox(width: 12),
        Expanded(
            child: _Dato(
                icono: Icons.water_rounded,
                titulo: 'Bomba',
                valor: l == null ? '--' : (l!.bomba ? 'Regando' : 'Apagada'),
                unidad: '',
                color: (l?.bomba ?? false) ? C.water : C.muted,
                chico: true,
                pulso: l?.bomba ?? false)),
      ]),
    ]);
  }
}

class _Dato extends StatelessWidget {
  final IconData icono;
  final String titulo, valor, unidad;
  final Color color;
  final bool chico;
  final bool pulso;
  const _Dato(
      {required this.icono,
      required this.titulo,
      required this.valor,
      required this.unidad,
      required this.color,
      this.chico = false,
      this.pulso = false});
  @override
  Widget build(BuildContext context) {
    return Tarjeta(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconoRedondo(icono, color: color, fondo: color.withValues(alpha: 0.12), tam: 34),
          const Spacer(),
          if (pulso) const _PuntoPulsante(color: C.water),
        ]),
        const SizedBox(height: 14),
        Text(titulo, style: tx(12.5, c: C.muted)),
        const SizedBox(height: 4),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Flexible(
            child: Text(valor,
                overflow: TextOverflow.ellipsis,
                style: tx(chico ? 20 : 28, w: FontWeight.w700, ls: chico ? -0.4 : -1)),
          ),
          if (unidad.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 3, bottom: 3),
              child: Text(unidad, style: tx(14, c: C.muted)),
            ),
        ]),
      ]),
    );
  }
}

class _PuntoPulsante extends StatefulWidget {
  final Color color;
  const _PuntoPulsante({required this.color});
  @override
  State<_PuntoPulsante> createState() => _PuntoPulsanteState();
}

class _PuntoPulsanteState extends State<_PuntoPulsante>
    with SingleTickerProviderStateMixin {
  late final AnimationController a =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..repeat(reverse: true);
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: 0.3, end: 1.0).animate(a),
        child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
      );
}

// ----------------------------------------------------------------------
class _TarjetaProximo extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = Planta.i;
    final d = p.proximoRiego;
    final valores = p.puntos(const Duration(hours: 3)).map((e) => e.h).toList();
    final String grande;
    final String sub;
    if (p.ultima == null) {
      grande = '--';
      sub = 'Sin datos todavía';
    } else if (d == null) {
      grande = 'No pronto';
      sub = 'La humedad se mantiene estable';
    } else if (d == Duration.zero) {
      grande = 'Ahora';
      sub = 'La tierra ya está bajo el umbral';
    } else {
      grande = '≈ ${duracion(d)}';
      final cuando = DateTime.now().add(d);
      sub = 'Según la tendencia de las últimas horas · ${horaCorta(cuando)}';
    }
    return Tarjeta(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconoRedondo(Icons.schedule_rounded, color: C.lime, fondo: C.limeDeep, tam: 34),
          const SizedBox(width: 10),
          Text('Próximo riego estimado', style: tx(14, w: FontWeight.w600)),
        ]),
        const SizedBox(height: 14),
        Text(grande, style: tx(30, w: FontWeight.w700, ls: -1)),
        const SizedBox(height: 2),
        Text(sub, style: tx(12.5, c: C.muted)),
        if (valores.length > 2) ...[
          const SizedBox(height: 12),
          MiniGrafica(valores),
        ],
      ]),
    );
  }
}

// ----------------------------------------------------------------------
class _TarjetaEnlace extends StatelessWidget {
  final Lectura? l;
  const _TarjetaEnlace({required this.l});
  @override
  Widget build(BuildContext context) {
    Widget col(String v, String t) => Expanded(
          child: Column(children: [
            Text(v, style: tx(18, w: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(t, style: tx(11.5, c: C.muted)),
          ]),
        );
    return Tarjeta(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const IconoRedondo(Icons.cell_tower_rounded, color: C.water, fondo: C.waterDeep, tam: 34),
          const SizedBox(width: 10),
          Expanded(child: Text('Enlace de radio HC-12', style: tx(14, w: FontWeight.w600))),
          if (l != null)
            Pastilla(l!.pdr >= 95 ? 'Excelente' : (l!.pdr >= 80 ? 'Regular' : 'Débil'),
                color: l!.pdr >= 95 ? C.lime : (l!.pdr >= 80 ? C.amber : C.red)),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          col(l == null ? '--' : '${l!.pdr.round()} %', 'Entrega'),
          col(l == null ? '--' : '${l!.recibidos}', 'Recibidos'),
          col(l == null ? '--' : '${l!.perdidos}', 'Perdidos'),
          col(l == null ? '--' : '${l!.errores}', 'Dañados'),
        ]),
      ]),
    );
  }
}
