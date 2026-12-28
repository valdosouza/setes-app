// PROD.E2.P2.T1 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p2-lista-ficha-3-abas.md`, ordem item 4): lista paginada
// com pesquisa avançada e ficha de 3 abas do módulo merchandise. Montagem no molde de `adversarial_passeio_gate_test.dart`
// (Modular.init com binds mocktail; traduções pt reais). Bloc e casos de uso REAIS sobre o repositório simulado; dados no
// contrato de `merchandise.interface.ts` (setes-api, branch merchandise). O catálogo de campos do cliente chega pelo
// `FieldConfigDatasource` simulado (nomes das colunas do seed 66).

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
import 'package:setes_web/app/shared/field_config/entity/field_config_entity.dart';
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

const _criteria = [
  SearchCriterion(key: 'description', kind: SearchCriterionKind.text, labelKey: '_search.merchandise.description'),
  SearchCriterion(key: 'kind', kind: SearchCriterionKind.options, labelKey: '_search.merchandise.kind', options: ['P', 'M']),
];

PagedResult<MerchandiseListItem> _page(int page, int pageSize) =>
    PagedResult(items: const [_row], page: page, pageSize: pageSize, total: 40);

late _RepoMock _repo;
late _LookupMock _lookup;
late _SearchMock _search;
late _FieldsMock _fields;

/// Monta a tela; devolve o bloc. [config] = catálogo de campos do cliente.
Future<MerchandiseBloc> _pump(WidgetTester tester, {List<FieldConfigEntity> config = const [], int? initialId}) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  when(() => _fields.byModule('merchandise')).thenAnswer((_) async => config);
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
  await tester.pumpWidget(MaterialApp(home: MerchandisePage(title: 'Produtos', initialId: initialId)));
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

int _tabIndex(WidgetTester tester) => tester.widget<TabBar>(find.byType(TabBar)).controller!.index;

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(TabBar), matching: find.text(label)));
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.enterText(_textField(label), text);
  await tester.pump();
}

/// Escolhe [item] na lista de apoio aberta pelo campo [label].
Future<void> _choose(WidgetTester tester, String label, String item) async {
  await tester.tap(_lookupSearch(label));
  await _settle(tester);
  await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text(item)).last);
  await _settle(tester);
}

/// Abre a ficha nova e preenche o mínimo válido (descrição, categoria, marca, unidade).
Future<void> _fillMinimum(WidgetTester tester) async {
  await tester.tap(find.byType(FloatingActionButton));
  await _settle(tester);
  await _type(tester, 'Descrição', 'Parafuso sextavado');
  await _choose(tester, 'Categoria', 'Ferragens');
  await _choose(tester, 'Marca', 'Acme');
  await _choose(tester, 'Unidade', 'UN — Unidade');
}

Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.check));
  await _settle(tester);
}

/// Texto do diálogo de pendência/erro aberto + OK.
Future<String> _dismissDialog(WidgetTester tester) async {
  final texts = [
    for (final e in find.descendant(of: find.byType(AlertDialog), matching: find.byType(Text)).evaluate())
      (e.widget as Text).data ?? '',
  ];
  await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('OK')).first);
  await _settle(tester);
  return texts.join(' | ');
}

