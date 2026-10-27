// Onda C da densidade (2026-10-20) — PROVA na tela REAL de Clientes (fábrica `RegisterSearchPage`): no desktop a lista é uma TABELA
// com cabeçalho (Cód. · Nome · Razão Social · Situação) e uma linha de 36 px por registro; no celular segue o item de duas linhas
// com o avatar do código e o subtítulo "Razão Social · Situação". Filtro rápido, toque na linha e paginação continuam funcionando.
// O Modular é singleton: UM cenário por arquivo; o redimensionamento acontece dentro do mesmo cenário.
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
import 'package:setes_web/app/modules/customers/data/datasource/customer_partnership_datasource.dart';
import 'package:setes_web/app/modules/customers/domain/entity/object_customer.dart';
import 'package:setes_web/app/modules/customers/domain/repository/customer_repository.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_delete.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_get.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_getlist.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_post.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_put.dart';
import 'package:setes_web/app/modules/customers/presentation/bloc/customer_bloc.dart';
import 'package:setes_web/app/modules/customers/presentation/page/customer_page.dart';
import 'package:setes_web/app/shared/entity/data/entity_by_document_datasource.dart';
import 'package:setes_web/app/shared/lookup/datasource/carrier_lookup_datasource.dart';
import 'package:setes_web/app/shared/lookup/datasource/city_lookup_datasource.dart';
import 'package:setes_web/app/shared/lookup/datasource/country_lookup_datasource.dart';
import 'package:setes_web/app/shared/lookup/datasource/salesman_lookup_datasource.dart';
import 'package:setes_web/app/shared/lookup/datasource/state_lookup_datasource.dart';
import 'package:setes_web/app/shared/register/register_paging_bar.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_widgets/setes_widgets.dart';

class _RepoMock extends Mock implements CustomerRepository {}

class _CountryMock extends Mock implements CountryLookupDatasource {}

class _StateMock extends Mock implements StateLookupDatasource {}

class _CityMock extends Mock implements CityLookupDatasource {}

class _SalesmanMock extends Mock implements SalesmanLookupDatasource {}

class _CarrierMock extends Mock implements CarrierLookupDatasource {}

class _ByDocMock extends Mock implements EntityByDocumentDatasource {}

class _PartnershipMock extends Mock implements CustomerPartnershipDatasource {}

class _SearchMock extends Mock implements SearchCriteriaDatasource {}

class _PageModule extends Module {
  _PageModule(this.bloc, this.search);
  final CustomerBloc bloc;
  final SearchCriteriaDatasource search;

  @override
  List<Bind> get binds => [
        Bind.instance<CustomerBloc>(bloc),
        Bind.instance<CountryLookupDatasource>(_CountryMock()),
        Bind.instance<StateLookupDatasource>(_StateMock()),
        Bind.instance<CityLookupDatasource>(_CityMock()),
        Bind.instance<SalesmanLookupDatasource>(_SalesmanMock()),
        Bind.instance<CarrierLookupDatasource>(_CarrierMock()),
        Bind.instance<EntityByDocumentDatasource>(_ByDocMock()),
        Bind.instance<CustomerPartnershipDatasource>(_PartnershipMock()),
        Bind.instance<SearchCriteriaDatasource>(search),
      ];
}

const _customers = [
  CustomerListItem(id: 1, nickTrade: 'Setes', nameCompany: 'Setes Sistemas Ltda', active: true),
  CustomerListItem(id: 2, nickTrade: 'A.S.M', nameCompany: 'A.S.M Alimentos', active: false),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void _resize(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
}

void main() {
  setUpAll(() {
    registerFallbackValue(SearchCriteriaValues.empty);
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  testWidgets('Clientes: tabela no desktop, item no celular — filtro, toque e paginação intactos', (tester) async {
    final repo = _RepoMock();
    final filters = <String>[];
    final pages = <int>[];
    when(() => repo.getList(any(), page: any(named: 'page'), pageSize: any(named: 'pageSize'), criteria: any(named: 'criteria')))
        .thenAnswer((invocation) async {
      filters.add(invocation.positionalArguments.first as String);
      final page = invocation.namedArguments[#page] as int;
      pages.add(page);
      return Right(PagedResult(items: _customers, page: page, pageSize: 2, total: 5));
    });
    final search = _SearchMock();
    when(() => search.criteria()).thenAnswer((_) async => const <SearchCriterion>[]);
    final bloc = CustomerBloc(
      getlist: CustomerGetlist(repository: repo),
      get: CustomerGet(repository: repo),
      post: CustomerPost(repository: repo),
      put: CustomerPut(repository: repo),
      delete: CustomerDelete(repository: repo),
    );
    Modular.init(_PageModule(bloc, search));
    addTearDown(() {
      try {
        Modular.destroy();
      } catch (_) {}
      tester.view.reset();
    });

    // ---- desktop: 1366×768
    _resize(tester, 1366, 768);
    await tester.pumpWidget(const MaterialApp(home: CustomerPage(title: 'Clientes')));
    await _settle(tester);

    expect(find.byType(SetesDataList<CustomerListItem>), findsOneWidget);
    for (final label in ['Cód.', 'Nome', 'Razão Social', 'Situação']) {
      expect(find.text(label), findsOneWidget, reason: 'cabeçalho $label');
    }
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.text('Setes'), findsOneWidget);
    expect(find.text('Setes Sistemas Ltda'), findsOneWidget);
    expect(find.text('Ativo'), findsOneWidget);
    expect(find.text('Inativo'), findsOneWidget);
    final row = find.ancestor(of: find.text('Setes Sistemas Ltda'), matching: find.byType(InkWell)).first;
    expect(tester.getSize(row).height, SetesDataList.rowHeight);
    // as células da mesma coluna alinham entre as linhas
    expect(tester.getTopLeft(find.text('Ativo')).dx, tester.getTopLeft(find.text('Inativo')).dx);

    // paginação: 5 registros em páginas de 2 — "próxima" pede a página 2
    expect(find.byType(RegisterPagingBar), findsOneWidget);
    expect(find.text('5 registros'), findsOneWidget);
    expect(find.text('1 de 3'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_right));
    await _settle(tester);
    expect(pages.last, 2);
    expect(find.text('2 de 3'), findsOneWidget);
    expect(find.text('Razão Social'), findsOneWidget); // continua tabela

    // filtro rápido
    await tester.enterText(find.widgetWithText(TextFormField, 'Filtro'), 'setes');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(filters.last, 'setes');

    // toque na linha abre a edição (GET do cliente)
    when(() => repo.get(1)).thenAnswer((_) async => const Right(ObjectCustomer()));
    await tester.tap(find.text('Setes Sistemas Ltda'));
    await _settle(tester);
    verify(() => repo.get(1)).called(1);
    expect(find.byIcon(Icons.arrow_back_ios_rounded), findsOneWidget); // formulário aberto
    await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
    await _settle(tester);
    expect(find.text('Razão Social'), findsOneWidget);

    // ---- celular: 375×812
    _resize(tester, 375, 812);
    await _settle(tester);
    expect(find.byType(ListTile), findsNWidgets(2));
    expect(find.byType(CircleAvatar), findsNWidgets(2));
    expect(find.text('Razão Social'), findsNothing);
    expect(find.text('Setes Sistemas Ltda · Ativo'), findsOneWidget);
    expect(find.text('A.S.M Alimentos · Inativo'), findsOneWidget);
    expect(find.byType(RegisterPagingBar), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(bloc.close);
  });
}
