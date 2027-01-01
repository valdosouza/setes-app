// PROD.E2.P3 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p3-unidades-gtin.md`, ordem item 5): o `MerchandiseModule` REAL
// com a sub-rota "Unidades e GTIN" (`/:id/trade-units`, vinculada B — §12.1) e o escape próprio (`linkedModuleEscape`, D-PR25 §10.5)
// sob uma casa no molde do `route_fallback_linked_test.dart` (shell com `RouterOutlet` que leva `/home/` ao welcome e escape NOS
// FILHOS). A casa de teste fornece o que no app vem do `AppModule` (`ApiClient` e `FieldConfigDatasource`, simulados); os binds do
// módulo são os reais. Mede o destino de cada endereço e quantas vezes a casa nasce (tem de ser 1 — conhecimento negativo do laço).
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/merchandise/merchandise_module.dart';
import 'package:setes_web/app/modules/merchandise/presentation/page/merchandise_page.dart';
import 'package:setes_web/app/modules/merchandise/presentation/page/trade_units_page.dart';
import 'package:setes_web/app/shared/field_config/datasource/field_config_datasource.dart';
import 'package:setes_web/app/shared/routing/route_fallback.dart';

import 'support/memory_preferences.dart';

class _ApiMock extends Mock implements ApiClient {}

class _FieldsMock extends Mock implements FieldConfigDatasource {}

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

class _HomeLike extends Module {
  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, __) => const _HomeShell(), children: [
          ChildRoute('/welcome', child: (_, __) => const Text('BEM-VINDO')),
          ModuleRoute('/merchandise', module: MerchandiseModule()),
          WildcardRoute(child: (_, __) => const Text('BEM-VINDO')),
        ]),
      ];
}

class _Root extends Module {
  _Root(this.api, this.fields);
  final ApiClient api;
  final FieldConfigDatasource fields;

  @override
  List<Bind> get binds => [
        Bind.instance<ApiClient>(api),
        Bind.instance<FieldConfigDatasource>(fields),
        Bind.instance<ListSortPreference>(MemoryPreferences().listSort()),
      ];

  @override
  List<ModularRoute> get routes => [
        ModuleRoute('/home', module: _HomeLike()),
        WildcardRoute(child: (_, __) => const RouteFallback()),
      ];
}

const _full = {
  'id': 7, 'identifier': 'A-7', 'description': 'Arruela', 'kind': 'P', 'categoryId': 3, 'categoryDescription': 'Ferragens',
  'brandId': 5, 'brandDescription': 'Acme', 'ncm': null, 'active': 'S', 'origin': '0', 'purpose': '1', 'st': false,
  'baseUnit': {'measureId': 1, 'measureAbbreviation': 'UN', 'measureDescription': 'Unidade', 'gtin': null},
  'taxableTradeLevel': null, 'defaultSaleTradeLevel': null, 'prices': <dynamic>[],
};

const _units = {
  'levels': [
    {'level': 1, 'measureId': 1, 'measureAbbreviation': 'UN', 'measureDescription': 'Unidade', 'factor': 1, 'gtin': null},
  ],
  'taxableTradeLevel': null,
  'defaultSaleTradeLevel': null,
};

/// Sobe o app em [initial] e devolve o que apareceu, quantas vezes a casa nasceu e o caminho final.
Future<({String shown, int builds, String path})> _run(WidgetTester tester, String initial) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final api = _ApiMock();
  final fields = _FieldsMock();
  when(() => fields.byModule(any())).thenAnswer((_) async => const []);
  when(() => api.get(any())).thenAnswer((inv) async {
    final url = inv.positionalArguments.first as String;
    if (url == '/api/merchandise/7') return {'ok': true, 'data': _full};
    if (url == '/api/merchandise/7/trade-units') return {'ok': true, 'data': _units};
    if (url.startsWith('/api/merchandise/search-criteria')) return {'ok': true, 'data': <dynamic>[]};
    if (url.startsWith('/api/merchandise?')) {
      return {'ok': true, 'data': <dynamic>[], 'page': 1, 'pageSize': 20, 'total': 0};
    }
    return {'ok': true, 'data': <dynamic>[]};
  });

  homeBuilds = 0;
  Modular.setInitialRoute(initial);
  await tester.pumpWidget(ModularApp(
    module: _Root(api, fields),
    child: MaterialApp.router(routeInformationParser: Modular.routeInformationParser, routerDelegate: Modular.routerDelegate),
  ));
  for (var i = 0; i < 30; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  final parts = <String>[
    if (find.byType(TradeUnitsPage).evaluate().isNotEmpty)
      'SUB-ROTA ${tester.widget<TradeUnitsPage>(find.byType(TradeUnitsPage)).merchandiseId}',
    if (find.byType(MerchandisePage).evaluate().isNotEmpty)
      find.byType(TabBar).evaluate().isNotEmpty
          ? 'FICHA ${tester.widget<MerchandisePage>(find.byType(MerchandisePage)).initialId}'
          : 'LISTA',
  ];
  final result = (shown: parts.join(','), builds: homeBuilds, path: Modular.to.path);
  tester.takeException();
  await tester.pumpWidget(const SizedBox());
  return result;
}

void main() {
  setUpAll(() {
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  testWidgets('/home/merchandise/7/trade-units abre a sub-rota do 7, e a casa nasce 1 vez', (tester) async {
    final r = await _run(tester, '/home/merchandise/7/trade-units');
    expect(r.shown, 'SUB-ROTA 7');
    expect(r.builds, 1);
  });

  testWidgets('id que não é número na sub-rota volta à lista do módulo', (tester) async {
    final r = await _run(tester, '/home/merchandise/abc/trade-units');
    expect(r.shown, 'LISTA');
    expect(r.path, merchandiseListRoute);
    expect(r.builds, 1);
  });

  testWidgets('endereço desconhecido dentro do módulo cai na lista dele (escape próprio)', (tester) async {
    final r = await _run(tester, '/home/merchandise/nada/x/');
    expect(r.shown, 'LISTA');
    expect(r.path, merchandiseListRoute);
    expect(r.builds, 1);
  });

  testWidgets('deep link /home/merchandise/?id=7 abre a ficha do 7 (a volta da sub-rota)', (tester) async {
    final r = await _run(tester, '/home/merchandise/?id=7');
    expect(r.shown, 'FICHA 7');
    expect(r.builds, 1);
  });
}