MerchandiseInput _posted() => verify(() => _repo.post(captureAny())).captured.single as MerchandiseInput;

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeInput());
    registerFallbackValue(SearchCriteriaValues.empty);
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  setUp(() {
    _repo = _RepoMock();
    _lookup = _LookupMock();
    _search = _SearchMock();
    _fields = _FieldsMock();
    when(() => _search.criteria()).thenAnswer((_) async => _criteria);
    when(() => _repo.getList(any(), page: any(named: 'page'), pageSize: any(named: 'pageSize'),
            criteria: any(named: 'criteria')))
        .thenAnswer((inv) async => Right(_page(inv.namedArguments[#page] as int, (inv.namedArguments[#pageSize] as int?) ?? 20)));
    when(() => _repo.priceLists()).thenAnswer((_) async => const Right(_prices));
    when(() => _repo.getLinks(any()))
        .thenAnswer((_) async => const Right(MerchandiseLinks(tradeUnits: 1, taxRules: 0)));
    when(() => _repo.post(any())).thenAnswer((_) async => const Right(77));
    when(() => _lookup.categories(any())).thenAnswer((_) async => const [MerchandiseLookup(id: 3, description: 'Ferragens')]);
    when(() => _lookup.brands(any())).thenAnswer((_) async => const [MerchandiseLookup(id: 5, description: 'Acme')]);
    when(() => _lookup.measures(any())).thenAnswer(
        (_) async => const [MerchandiseLookup(id: 1, description: 'Unidade', abbreviation: 'UN')]);
    when(() => _lookup.packages(any())).thenAnswer((_) async => const [MerchandiseLookup(id: 4, description: 'Caixa')]);
    when(() => _lookup.financialPlans(any())).thenAnswer((_) async => const []);
  });

  testWidgets('(a) lista: página 1, troca de página e de tamanho, critério da pesquisa avançada vai ao repositório',
      (tester) async {
    final bloc = await _pump(tester);
    expect(find.text('Parafuso'), findsOneWidget);
    verify(() => _repo.getList('', page: 1, pageSize: null, criteria: SearchCriteriaValues.empty)).called(1);

    bloc.add(const MerchandiseListRequested('', page: 2));
    await _settle(tester);
    verify(() => _repo.getList('', page: 2, pageSize: 20, criteria: SearchCriteriaValues.empty)).called(1);

    bloc.add(const MerchandiseListRequested('', pageSize: 50));
    await _settle(tester);
    verify(() => _repo.getList('', page: 1, pageSize: 50, criteria: SearchCriteriaValues.empty)).called(1);

    const criteria = SearchCriteriaValues({'kind': ['M']});
    bloc.add(const MerchandiseListRequested('', criteria: criteria));
    await _settle(tester);
    verify(() => _repo.getList('', page: 1, pageSize: 50, criteria: criteria)).called(1);
    // o critério vira o JSON da query que a API valida (D-BA1)
    expect(criteria.toQueryParam(), 'criteria=${Uri.encodeComponent('{"kind":["M"]}')}');
    await _close(tester, bloc);
  });

  testWidgets('(b) salvar a ficha nova manda o MerchandiseInput esperado (tipo, fiscal, unidade, embalagem, grade)',
      (tester) async {
    final bloc = await _pump(tester);
    await _fillMinimum(tester);
    await _type(tester, 'Código', 'PAR-1');
    await tester.tap(find.text('Matéria-prima'));
    await _choose(tester, 'Embalagem', 'Caixa');
    await _type(tester, 'GTIN (código de barras)', '7891234567895');
    await _tab(tester, 'Fiscal');
    await _type(tester, 'NCM', '73181500');
    await _type(tester, 'CEST', '1000100');
    await _choose(tester, 'Origem da mercadoria', '1 - Estrangeira, importação direta, exceto a indicada no código 6');
    await _choose(tester, 'Finalidade', 'Outras');
    await _tab(tester, 'Preços');
    await tester.enterText(_textField('Preço').first, '10,50');
    await _save(tester);

    final input = _posted();
    expect(input.identifier, 'PAR-1');
    expect(input.description, 'Parafuso sextavado');
    expect(input.kind, 'M');
    expect(input.categoryId, 3);
    expect(input.brandId, 5);
    expect(input.ncm, '73181500');
    expect(input.cest, '1000100');
    expect(input.origin, '1');
    expect(input.purpose, '0');
    expect(input.baseUnit, const MerchandiseBaseUnitInput(measureId: 1, packageId: 4, gtin: '7891234567895'));
    expect(input.prices, const [
      MerchandisePriceInput(priceListId: 1, priceTag: 10.5),
      MerchandisePriceInput(priceListId: 2),
    ]);
    await _close(tester, bloc);
  });

  testWidgets('(c) marca criada na hora: createBrand("Zeta") e o id volta no payload', (tester) async {
    when(() => _lookup.createBrand('Zeta')).thenAnswer((_) async => const MerchandiseLookup(id: 41, description: 'Zeta'));
    final bloc = await _pump(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester);
    await _type(tester, 'Descrição', 'Parafuso');
    await _choose(tester, 'Categoria', 'Ferragens');
    await tester.tap(_lookupSearch('Marca'));
    await _settle(tester);
    await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), 'Zeta');
    await _settle(tester);
    await tester.tap(find.text('Criar «Zeta»'));
    await _settle(tester);
    expect(find.descendant(of: find.byType(SetesLookupField), matching: find.text('Zeta')), findsOneWidget);
    await _choose(tester, 'Unidade', 'UN — Unidade');
    await _save(tester);
    verify(() => _lookup.createBrand('Zeta')).called(1);
    expect(_posted().brandId, 41);
    await _close(tester, bloc);
  });

  testWidgets('(d) unidade criada pelo diálogo de 2 campos (descrição + abreviação "CX") vira a unidade-base', (tester) async {
    when(() => _lookup.createMeasure('Caixa 12', 'CX')).thenAnswer(
        (_) async => const MerchandiseLookup(id: 30, description: 'Caixa 12', abbreviation: 'CX'));
    final bloc = await _pump(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester);
    await _type(tester, 'Descrição', 'Parafuso');
    await _choose(tester, 'Categoria', 'Ferragens');
    await _choose(tester, 'Marca', 'Acme');
    await tester.tap(_lookupSearch('Unidade'));
    await _settle(tester);
    await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), 'Caixa 12');
    await _settle(tester);
    await tester.tap(find.text('Criar «Caixa 12»'));
    await _settle(tester);
    // abreviação obrigatória: confirmar vazio não cria
    await tester.tap(find.byKey(const ValueKey('catalog-item-confirm')));
    await _settle(tester);
    verifyNever(() => _lookup.createMeasure(any(), any()));
    await tester.enterText(
        find.descendant(of: find.byKey(const ValueKey('catalog-item-abbreviation')), matching: find.byType(EditableText)), 'CX');
    await tester.tap(find.byKey(const ValueKey('catalog-item-confirm')));
    await _settle(tester);
    expect(find.text('CX — Caixa 12'), findsOneWidget);
    await _save(tester);
    expect(_posted().baseUnit.measureId, 30);
    await _close(tester, bloc);
  });

  testWidgets('(e) NCM com 7 dígitos e CEST com 6 barram o salvar e abrem a aba Fiscal (RF-NFE-07/08)', (tester) async {
    final bloc = await _pump(tester);
    await _fillMinimum(tester);
    await _tab(tester, 'Fiscal');
    await _type(tester, 'NCM', '7318150');
    await _tab(tester, 'Principal');
    await _save(tester);
    expect(await _dismissDialog(tester), contains('O NCM deve ter 8 dígitos'));
    expect(_tabIndex(tester), 1);
    await _type(tester, 'NCM', '73181500');
    await _type(tester, 'CEST', '100010');
    await _tab(tester, 'Principal');
    await _save(tester);
    expect(await _dismissDialog(tester), contains('O CEST deve ter 7 dígitos'));
    expect(_tabIndex(tester), 1);
    verifyNever(() => _repo.post(any()));
    await _close(tester, bloc);
  });

  testWidgets('(f) catálogo do cliente: NCM obrigatório (e com rótulo próprio) barra o salvar vazio na aba Fiscal',
      (tester) async {
    final bloc = await _pump(tester, config: const [
      FieldConfigEntity(fieldName: 'ncm', kind: 'String', requiredTech: false, required: true, caption: 'NCM do item'),
    ]);
    await _fillMinimum(tester);
    await _save(tester);
    expect(await _dismissDialog(tester), contains('NCM do item'));
    expect(_tabIndex(tester), 1);
    verifyNever(() => _repo.post(any()));
    await _close(tester, bloc);
  });

  testWidgets('(g) fields: ["ncm"] do servidor abre a aba Fiscal com a mensagem do campo', (tester) async {
    when(() => _repo.post(any())).thenAnswer((_) async => const Left(Failure(
        message: 'Dados inválidos', statusCode: 400, code: 'VALIDATION_ERROR',
        fields: [FailureField(field: 'ncm', message: 'O NCM deve ter 8 dígitos')])));
    final bloc = await _pump(tester);
    await _fillMinimum(tester);
    await _tab(tester, 'Fiscal');
    await _type(tester, 'NCM', '00000000');
    await _tab(tester, 'Principal');
    await _save(tester);
    expect(await _dismissDialog(tester), contains('O NCM deve ter 8 dígitos'));
    expect(_tabIndex(tester), 1);
    await _close(tester, bloc);
  });

  testWidgets('(h) a grade de preços manda a comissão; comissão acima de 100 barra na aba Preços', (tester) async {
    final bloc = await _pump(tester);
    await _fillMinimum(tester);
    await _tab(tester, 'Preços');
    await tester.enterText(_textField('Preço').first, '10,00');
    await tester.enterText(_textField('Comissão %').first, '150');
    await _tab(tester, 'Principal');
    await _save(tester);
    expect(await _dismissDialog(tester), contains('Informe uma comissão entre 0 e 100'));
    expect(_tabIndex(tester), 2);
    await tester.enterText(_textField('Comissão %').first, '2,5');
    await _save(tester);
    expect(_posted().prices.first, const MerchandisePriceInput(priceListId: 1, priceTag: 10, aliqKickback: 2.5));
    await _close(tester, bloc);
  });

  testWidgets('(i) CEST válido mostra "Passível de ST (CEST informado)"; vazio não mostra', (tester) async {
    final bloc = await _pump(tester);
    await tester.tap(find.byType(FloatingActionButton));
    await _settle(tester);
    await _tab(tester, 'Fiscal');
    expect(find.byKey(const ValueKey('merchandise-st-seal')), findsNothing);
    await _type(tester, 'CEST', '1000100');
    expect(find.text('Passível de ST (CEST informado)'), findsOneWidget);
    await _type(tester, 'CEST', '');
    expect(find.byKey(const ValueKey('merchandise-st-seal')), findsNothing);
    await _close(tester, bloc);
  });

  testWidgets('(j) ficha do legado (baseUnit null) abre com a unidade vazia e o salvar a pede', (tester) async {
    when(() => _repo.getById(12)).thenAnswer((_) async => const Right(MerchandiseFull(
        id: 12, identifier: 'A-12', description: 'Parafuso', categoryId: 3, categoryDescription: 'Ferragens', brandId: 5,
        brandDescription: 'Acme', baseUnit: null, prices: _prices)));
    final bloc = await _pump(tester);
    await tester.tap(find.text('Parafuso'));
    await _settle(tester);
    expect(find.descendant(of: find.byType(SetesLookupField), matching: find.text('Acme')), findsOneWidget);
    await _save(tester);
    expect(await _dismissDialog(tester), contains('Unidade'));
    verifyNever(() => _repo.put(any(), any()));
    await _close(tester, bloc);
  });

  // PROD.E2.P3 (ficha `ficha-prod-e2-p3-unidades-gtin.md`, ordem item 4): deep link `?id=N` (a volta da sub-rota "Unidades e GTIN")
  // e o GTIN da unidade-base pelo espelho Dart com DV (RF-NFE-10) + o 409 GTIN_TAKEN com o id do outro produto (D-PR19).
  const legacyFull = MerchandiseFull(
      id: 7, identifier: 'A-7', description: 'Arruela', categoryId: 3, categoryDescription: 'Ferragens', brandId: 5,
      brandDescription: 'Acme', prices: _prices,
      baseUnit: MerchandiseBaseUnit(measureId: 1, measureAbbreviation: 'UN', measureDescription: 'Unidade'));

  testWidgets('(P3-a) initialId 7 abre direto a ficha do 7, sem pedir a lista', (tester) async {
    when(() => _repo.getById(7)).thenAnswer((_) async => const Right(legacyFull));
    final bloc = await _pump(tester, initialId: 7);
    expect(find.byType(TabBar), findsOneWidget);
    expect(find.descendant(of: find.byType(SetesTextField), matching: find.text('Arruela')), findsOneWidget);
    verify(() => _repo.getById(7)).called(1);
    verifyNever(() => _repo.getList(any(), page: any(named: 'page'), pageSize: any(named: 'pageSize'),
        criteria: any(named: 'criteria')));
    await _close(tester, bloc);
  });

  testWidgets('(P3-b) GTIN com DV errado barra o salvar com a frase do dígito verificador', (tester) async {
    final bloc = await _pump(tester);
    await _fillMinimum(tester);
    await _type(tester, 'GTIN (código de barras)', '7891234567894');
    await _save(tester);
    expect(await _dismissDialog(tester), contains('dígito verificador GS1'));
    verifyNever(() => _repo.post(any()));
    await _close(tester, bloc);
  });

  testWidgets('(P3-c) 409 GTIN_TAKEN em baseUnit.gtin nomeia o produto 42', (tester) async {
    when(() => _repo.post(any())).thenAnswer((_) async => const Left(Failure(
        message: 'O GTIN 7891234567895 já é do produto 42', statusCode: 409, code: 'GTIN_TAKEN',
        fields: [
          FailureField(field: 'baseUnit.gtin', message: 'GTIN já usado pelo produto 42'),
          FailureField(field: 'id', message: '42'),
        ])));
    final bloc = await _pump(tester);
    await _fillMinimum(tester);
    await _type(tester, 'GTIN (código de barras)', '7891234567895');
    await _save(tester);
    expect(await _dismissDialog(tester), contains('GTIN já usado pelo produto 42'));
    await _close(tester, bloc);
  });

  // PROD.E2.P7.T1 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p7-criar-na-hora-catalogar.md`, mudança 2; D-PR33, PM-48):
  // na ficha, o "criar na hora" de marca, unidade e embalagem só aparece com o CATALOGAR na interface `merchandise`. Os casos (c) e
  // (d) acima seguem provando o caminho com o menu ausente (D-PV17: libera).
  group('criar na hora só com o CATALOGAR', () {
    const createRow = ValueKey('setes-lookup-create');
    const noCatalog = ['VISUALIZAR', 'INSERIR', 'ALTERAR'];
    const fields = ['Marca', 'Unidade', 'Embalagem'];
    tearDown(CurrentInterface.reset);

    testWidgets('(n) sem o CATALOGAR marca, unidade e embalagem só pesquisam', (tester) async {
      CurrentInterface.value = const MenuInterface(id: 1, description: 'merchandise', privileges: noCatalog);
      final bloc = await _pump(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await _settle(tester);
      for (final label in fields) {
        await _openCatalogLookup(tester, label, 'Zeta');
        expect(find.byKey(createRow), findsNothing, reason: label);
        expect(find.text('Criar «Zeta»'), findsNothing, reason: label);
        await _closeCatalogLookup(tester);
      }
      verifyNever(() => _lookup.createBrand(any()));
      verifyNever(() => _lookup.createMeasure(any(), any()));
      verifyNever(() => _lookup.createPackage(any(), any()));
      await _close(tester, bloc);
    });

    testWidgets('(o) com o CATALOGAR marca, unidade e embalagem oferecem criar', (tester) async {
      CurrentInterface.value =
          const MenuInterface(id: 1, description: 'merchandise', privileges: [...noCatalog, 'CATALOGAR']);
      final bloc = await _pump(tester);
      await tester.tap(find.byType(FloatingActionButton));
      await _settle(tester);
      for (final label in fields) {
        await _openCatalogLookup(tester, label, 'Zeta');
        expect(find.descendant(of: find.byKey(createRow), matching: find.text('Criar «Zeta»')), findsOneWidget,
            reason: label);
        await _closeCatalogLookup(tester);
      }
      await _close(tester, bloc);
    });
  });
}

/// Abre a lista de apoio do campo [label] da ficha e digita [filter].
Future<void> _openCatalogLookup(WidgetTester tester, String label, String filter) async {
  await tester.tap(_lookupSearch(label));
  await _settle(tester);
  await tester.enterText(find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)), filter);
  await _settle(tester);
}

Future<void> _closeCatalogLookup(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(Dialog))).pop();
  await _settle(tester);
}
