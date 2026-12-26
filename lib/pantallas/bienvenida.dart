import 'package:flutter/material.dart';

import '../service.dart';
import '../theme.dart';
import '../widgets.dart';

class PantallaBienvenida extends StatelessWidget {
  final VoidCallback alEntrar;
  const PantallaBienvenida({super.key, required this.alEntrar});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(children: [
        const Positioned.fill(child: FondoTopografico()),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(26, 20, 26, 26),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                      color: C.lime, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.water_drop_rounded, color: Colors.black, size: 22),
                ),
                const SizedBox(width: 10),
                Text('AquaUNI', style: tx(20, w: FontWeight.w800, ls: -0.5)),
              ]),
              const Spacer(),
              const Center(
                child: MedidorHumedad(valor: 52, umbral: 35, tam: 250),
              ),
              const Spacer(),
              RichText(
                text: TextSpan(
                  style: tx(38, w: FontWeight.w700, ls: -1.5, h: 1.08),
                  children: const [
                    TextSpan(text: 'Tu planta,\nsiempre en su '),
                    TextSpan(text: 'punto.', style: TextStyle(color: C.lime)),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                  'Mide la humedad del suelo, riega sola cuando hace falta y te avisa '
                  'cuándo regar y cuándo parar.',
                  style: tx(15, c: C.muted, h: 1.45)),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: C.lime,
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                  ),
                  onPressed: () async {
                    Planta.i.bienvenidaVista = true;
                    await Planta.i.guardar();
                    alEntrar();
                  },
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('Empezar', style: tx(16, w: FontWeight.w800, c: Colors.black)),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded, size: 20),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
