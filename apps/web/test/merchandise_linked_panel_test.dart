// PROD.E2.P4 (ficha `ficha-prod-e2-p4-painel-de-vinculos.md`, ordem item 3): o painel de vínculos da ficha do
// produto (D-PR25 §10.1/§10.5) — só no produto salvo, abaixo das abas, contagens do GET /:id/links, cartões
// desligados com edição pendente (comparação de valores), "Unidades e GTIN" pela sub-rota e "Regras de
// tributação" pela rota do destino com `criteria` + `returnTo` (D38), visível se o usuário tem a tela (D-PV17).

import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' hide Bind;
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/home/interface_routes.dart';
import 'package:setes_web/app/modules/merchandise/data/datasource/merchandise_lookup_datasource.dart';
import 'package:setes_web/app/modules/merchandise/domain/entity/merchandise_entity.dart';
import 'package:setes_web/app/modules/merchandise/domain/repository/merchandise_repository.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_delete.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_get.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_getlist.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_links_get.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_post.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_price_lists_get.dart';
import 'package:setes_web/app/modules/merchandise/domain/usecase/merchandise_put.dart';
import 'package:setes_web/app/modules/merchandise/presentation/bloc/merchandise_bloc.dart';
import 'package:setes_web/app/modules/merchandise/presentation/page/merchandise_page.dart';
import 'package:setes_web/app/shared/field_config/datasource/field_config_datasource.dart';
import 'package:setes_web/app/shared/linked/linked_card.dart';
import 'package:setes_web/app/shared/linked/linked_routes.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';
import 'package:setes_widgets/setes_widgets.dart';

class _RepoMock extends Mock implements MerchandiseRepository {}

class _LookupMock extends Mock implements MerchandiseLookupDatasource {}

class _SearchMock extends Mock implements SearchCriteriaDatasource {}

class _FieldsMock extends Mock implements FieldConfigDatasource {}

class _FakeInput extends Fake implements MerchandiseInput {}

class _PageModule extends Module {
  _PageModule(this.bloc, this._lookup, this._search, this._fields);
  final MerchandiseBloc bloc;
  final MerchandiseLookupDatasource _lookup;
  final SearchCriteriaDatasource _search;
  final FieldConfigDatasource _fields;

  @override
  List<Bind> get binds => [
        Bind.instance<MerchandiseBloc>(bloc),
        Bind.instance<MerchandiseLookupDatasource>(_lookup),
        Bind.instance<SearchCriteriaDatasource>(_search),
        Bind.instance<FieldConfigDatasource>(_fields),
      ];
}

const _row = MerchandiseListItem(id: 12, identifier: 'A-12', description: 'Parafuso', categoryId: 3,
    categoryDescription: 'Ferragens', brandId: 5, brandDescription: 'Acme');

const _prices = [
  MerchandisePrice(priceListId: 1, priceListDescription: 'Varejo'),
  MerchandisePrice(priceListId: 2, priceListDescription: 'Atacado'),
];

/// Produto 12 salvo e válido (o salvar passa nas pendências).
const _full = MerchandiseFull(
    id: 12, identifier: 'A-12', description: 'Parafuso', categoryId: 3, categoryDescription: 'Ferragens', brandId: 5,
    brandDescription: 'Acme', prices: _prices,
    baseUnit: MerchandiseBaseUnit(measureId: 1, measureAbbreviation: 'UN', measureDescription: 'Unidade'));

const _links = MerchandiseLinks(tradeUnits: 2, taxRules: 3);

const _origin0 = '0 - Nacional, exceto as indicadas nos códigos 3, 4, 5 e 8';
const _origin1 = '1 - Estrangeira, importação direta, exceto a indicada no código 6';

late _RepoMock _repo;
late _LookupMock _lookup;
late _SearchMock _search;
late _FieldsMock _fields;

/// Chamadas do navegador injetado: (url, título).
late List<(String, Object?)> _navigated;

/// Monta a tela; [initialId] abre direto a ficha (deep link `?id=N`).
Future<MerchandiseBloc> _pump(WidgetTester tester, {int? initialId, Size size = const Size(1600, 1200)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  final bloc = MerchandiseBloc(
    getlist: MerchandiseGetlist(repository: _repo),
    get: MerchandiseGet(repository: _repo),
    getLinks: MerchandiseLinksGet(repository: _repo),
    getPriceLists: MerchandisePriceListsGet(repository: _repo),
    post: MerchandisePost(repository: _repo),
    put: MerchandisePut(repository: _repo),
    delete: MerchandiseDelete(repository: _repo),
  );
  Modular.init(_PageModule(bloc, _lookup, _search, _fields));
  addTearDown(() {
    try {
      Modular.destroy();
    } catch (_) {}
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(MaterialApp(
      home: MerchandisePage(
          title: 'Produtos', initialId: initialId, navigate: (url, title) => _navigated.add((url, title)))));
  await _settle(tester);
  return bloc;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _close(WidgetTester tester, MerchandiseBloc bloc) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(bloc.close);
}

Finder _textField(String label) =>
    find.descendant(of: find.byWidgetPredicate((w) => w is SetesTextField && w.label == label), matching: find.byType(EditableText));

Finder _lookupSearch(String label) => find.descendant(
    of: find.byWidgetPredicate((w) => w is SetesLookupField && w.label == label), matching: find.byIcon(Icons.search));

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text(label)));
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.enterText(_textField(label), text);
  await tester.pump();
}

