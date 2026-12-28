import 'package:flutter/material.dart';

import '../service.dart';
import '../theme.dart';
import '../widgets.dart';

class PantallaAjustes extends StatefulWidget {
  const PantallaAjustes({super.key});
  @override
  State<PantallaAjustes> createState() => _PantallaAjustesState();
}

class _PantallaAjustesState extends State<PantallaAjustes> {
  bool _avanzado = false;
  final p = Planta.i;
  late final broker = TextEditingController(text: p.broker);
  late final puerto = TextEditingController(text: p.puerto.toString());
  late final tema = TextEditingController(text: p.tema);

  @override
  void dispose() {
    broker.dispose();
    puerto.dispose();
    tema.dispose();
    super.dispose();
  }

  Future<void> _guardarConexion() async {
    p.broker = broker.text.trim().isEmpty ? 'broker.hivemq.com' : broker.text.trim();
    p.puerto = int.tryParse(puerto.text.trim()) ?? 1883;
    p.tema = tema.text.trim().isEmpty ? 'uni-if471/riego-4bddc7' : tema.text.trim();
    await p.guardar();
    p.conectar();
    if (mounted) {
      FocusScope.of(context).unfocus();
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Reconectando con los nuevos datos…')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: p,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 130),
        children: [
          Text('Ajustes', style: tx(26, w: FontWeight.w700, ls: -0.8)),
          const SizedBox(height: 18),
          Tarjeta(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const IconoRedondo(Icons.cloud_outlined, color: C.water, fondo: C.waterDeep, tam: 34),
                const SizedBox(width: 10),
                Expanded(child: Text('Servidor', style: tx(15, w: FontWeight.w600))),
                Pastilla(
                  switch (p.conexion) {
                    Conexion.conectado => 'Conectado',
                    Conexion.conectando => 'Conectando',
                    Conexion.desconectado => 'Desconectado',
                  },
                  color: switch (p.conexion) {
                    Conexion.conectado => C.lime,
                    Conexion.conectando => C.amber,
                    Conexion.desconectado => C.red,
                  },
                  punto: true,
                ),
              ]),
              const SizedBox(height: 8),
              Text('La Pico W envía los datos a este servidor y la app los lee desde ahí.',
                  style: tx(12.5, c: C.muted, h: 1.4)),
              const SizedBox(height: 4),
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: C.muted, padding: EdgeInsets.zero),
                onPressed: () => setState(() => _avanzado = !_avanzado),
                icon: Icon(_avanzado ? Icons.expand_less_rounded : Icons.expand_more_rounded),
                label: Text('Conexión avanzada', style: tx(13.5, w: FontWeight.w600, c: C.muted)),
              ),
              if (_avanzado) ...[
              const SizedBox(height: 8),
              TextField(controller: broker, decoration: campo('Servidor MQTT')),
              const SizedBox(height: 10),
              TextField(
                  controller: puerto,
                  keyboardType: TextInputType.number,
                  decoration: campo('Puerto')),
              const SizedBox(height: 10),
              TextField(
                  controller: tema,
                  decoration: campo('Tema (igual que en la Pico W)')),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: C.lime,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                  ),
                  onPressed: _guardarConexion,
                  child: Text('Guardar y reconectar',
                      style: tx(14.5, w: FontWeight.w700, c: Colors.black)),
                ),
              ),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          Tarjeta(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const IconoRedondo(Icons.water_rounded, color: C.lime, fondo: C.limeDeep, tam: 34),
                const SizedBox(width: 10),
                Expanded(child: Text('Caudal de la bomba', style: tx(15, w: FontWeight.w600))),
                Text('${p.caudal.toStringAsFixed(1)} L/min',
                    style: tx(15, w: FontWeight.w700, c: C.lime)),
              ]),
              const SizedBox(height: 4),
              Text('Se usa para estimar cuánta agua se gastó en cada riego.',
                  style: tx(12.5, c: C.muted)),
              Slider(
                value: p.caudal,
                min: 0.3,
                max: 4,
                divisions: 37,
                activeColor: C.lime,
                inactiveColor: C.surface3,
                onChanged: (v) {
                  p.caudal = v;
                  p.guardar();
                },
              ),
            ]),
          ),
          const SizedBox(height: 14),
          Tarjeta(
            child: Row(children: [
              const IconoRedondo(Icons.notifications_none_rounded,
                  color: C.amber, fondo: Color(0x22F4B740), tam: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Notificaciones', style: tx(15, w: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text('Cuándo regar, cuándo parar y alertas',
                      style: tx(12.5, c: C.muted)),
                ]),
              ),
              Switch(
                value: p.notificaciones,
                activeThumbColor: Colors.black,
                activeTrackColor: C.lime,
                onChanged: (v) {
                  p.notificaciones = v;
                  p.guardar();
                },
              ),
            ]),
          ),
          const SizedBox(height: 14),
          Tarjeta(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('AquaUNI 1.1', style: tx(15, w: FontWeight.w700)),
              const SizedBox(height: 6),
              Text(
                  'Sistema de riego automático con telemetría inalámbrica.\n'
                  'Sistemas Digitales · IF 471 · UNI',
                  style: tx(12.5, c: C.muted, h: 1.45)),
              const SizedBox(height: 10),
              Text('Manuel Acurio Solar · Zósimo Clemente Barrientos Huamaní',
                  style: tx(12.5, c: C.faint, h: 1.4)),
            ]),
          ),
        ],
      ),
    );
  }
}
