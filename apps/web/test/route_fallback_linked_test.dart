// Rota de escape de módulo COM SUB-ROTAS (telas vinculadas tipo B — D-PR25 §10.5; ficha PROD.E2.P1). Forma real do app: casa com shell
// (`RouterOutlet`) que redireciona `/home/` ao welcome e escape NOS FILHOS (variante `wildcardInChildren` do route_fallback_loop_test);
// dentro dela um módulo de interface `/home/m` com lista, sub-rota `/:id/units` e `linkedModuleEscape` por último. Mede quantas vezes a
// casa nasce (tem de ser 1 — conhecimento negativo do laço, ARQUITETURA_MODULOS.md "Rota de escape"). O Modular é singleton: cada
// abertura desmonta o app no fim.
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/shared/linked/linked_escape.dart';
import 'package:setes_web/app/shared/linked/linked_route.dart';
import 'package:setes_web/app/shared/routing/route_fallback.dart';

int homeBuilds = 0;

class _HomeShell extends StatefulWidget {
  const _HomeShell();
  @override
  State<_HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<_HomeShell> {
  @override
  void initState() {
    super.initState();
    homeBuilds++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final path = Modular.to.path;
      if (mounted && (path == '/home' || path == '/home/')) Modular.to.navigate('/home/welcome/');
    });
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Column(children: [Text('SHELL'), Expanded(child: RouterOutlet())]));
}

class _InterfaceModule extends Module {
  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, args) => Text('LISTA id=${deepLinkId(args.queryParams)}')),
        ChildRoute('/:id/units', child: (_, args) => Text('SUB-ROTA ${args.params['id']}')),
        linkedModuleEscape('/home/m/'),
      ];
}

class _HomeLike extends Module {
  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, __) => const _HomeShell(), children: [
          ChildRoute('/welcome', child: (_, __) => const Text('BEM-VINDO')),
          ModuleRoute('/m', module: _InterfaceModule()),
          WildcardRoute(child: (_, __) => const Text('BEM-VINDO')),
        ]),
      ];
}

class _AuthLike extends Module {
  @override
  List<ModularRoute> get routes => [ChildRoute('/login', child: (_, __) => const Text('LOGIN'))];
}

class _Root extends Module {
  @override
  List<ModularRoute> get routes => [
        ModuleRoute('/', module: _AuthLike()),
        ModuleRoute('/home', module: _HomeLike()),
        WildcardRoute(child: (_, __) => const RouteFallback()),
      ];
}

/// Sobe o app em [initial], deixa 3 s de relógio do teste rolarem e devolve o texto do conteúdo e quantas vezes a casa nasceu.
Future<({String shown, int builds, String path})> _run(WidgetTester tester, String initial) async {
  homeBuilds = 0;
  Modular.setInitialRoute(initial);
  await tester.pumpWidget(ModularApp(
    module: _Root(),
    child: MaterialApp.router(routeInformationParser: Modular.routeInformationParser, routerDelegate: Modular.routerDelegate),
  ));
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  final shown = find
      .byType(Text)
      .evaluate()
      .map((e) => (e.widget as Text).data ?? '')
      .where((s) => s.startsWith('LISTA') || s.startsWith('SUB-ROTA') || s == 'BEM-VINDO' || s == 'LOGIN')
      .join(',');
  final result = (shown: shown, builds: homeBuilds, path: Modular.to.path);
  tester.takeException();
  await tester.pumpWidget(const SizedBox());
  return result;
}

void main() {
  testWidgets('endereço desconhecido DENTRO do módulo com sub-rotas cai na LISTA dele, e a casa nasce 1 vez', (tester) async {
    final r = await _run(tester, '/home/m/nada/x/');
    expect(r.shown, 'LISTA id=null');
    expect(r.path, '/home/m/');
    expect(r.builds, 1);
  });

  testWidgets('a sub-rota /:id/units segue intacta com o escape do módulo, e a casa nasce 1 vez', (tester) async {
    final r = await _run(tester, '/home/m/5/units');
    expect(r.shown, 'SUB-ROTA 5');
    expect(r.builds, 1);
  });

  testWidgets('deep link /home/m/?id=7 abre a lista com o id lido da query, e a casa nasce 1 vez', (tester) async {
    final r = await _run(tester, '/home/m/?id=7');
    expect(r.shown, 'LISTA id=7');
    expect(r.builds, 1);
  });
}
