// Onda C da densidade (2026-10-20) — PROVA na tela REAL de Cidades (fábrica `RegisterSearchPage`): no desktop a lista é uma TABELA
// com cabeçalho (Cód. · Nome da Cidade · Estado) e uma linha de 36 px por registro; no celular segue o item de duas linhas com o
// avatar do código. Filtro rápido, toque na linha (abre o formulário) e paginação continuam funcionando nas duas formas.
// O Modular é singleton: UM cenário por arquivo; o redimensionamento acontece dentro do mesmo cenário (o shell não recria a tela).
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
import 'package:setes_web/app/modules/cities/domain/entity/city_entity.dart';
import 'package:setes_web/app/modules/cities/domain/repository/city_repository.dart';
import 'package:setes_web/app/modules/cities/domain/usecase/city_delete.dart';
import 'package:setes_web/app/modules/cities/domain/usecase/city_getlist.dart';
import 'package:setes_web/app/modules/cities/domain/usecase/city_post.dart';
import 'package:setes_web/app/modules/cities/domain/usecase/city_put.dart';
import 'package:setes_web/app/modules/cities/presentation/bloc/city_bloc.dart';
import 'package:setes_web/app/modules/cities/presentation/page/city_page.dart';
import 'package:setes_web/app/shared/lookup/datasource/state_lookup_datasource.dart';
import 'package:setes_web/app/shared/register/register_form_page.dart';
import 'package:setes_web/app/shared/register/register_paging_bar.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_widgets/setes_widgets.dart';

class _RepoMock extends Mock implements CityRepository {}

class _StateLookupMock extends Mock implements StateLookupDatasource {}

class _SearchMock extends Mock implements SearchCriteriaDatasource {}

class _PageModule extends Module {
  _PageModule(this.bloc, this.search);
  final CityBloc bloc;
  final SearchCriteriaDatasource search;

  @override
  List<Bind> get binds => [
        Bind.instance<CityBloc>(bloc),
        Bind.instance<StateLookupDatasource>(_StateLookupMock()),
        Bind.instance<SearchCriteriaDatasource>(search),
      ];
}

const _cities = [
  CityEntity(id: 4106902, tbStateId: 41, name: 'Curitiba', stateName: 'Paraná'),
  CityEntity(id: 3550308, tbStateId: 35, name: 'São Paulo', stateName: 'São Paulo'),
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

  testWidgets('Cidades: tabela no desktop, item no celular — filtro, toque e paginação intactos', (tester) async {
    final repo = _RepoMock();
    final filters = <String>[];
    when(() => repo.getList(any(), page: any(named: 'page'), pageSize: any(named: 'pageSize'), criteria: any(named: 'criteria')))
        .thenAnswer((invocation) async {
      filters.add(invocation.positionalArguments.first as String);
      return const Right(PagedResult(items: _cities, page: 1, pageSize: 25, total: 2));
    });
    final search = _SearchMock();
    when(() => search.criteria()).thenAnswer((_) async => const <SearchCriterion>[]);
    final bloc = CityBloc(
      getlist: CityGetlist(repository: repo),
      post: CityPost(repository: repo),
      put: CityPut(repository: repo),
      delete: CityDelete(repository: repo),
    );
    Modular.init(_PageModule(bloc, search));
    addTearDown(() {
      try {
        Modular.destroy();
      } catch (_) {}
      tester.view.reset();
    });

    // ---- desktop: 1366×768 (a tela ocupa a área toda: 1334 px para a lista)
    _resize(tester, 1366, 768);
    await tester.pumpWidget(const MaterialApp(home: CityPage(title: 'Cidades')));
    await _settle(tester);

    expect(find.byType(SetesDataList<CityEntity>), findsOneWidget);
    for (final label in ['Cód.', 'Nome da Cidade', 'Estado']) {
      expect(find.text(label), findsOneWidget, reason: 'cabeçalho $label');
    }
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.text('4106902'), findsOneWidget); // código numa coluna própria
    final row = find.ancestor(of: find.text('Curitiba'), matching: find.byType(InkWell)).first;
    expect(tester.getSize(row).height, SetesDataList.rowHeight);
    expect(find.byType(RegisterPagingBar), findsOneWidget);
    expect(find.text('2 registros'), findsOneWidget);

    // filtro rápido continua disparando a pesquisa no bloc
    await tester.enterText(find.widgetWithText(TextFormField, 'Filtro'), 'cur');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await _settle(tester);
    expect(filters.last, 'cur');
    expect(find.text('Curitiba'), findsOneWidget); // a lista voltou

    // toque na linha abre o formulário; voltar devolve a lista (tabela de novo)
    await tester.tap(find.text('Curitiba'));
    await _settle(tester);
    expect(find.byType(RegisterFormPage), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
    await _settle(tester);
    expect(find.byType(RegisterFormPage), findsNothing);
    expect(find.text('Nome da Cidade'), findsOneWidget);

    // ---- celular: 375×812 — o item de duas linhas de sempre, mesmo estado
    _resize(tester, 375, 812);
    await _settle(tester);
    expect(find.byType(ListTile), findsNWidgets(2));
    expect(find.byType(CircleAvatar), findsNWidgets(2));
    expect(find.text('Nome da Cidade'), findsNothing);
    expect(find.text('Paraná'), findsOneWidget); // subtítulo
    expect(find.byType(RegisterPagingBar), findsOneWidget);
    await tester.tap(find.text('São Paulo').first);
    await _settle(tester);
    expect(find.byType(RegisterFormPage), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
    await _settle(tester);

    // ---- largura intermediária (839 px de área): ainda item — nada estoura
    _resize(tester, 871, 700); // 871 − 32 de padding = 839
    await _settle(tester);
    expect(find.byType(ListTile), findsNWidgets(2));
    _resize(tester, 872, 700); // 840 → tabela
    await _settle(tester);
    expect(find.byType(ListTile), findsNothing);
    expect(find.text('Estado'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(bloc.close);
  });
}
