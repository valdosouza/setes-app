// PROD.E2.P4 (ficha `ficha-prod-e2-p4-painel-de-vinculos.md`, ordem item 5): `tax_rules` como destino de vinculada C
// (D-PR25 §10.5, D38) — a lista nasce filtrada no produto que veio da origem (`criteria`), a faixa diz de onde veio e leva
// de volta (`returnTo` aceito), e o "Novo" — enquanto o filtro da origem estiver ativo — abre a regra com o produto em
// somente leitura. Sem `entry` (aberta pelo menu), tudo como antes.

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
import 'package:setes_web/app/modules/tax_rules/data/datasource/cfop_lookup_datasource.dart';
import 'package:setes_web/app/modules/tax_rules/domain/entity/tax_rule_catalogs.dart';
import 'package:setes_web/app/modules/tax_rules/domain/entity/tax_rule_draft.dart';
import 'package:setes_web/app/modules/tax_rules/domain/entity/tax_rule_list_item.dart';
import 'package:setes_web/app/modules/tax_rules/domain/repository/tax_rule_repository.dart';
import 'package:setes_web/app/modules/tax_rules/domain/usecase/tax_rule_delete.dart';
import 'package:setes_web/app/modules/tax_rules/domain/usecase/tax_rule_get.dart';
import 'package:setes_web/app/modules/tax_rules/domain/usecase/tax_rule_get_catalogs.dart';
import 'package:setes_web/app/modules/tax_rules/domain/usecase/tax_rule_getlist.dart';
import 'package:setes_web/app/modules/tax_rules/domain/usecase/tax_rule_post.dart';
import 'package:setes_web/app/modules/tax_rules/domain/usecase/tax_rule_put.dart';
import 'package:setes_web/app/modules/tax_rules/presentation/bloc/tax_rule_bloc.dart';
import 'package:setes_web/app/modules/tax_rules/presentation/page/tax_rule_page.dart';
import 'package:setes_web/app/modules/tax_rules/tax_rules_module.dart';
import 'package:setes_web/app/shared/linked/linked_origin_banner.dart';
import 'package:setes_web/app/shared/linked/linked_route.dart';
import 'package:setes_web/app/shared/lookup/datasource/state_lookup_datasource.dart';
import 'package:setes_web/app/shared/register/register_search_page.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_widgets/setes_widgets.dart';

import 'support/memory_preferences.dart';

class _RepoMock extends Mock implements TaxRuleRepository {}

class _StateMock extends Mock implements StateLookupDatasource {}

class _CfopMock extends Mock implements CfopLookupDatasource {}

class _SearchMock extends Mock implements SearchCriteriaDatasource {}

class _ApiMock extends Mock implements ApiClient {}

class _FakeDraft extends Fake implements TaxRuleDraft {}

class _PageModule extends Module {
  _PageModule(this.bloc, this._states, this._cfops, this._search);
  final TaxRuleBloc bloc;
  final StateLookupDatasource _states;
  final CfopLookupDatasource _cfops;
  final SearchCriteriaDatasource _search;

  @override
  List<Bind> get binds => [
        Bind.instance<TaxRuleBloc>(bloc),
        Bind.instance<StateLookupDatasource>(_states),
        Bind.instance<CfopLookupDatasource>(_cfops),
        Bind.instance<SearchCriteriaDatasource>(_search),
      ];
}

const _productCriterion = SearchCriterion(
    key: 'product', kind: SearchCriterionKind.lookup, labelKey: 'search.tax-rules.product', lookup: '/api/tax-rules/products');

const _fromProduct = LinkedEntry(criteria: {'product': 12}, returnTo: '/home/merchandise/?id=12');

late _RepoMock _repo;
late _StateMock _states;
late _CfopMock _cfops;
late _SearchMock _search;

/// Chamadas do navegador injetado: (url, título).
late List<(String, Object?)> _navigated;

