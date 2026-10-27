// Onda C da densidade (2026-10-20) — PROVA na tela REAL de Ordens de Serviço (lista de PROCESSO, fora da fábrica): no desktop a
// lista é uma TABELA (Nº · Cliente · Nota · Data · Itens · Total · NFS-e) com uma linha de 36 px por OS, a caixa de seleção do
// lote na linha e o selo fiscal na última coluna; no celular segue o item de duas linhas (caixa + avatar, "Itens: N · Total: …").
// A seleção do lote (badge da AppBar) funciona nas duas formas. Harness = o do gate adversarial (Modular com binds de teste).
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
import 'package:setes_web/app/modules/service_orders/data/datasource/service_order_datasource.dart';
import 'package:setes_web/app/modules/service_orders/domain/entity/service_order_entity.dart';
import 'package:setes_web/app/modules/service_orders/presentation/bloc/service_order_bloc.dart';
import 'package:setes_web/app/modules/service_orders/presentation/page/service_order_page.dart';
import 'package:setes_web/app/shared/entity/widgets/entity_date.dart';
import 'package:setes_web/app/shared/register/register_paging_bar.dart';
import 'package:setes_web/app/shared/search/search_criteria_datasource.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';
import 'package:setes_widgets/setes_widgets.dart';

import 'support/service_order_bloc_factory.dart';

class _OsDsMock extends Mock implements ServiceOrderDatasource {}

class _SearchMock extends Mock implements SearchCriteriaDatasource {}

class _PageModule extends Module {
  _PageModule(this.bloc, this.search);
  final ServiceOrderBloc bloc;
  final SearchCriteriaDatasource search;

  @override
  List<Bind> get binds => [
        Bind.instance<ServiceOrderBloc>(bloc),
        Bind.instance<ServiceOrderDatasource>(_OsDsMock()),
        Bind.instance<SearchCriteriaDatasource>(search),
      ];
}

const _orders = [
  ServiceOrderListItem(
      id: 10, number: 7001, customerId: 1, customerName: 'Setes Sistemas', dtRecord: '2026-10-20', itemsCount: 2, totalValue: 250),
  ServiceOrderListItem(
      id: 11,
      number: 7002,
      customerId: 2,
      customerName: 'A.S.M Alimentos',
      dtRecord: '2026-10-19',
      itemsCount: 1,
      totalValue: 1234.5,
      fiscalState: 'authorized',
      fiscalEnvironment: 'P',
      nfseNumber: '707'),
];

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void _resize(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
}

Finder _badgeCount(String count) => find.descendant(of: find.byType(Badge), matching: find.text(count));

void main() {
  setUpAll(() {
    registerFallbackValue(SearchCriteriaValues.empty);
    final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;
    Localization.load(const Locale('pt'), translations: Translations(pt));
  });

  setUp(() => CurrentInterface.value = const MenuInterface(id: 1, description: 'service-orders', privileges: ['FATURAR']));
  tearDown(() => CurrentInterface.value = null);

  testWidgets('OS: tabela no desktop com seleção do lote e selo; item no celular — mesma seleção', (tester) async {
    final repo = ServiceOrderRepoMock();
    when(() => repo.getList(any(), any(), page: any(named: 'page'), pageSize: any(named: 'pageSize'), criteria: any(named: 'criteria')))
        .thenAnswer((_) async => const Right(PagedResult(items: _orders, page: 1, pageSize: 10, total: 2)));
    final search = _SearchMock();
    when(() => search.criteria()).thenAnswer((_) async => const <SearchCriterion>[]);
    final bloc = buildServiceOrderBloc(repo: repo);
    Modular.init(_PageModule(bloc, search));
    addTearDown(() {
      try {
        Modular.destroy();
      } catch (_) {}
      tester.view.reset();
    });

    // ---- desktop: 1366×768
    _resize(tester, 1366, 768);
    await tester.pumpWidget(const MaterialApp(home: ServiceOrderPage(title: 'Ordens de Serviço')));
    await _settle(tester);

    expect(find.byType(SetesDataList<ServiceOrderListItem>), findsOneWidget);
    for (final label in ['Nº', 'Cliente', 'Nota', 'Data', 'Itens', 'Total', 'NFS-e']) {
      expect(find.text(label), findsOneWidget, reason: 'cabeçalho $label');
    }
    expect(find.byType(ListTile), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
    expect(find.text('7001'), findsOneWidget);
    expect(find.text('Setes Sistemas'), findsOneWidget);
    expect(find.text('20/10/2026'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // itens, célula crua na tabela
    expect(find.textContaining('707'), findsWidgets); // o selo fiscal na última coluna
    final row = find.ancestor(of: find.text('Setes Sistemas'), matching: find.byType(InkWell)).first;
    expect(tester.getSize(row).height, SetesDataList.rowHeight);
    // alinhamento pelo tipo
    expect(tester.widget<Text>(find.text('2')).textAlign, TextAlign.end);
    expect(tester.widget<Text>(find.text('20/10/2026')).textAlign, TextAlign.center);
    expect(find.byType(RegisterPagingBar), findsOneWidget);

    // seleção do lote: a caixa da linha marca a OS e o badge da AppBar conta
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(_badgeCount('1'), findsNothing);
    await tester.tap(find.byType(Checkbox).first);
    await _settle(tester);
    expect(_badgeCount('1'), findsOneWidget);
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, isTrue);

    // ---- celular: 375×812 — item de duas linhas, a seleção sobrevive
    _resize(tester, 375, 812);
    await _settle(tester);
    expect(find.byType(ListTile), findsNWidgets(2));
    expect(find.byType(CircleAvatar), findsNWidgets(2));
    expect(find.text('Cliente'), findsNothing);
    expect(find.textContaining('Itens: 2'), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value, isTrue);
    expect(_badgeCount('1'), findsOneWidget);
    await tester.tap(find.byType(Checkbox).last);
    await _settle(tester);
    expect(_badgeCount('2'), findsOneWidget);

    // ---- de volta ao desktop: as duas marcadas continuam marcadas na tabela
    _resize(tester, 1366, 768);
    await _settle(tester);
    expect(find.byType(ListTile), findsNothing);
    expect(tester.widgetList<Checkbox>(find.byType(Checkbox)).every((c) => c.value == true), isTrue);
    expect(_badgeCount('2'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(bloc.close);
  });

  testWidgets('OS faturadas (sem FATURAR na aba): tabela sem caixa de seleção', (tester) async {
    // este arquivo já subiu o Modular no cenário anterior; aqui só a peça, com a forma das células da OS
    _resize(tester, 1000, 600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SetesDataList<ServiceOrderListItem>(
          items: _orders,
          codeOf: (o) => '${o.number}',
          cellsOf: (o) => [o.customerName ?? '', '', isoDateToDisplay(o.dtRecord), '${o.itemsCount}', '${o.totalValue}'],
          columns: const [
            SetesListColumn('Cliente'),
            SetesListColumn('Nota', flex: 1),
            SetesListColumn('Data', kind: SetesColumnKind.date),
            SetesListColumn('Itens', kind: SetesColumnKind.number),
            SetesListColumn('Total', kind: SetesColumnKind.number),
          ],
          onTap: (_) {},
        ),
      ),
    ));
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Cliente'), findsOneWidget);
    expect(find.text('19/10/2026'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
