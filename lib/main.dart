import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'pantallas/ajustes.dart';
import 'pantallas/bienvenida.dart';
import 'pantallas/historial.dart';
import 'pantallas/inicio.dart';
import 'pantallas/riegos.dart';
import 'service.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
    systemNavigationBarColor: C.bg,
    systemNavigationBarIconBrightness: Brightness.light,
  ));
  await Planta.i.iniciar();
  runApp(const AquaUNI());
}

class AquaUNI extends StatefulWidget {
  const AquaUNI({super.key});
  @override
  State<AquaUNI> createState() => _AquaUNIState();
}

class _AquaUNIState extends State<AquaUNI> {
  late bool bienvenida = !Planta.i.bienvenidaVista;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AquaUNI',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: AnimatedSwitcher(
        duration: const Duration(milliseconds: 450),
        child: bienvenida
            ? PantallaBienvenida(alEntrar: () => setState(() => bienvenida = false))
            : const Principal(),
      ),
    );
  }
}

class Principal extends StatefulWidget {
  const Principal({super.key});
  @override
  State<Principal> createState() => _PrincipalState();
}

class _PrincipalState extends State<Principal> {
  int tab = 0;
  StreamSubscription<String>? sub;

  static const _pantallas = [
    PantallaInicio(),
    PantallaHistorial(),
    PantallaRiegos(),
    PantallaAjustes(),
  ];

  @override
  void initState() {
    super.initState();
    sub = Planta.i.avisos.listen((m) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(m), duration: const Duration(seconds: 3)));
    });
  }

  @override
  void dispose() {
    sub?.cancel();
    super.dispose();
  }

  void _botonRegar() {
    final p = Planta.i;
    final l = p.ultima;
    if (l == null) {
      p.enviar('REGAR');
      return;
    }
    if (l.regando) {
      p.enviar('PARAR');
      return;
    }
    if (l.auto) {
      showModalBottomSheet(
        context: context,
        backgroundColor: C.surface,
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        builder: (ctx) => Padding(
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 30),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: C.strokeStrong, borderRadius: BorderRadius.circular(4))),
            const SizedBox(height: 20),
            Text('Estás en modo automático', style: tx(19, w: FontWeight.w700)),
            const SizedBox(height: 8),
            Text('Para regar con el botón, cambia a modo manual. La app te dirá cuándo regar y cuándo parar.',
                textAlign: TextAlign.center, style: tx(14, c: C.muted, h: 1.4)),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: C.lime,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                ),
                onPressed: () {
                  Navigator.pop(ctx);
                  p.enviar('MANUAL');
                },
                child: Text('Pasar a manual', style: tx(15, w: FontWeight.w700, c: Colors.black)),
              ),
            ),
          ]),
        ),
      );
      return;
    }
    p.enviar('REGAR');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: tab, children: _pantallas),
      ),
      bottomNavigationBar: _BarraInferior(
        tab: tab,
        alCambiar: (i) => setState(() => tab = i),
        alRegar: _botonRegar,
      ),
    );
  }
}

class _BarraInferior extends StatelessWidget {
  final int tab;
  final ValueChanged<int> alCambiar;
  final VoidCallback alRegar;
  const _BarraInferior(
      {required this.tab, required this.alCambiar, required this.alRegar});

  @override
  Widget build(BuildContext context) {
    Widget item(int i, IconData icono, IconData activo, String texto) {
      final sel = tab == i;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => alCambiar(i),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(sel ? activo : icono, color: sel ? C.lime : C.muted, size: 24),
            const SizedBox(height: 4),
            Text(texto,
                style: tx(11, w: FontWeight.w700, c: sel ? C.lime : C.muted)),
          ]),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: SizedBox(
          height: 78,
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
            Container(
              height: 70,
              decoration: BoxDecoration(
                color: const Color(0xF0151B16),
                borderRadius: BorderRadius.circular(100),
                border: Border.all(color: C.stroke),
              ),
              child: Row(children: [
                item(0, Icons.home_outlined, Icons.home_rounded, 'Inicio'),
                item(1, Icons.insights_outlined, Icons.insights_rounded, 'Historial'),
                const SizedBox(width: 72),
                item(2, Icons.water_drop_outlined, Icons.water_drop_rounded, 'Riegos'),
                item(3, Icons.tune_outlined, Icons.tune_rounded, 'Ajustes'),
              ]),
            ),
            Positioned(
              top: -14,
              child: ListenableBuilder(
                listenable: Planta.i,
                builder: (context, _) {
                  final regando = Planta.i.ultima?.regando ?? false;
                  return GestureDetector(
                    onTap: alRegar,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      width: 66,
                      height: 66,
                      decoration: BoxDecoration(
                        color: regando ? C.water : C.lime,
                        shape: BoxShape.circle,
                        border: Border.all(color: C.bg, width: 5),
                      ),
                      child: Icon(regando ? Icons.stop_rounded : Icons.water_drop_rounded,
                          color: Colors.black, size: 28),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