Future<TaxRuleBloc> _pump(WidgetTester tester, {LinkedEntry entry = const LinkedEntry()}) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  final bloc = TaxRuleBloc(
    getlist: TaxRuleGetlist(repository: _repo),
    get: TaxRuleGet(repository: _repo),
    getCatalogs: TaxRuleGetCatalogs(repository: _repo),
    post: TaxRulePost(repository: _repo),
    put: TaxRulePut(repository: _repo),
    delete: TaxRuleDelete(repository: _repo),
    sortPreference: MemoryPreferences().listSort(),
  );
  Modular.init(_PageModule(bloc, _states, _cfops, _search));
  addTearDown(() {
    try {
      Modular.destroy();
    } catch (_) {}
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(MaterialApp(
      home: TaxRulePage(
          title: 'Regras de Tributação', entry: entry, navigate: (url, title) => _navigated.add((url, title)))));
  await _settle(tester);
  return bloc;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 15; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

Future<void> _close(WidgetTester tester, TaxRuleBloc bloc) async {
  await tester.pumpWidget(const SizedBox());
  await tester.runAsync(bloc.close);
}

/// Critérios de cada chamada da lista, na ordem.
List<SearchCriteriaValues> _listCriteria() => verify(() => _repo.getList(captureAny()))
    .captured
    .cast<ListRequest>()
    .map((request) => request.criteria)
    .toList();

Future<void> _new(WidgetTester tester) async {
  await tester.tap(find.byType(FloatingActionButton));
  await _settle(tester);
  expect(find.byType(TabBar), findsOneWidget);
}

Finder get _productField => find.byWidgetPredicate((w) => w is SetesTextField && w.label == 'Código do Produto');

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeDraft());
    registerFallbackValue(const ListRequest());
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  setUp(() {
    _navigated = [];
    _repo = _RepoMock();
    _states = _StateMock();
    _cfops = _CfopMock();
    _search = _SearchMock();
    when(() => _search.criteria()).thenAnswer((_) async => const [_productCriterion]);
    when(() => _repo.getList(any()))
        .thenAnswer((_) async => Right(PagedResult(items: const <TaxRuleListItem>[], page: 1, pageSize: 20, total: 0)));
    when(() => _repo.getCatalogs()).thenAnswer((_) async => const Right(TaxRuleCatalogs()));
    when(() => _repo.post(any())).thenAnswer((_) async => const Right(unit));
    when(() => _states.list(any())).thenAnswer((_) async => const []);
  });

  testWidgets('(a) do produto 12: 1ª lista com {"product":12}, chip "Produto: 12" e a faixa do produto', (tester) async {
    final bloc = await _pump(tester, entry: _fromProduct);
    expect(_listCriteria().first.toQueryJson(), '{"product":12}');
    expect(find.text('Produto: 12'), findsOneWidget);
    expect(find.text('Aberta a partir do produto 12'), findsOneWidget);
    await _close(tester, bloc);
  });

  testWidgets('(b) "Voltar" da faixa leva ao returnTo; a lista segue sem seta', (tester) async {
    final bloc = await _pump(tester, entry: _fromProduct);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    await tester.tap(find.descendant(of: find.byType(LinkedOriginBanner), matching: find.text('Voltar')));
    await tester.pump();
    expect(_navigated, [('/home/merchandise/?id=12', null)]);
    await _close(tester, bloc);
  });

  testWidgets('(c) "Novo" com o filtro da origem: produto 12 em somente leitura, e o POST leva o produto', (tester) async {
    final bloc = await _pump(tester, entry: _fromProduct);
    await _new(tester);
    final product = tester.widget<SetesTextField>(_productField);
    expect(product.readOnly, isTrue);
    expect(product.controller!.text, '12');

    await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text('Importação')));
    await _settle(tester);
    await tester.tap(find.text('Definir Imposto de Importação nesta regra'));
    await _settle(tester);
    await tester.tap(find.byIcon(Icons.check));
    await _settle(tester);

    final posted = verify(() => _repo.post(captureAny())).captured.single as TaxRuleDraft;
    expect(posted.selector.productId, '12');
    expect((posted.toJson()['selector'] as Map<String, dynamic>)['productId'], 12);
    expect(posted.ii, isNotNull);
    await _close(tester, bloc);
  });

  testWidgets('(d) tirado o chip do produto, o "Novo" abre a regra comum', (tester) async {
    final bloc = await _pump(tester, entry: _fromProduct);
    tester.widget<InputChip>(find.byType(InputChip)).onDeleted!();
    await _settle(tester);
    expect(find.text('Produto: 12'), findsNothing);
    expect(_listCriteria().last.isEmpty, isTrue);
    await _new(tester);
    expect(_productField, findsNothing);
    await _close(tester, bloc);
  });

  testWidgets('(e) sem entry (pelo menu): sem faixa, 1ª lista sem critério, "Novo" sem produto', (tester) async {
    final bloc = await _pump(tester);
    expect(find.byType(LinkedOriginBanner), findsNothing);
    expect(_listCriteria().first.isEmpty, isTrue);
    await _new(tester);
    expect(_productField, findsNothing);
    await _close(tester, bloc);
  });

  testWidgets('(f) produto filtrado à mão, sem entry: "Novo" sem produto (D38)', (tester) async {
    final bloc = await _pump(tester);
    tester
        .widget<RegisterSearchPage<TaxRuleListItem>>(find.byType(RegisterSearchPage<TaxRuleListItem>))
        .onCriteriaChanged!(const SearchCriteriaValues({'product': SearchLookupValue(id: 12, name: 'Parafuso')}));
    await _settle(tester);
    expect(_listCriteria().last.toQueryJson(), '{"product":12}');
    await _new(tester);
    expect(_productField, findsNothing);
    await _close(tester, bloc);
  });

  testWidgets('(h) só returnTo, sem critério: faixa genérica com "Voltar", lista sem critério, "Novo" sem produto',
      (tester) async {
    final bloc = await _pump(tester, entry: const LinkedEntry(returnTo: '/home/merchandise/?id=12'));
    expect(find.text('Aberta a partir de outro cadastro'), findsOneWidget);
    expect(find.descendant(of: find.byType(LinkedOriginBanner), matching: find.text('Voltar')), findsOneWidget);
    expect(_listCriteria().first.isEmpty, isTrue);
    await _new(tester);
    expect(_productField, findsNothing);
    await _close(tester, bloc);
  });

  group('(g) rota: o TaxRulesModule real lê criteria e returnTo da URL', () {
    /// Sobe o app em [initial]; devolve as URLs pedidas ao ApiClient.
    Future<List<String>> run(WidgetTester tester, String initial) async {
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      final api = _ApiMock();
      final urls = <String>[];
      when(() => api.get(any())).thenAnswer((inv) async {
        final url = inv.positionalArguments.first as String;
        urls.add(url);
        if (url.startsWith('/api/tax-rules?')) {
          return {'ok': true, 'data': <dynamic>[], 'page': 1, 'pageSize': 20, 'total': 0};
        }
        return {'ok': true, 'data': <dynamic>[]};
      });
      Modular.setInitialRoute(initial);
      await tester.pumpWidget(ModularApp(
        module: _Root(api),
        child: MaterialApp.router(routeInformationParser: Modular.routeInformationParser, routerDelegate: Modular.routerDelegate),
      ));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      return urls;
    }

    Future<void> finish(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('returnTo interno: a lista leva o criteria codificado e a faixa tem "Voltar"', (tester) async {
      final urls = await run(tester,
          '/home/tax-rules/?criteria=%7B%22product%22%3A12%7D&returnTo=%2Fhome%2Fmerchandise%2F%3Fid%3D12');
      expect(find.byType(TaxRulePage), findsOneWidget);
      expect(urls.where((u) => u.startsWith('/api/tax-rules?')).first, contains('criteria=%7B%22product%22%3A12%7D'));
      expect(find.text('Aberta a partir do produto 12'), findsOneWidget);
      expect(find.descendant(of: find.byType(LinkedOriginBanner), matching: find.text('Voltar')), findsOneWidget);
      await finish(tester);
    });

    testWidgets('returnTo externo é recusado: a faixa do produto sem "Voltar"', (tester) async {
      await run(tester, '/home/tax-rules/?criteria=%7B%22product%22%3A12%7D&returnTo=https%3A%2F%2Fx%2Fhome%2F');
      expect(find.text('Aberta a partir do produto 12'), findsOneWidget);
      expect(find.descendant(of: find.byType(LinkedOriginBanner), matching: find.text('Voltar')), findsNothing);
      await finish(tester);
    });
  });
}

class _HomeLike extends Module {
  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, __) => const Scaffold(body: RouterOutlet()), children: [
          ModuleRoute('/tax-rules', module: TaxRulesModule()),
        ]),
      ];
}

class _Root extends Module {
  _Root(this.api);
  final ApiClient api;

  @override
  List<Bind> get binds => [
        Bind.instance<ApiClient>(api),
        Bind.instance<ListSortPreference>(MemoryPreferences().listSort()),
      ];

  @override
  List<ModularRoute> get routes => [ModuleRoute('/home', module: _HomeLike())];
}