Future<void> _choose(WidgetTester tester, String label, String item) async {
  await tester.tap(_lookupSearch(label));
  await _settle(tester);
  await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(item)).last);
  await _settle(tester);
}

Finder _card(String title) => find.widgetWithText(LinkedCard, title);

Finder _open(String title) => find.descendant(of: _card(title), matching: find.text('Abrir'));

Finder _count(String title, String count) => find.descendant(of: _card(title), matching: find.text(count));

List<bool> _enabled(WidgetTester tester) =>
    [for (final e in find.byType(LinkedCard).evaluate()) (e.widget as LinkedCard).enabled];

/// Os dois cartões desligados ("Salve o registro para abrir") e o "Abrir" não navega.
Future<void> _expectDisabled(WidgetTester tester) async {
  expect(_enabled(tester), [false, false]);
  expect(find.text('Salve o registro para abrir'), findsNWidgets(2));
  await tester.tap(_open('Unidades e GTIN'), warnIfMissed: false);
  await tester.pump();
  expect(_navigated, isEmpty);
}

void _expectEnabled(WidgetTester tester) {
  expect(_enabled(tester), [true, true]);
  expect(find.text('Salve o registro para abrir'), findsNothing);
}

MenuInterface _iface(int id, String key) =>
    MenuInterface(id: id, description: key, i18nKey: key, privileges: const ['VISUALIZAR', 'ALTERAR']);

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeInput());
    registerFallbackValue(SearchCriteriaValues.empty);
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  setUp(() {
    LinkedRoutes.routes = interfaceRoutes;
    _navigated = [];
    _repo = _RepoMock();
    _lookup = _LookupMock();
    _search = _SearchMock();
    _fields = _FieldsMock();
    when(() => _search.criteria()).thenAnswer((_) async => const []);
    when(() => _fields.byModule('merchandise')).thenAnswer((_) async => const []);
    when(() => _repo.getList(any(), page: any(named: 'page'), pageSize: any(named: 'pageSize'),
            criteria: any(named: 'criteria')))
        .thenAnswer((_) async => Right(PagedResult(items: const [_row], page: 1, pageSize: 20, total: 1)));
    when(() => _repo.priceLists()).thenAnswer((_) async => const Right(_prices));
    when(() => _repo.getById(12)).thenAnswer((_) async => const Right(_full));
    when(() => _repo.getLinks(12)).thenAnswer((_) async => const Right(_links));
    when(() => _lookup.categories(any())).thenAnswer((_) async => const [MerchandiseLookup(id: 3, description: 'Ferragens')]);
    when(() => _lookup.brands(any())).thenAnswer((_) async => const [MerchandiseLookup(id: 5, description: 'Acme')]);
    when(() => _lookup.measures(any())).thenAnswer(
        (_) async => const [MerchandiseLookup(id: 1, description: 'Unidade', abbreviation: 'UN')]);
    when(() => _lookup.packages(any())).thenAnswer((_) async => const []);
    when(() => _lookup.financialPlans(any())).thenAnswer((_) async => const []);
  });

  tearDown(() {
    LinkedRoutes.routes = const {};
    CurrentInterface.reset();
  });

  testWidgets('(a) produto novo: nenhum cartão', (tester) async {
    final bloc = await _pump(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester);
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.byType(LinkedCard), findsNothing);
    verifyNever(() => _repo.getLinks(any()));
    await _close(tester, bloc);
  });

  testWidgets('(b) ficha do 12: "Unidades e GTIN" 2 e "Regras de Tributação" 3, habilitados; /links uma vez',
      (tester) async {
    final bloc = await _pump(tester, initialId: 12);
    expect(find.byType(LinkedCard), findsNWidgets(2));
    expect(_count('Unidades e GTIN', '2'), findsOneWidget);
    expect(_count('Regras de Tributação', '3'), findsOneWidget);
    expect(find.text('Abrir'), findsNWidgets(2));
    _expectEnabled(tester);
    verify(() => _repo.getLinks(12)).called(1);
    await _close(tester, bloc);
  });

  testWidgets('(c) o painel aparece nas três abas, fora do SetesTabBarView', (tester) async {
    final bloc = await _pump(tester, initialId: 12);
    for (final tab in ['Principal', 'Fiscal', 'Preços']) {
      await _tab(tester, tab);
      expect(find.byType(LinkedCard), findsNWidgets(2), reason: tab);
      expect(find.descendant(of: find.byType(SetesTabBarView), matching: find.byType(LinkedCard)), findsNothing,
          reason: tab);
    }
    await _close(tester, bloc);
  });

  testWidgets('(d) edição pendente desliga os cartões; voltar ao valor original religa', (tester) async {
    final bloc = await _pump(tester, initialId: 12);
    _expectEnabled(tester);

    await _type(tester, 'Descrição', 'Parafuso sextavado');
    await _expectDisabled(tester);
    await _type(tester, 'Descrição', 'Parafuso');
    _expectEnabled(tester);

    await tester.tap(find.text('Matéria-prima'));
    await tester.pump();
    await _expectDisabled(tester);
    await tester.tap(find.text('Produto acabado'));
    await tester.pump();
    _expectEnabled(tester);

    await _tab(tester, 'Fiscal');
    await _choose(tester, 'Origem da mercadoria', _origin1);
    await _expectDisabled(tester);
    await _choose(tester, 'Origem da mercadoria', _origin0);
    _expectEnabled(tester);

    await _tab(tester, 'Preços');
    await tester.enterText(_textField('Preço').first, '10,00');
    await tester.pump();
    await _expectDisabled(tester);
    await tester.enterText(_textField('Preço').first, '');
    await tester.pump();
    _expectEnabled(tester);
    await _close(tester, bloc);
  });

  testWidgets('(e) "Abrir": a sub-rota das unidades e a rota das regras com criteria + returnTo', (tester) async {
    final bloc = await _pump(tester, initialId: 12);
    await tester.tap(_open('Unidades e GTIN'));
    await tester.pump();
    await tester.tap(_open('Regras de Tributação'));
    await tester.pump();
    expect(_navigated, [
      ('/home/merchandise/12/trade-units', null),
      (
        '/home/tax-rules/?criteria=%7B%22product%22%3A12%7D&returnTo=%2Fhome%2Fmerchandise%2F%3Fid%3D12',
        'Regras de Tributação'
      ),
    ]);
    await _close(tester, bloc);
  });

  testWidgets('(f) /links falha: a ficha abre, os cartões mostram "—" e nenhum diálogo', (tester) async {
    when(() => _repo.getLinks(12)).thenAnswer((_) async => const Left(Failure(message: 'falhou', statusCode: 500)));
    final bloc = await _pump(tester, initialId: 12);
    expect(find.byType(TabBar), findsOneWidget);
    expect(_count('Unidades e GTIN', '—'), findsOneWidget);
    expect(_count('Regras de Tributação', '—'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    await _close(tester, bloc);
  });

  testWidgets('(g1) menu carregado SEM tax-rules: só o cartão "Unidades e GTIN"', (tester) async {
    CurrentInterface.menu = [MenuModule(description: 'Produtos', interfaces: [_iface(40, 'merchandise')])];
    final bloc = await _pump(tester, initialId: 12);
    expect(find.byType(LinkedCard), findsOneWidget);
    expect(_card('Unidades e GTIN'), findsOneWidget);
    expect(_card('Regras de Tributação'), findsNothing);
    await _close(tester, bloc);
  });

  testWidgets('(g2) menu carregado COM tax-rules: os dois cartões', (tester) async {
    CurrentInterface.menu = [
      MenuModule(description: 'Produtos', interfaces: [_iface(40, 'merchandise'), _iface(41, 'tax-rules')]),
    ];
    final bloc = await _pump(tester, initialId: 12);
    expect(find.byType(LinkedCard), findsNWidgets(2));
    expect(_card('Regras de Tributação'), findsOneWidget);
    await _close(tester, bloc);
  });

  testWidgets('(h) 320 × 640, aba Fiscal (P4-2): os dois cartões dentro da tela e nenhum estouro', (tester) async {
    final bloc = await _pump(tester, initialId: 12, size: const Size(320, 640));
    // A aba Principal estoura no SetesRadioGroup de antes do passo (F-PROD-5) — fica fora do caso.
    expect(tester.takeException(),
        anyOf(isNull, isA<FlutterError>().having((e) => e.message, 'message', contains('RenderFlex overflowed'))));
    await _tab(tester, 'Fiscal');
    expect(tester.takeException(), isNull);
    expect(find.byType(LinkedCard), findsNWidgets(2));
    for (final e in find.byType(LinkedCard).evaluate()) {
      final box = e.renderObject! as RenderBox;
      final rect = box.localToGlobal(Offset.zero) & box.size;
      expect(rect.right, lessThanOrEqualTo(320));
      expect(rect.bottom, lessThanOrEqualTo(640));
    }
    await _close(tester, bloc);
  });

  testWidgets('(i) salvar com falha: a ficha continua aberta e os cartões mantêm 2 e 3', (tester) async {
    when(() => _repo.put(any(), any())).thenAnswer((_) async => const Left(Failure(message: 'Falhou', statusCode: 500)));
    final bloc = await _pump(tester, initialId: 12);
    await _type(tester, 'Descrição', 'Parafuso sextavado');
    await tester.tap(find.byIcon(Icons.check));
    await _settle(tester);
    verify(() => _repo.put(12, any())).called(1);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('OK')).first);
    await _settle(tester);
    expect(find.byType(TabBar), findsOneWidget);
    expect(_count('Unidades e GTIN', '2'), findsOneWidget);
    expect(_count('Regras de Tributação', '3'), findsOneWidget);
    await _close(tester, bloc);
  });
}
