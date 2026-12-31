// setes-app:PAG.E2.P1.T2 (SETES-APP#52): o "Ordenar por" mostra o campo e a
// direção, inverte, volta ao padrão, some sem opções da API, e se usa pelo
// teclado, pelo leitor de tela e no toque.
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/shared/register/list_filter_bar.dart';
import 'package:setes_web/app/shared/register/list_sort_control.dart';
import 'package:setes_web/app/shared/register/register_search_page.dart';
import 'package:setes_widgets/setes_widgets.dart';

ListSortOption _option(String list, String key, [SortDirection d = SortDirection.asc]) =>
    ListSortOption(key: key, labelKey: 'sort.$list.$key', initialDirection: d);

final _customers = [for (final k in ['code', 'nickTrade', 'nameCompany']) _option('customers', k)];
final _orders = [
  _option('orders', 'number', SortDirection.desc),
  _option('orders', 'customerName'),
  _option('orders', 'salesman'),
  _option('orders', 'dtRecord', SortDirection.desc),
  _option('orders', 'totalValue', SortDirection.desc),
  _option('orders', 'invoiceNumber', SortDirection.desc),
];

Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

/// A lista da fábrica com a ordem viva, como o bloc faria.
class _Host extends StatefulWidget {
  const _Host({required this.options, required this.chosen, this.sort});

  final List<ListSortOption> options;
  final ListSort? sort;
  final List<ListSort?> chosen;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late ListSort? sort = widget.sort;
  late List<ListSortOption> options = widget.options;
  bool loading = false;

  void update(VoidCallback change) => setState(change);

  @override
  Widget build(BuildContext context) => RegisterSearchPage<int>(
        title: 'Clientes',
        items: const [],
        loading: loading,
        rowBuilder: (i) => ['$i'],
        onFilterChanged: (_) {},
        onView: (_) {},
        sort: sort,
        sortOptions: options,
        onSortChanged: (next) {
          widget.chosen.add(next);
          setState(() {
            sort = next;
            loading = true;
          });
        },
      );
}

void main() {
  late List<ListSort?> chosen;

  setUp(() {
    chosen = [];
    Localization.load(const Locale('pt'), translations: Translations(_load('pt')));
  });

  Future<_HostState> pump(
    WidgetTester tester, {
    List<ListSortOption>? options,
    ListSort? sort,
    double width = 1100,
    double textScale = 1,
    bool compact = true,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 800);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: SetesTheme.build(compact: compact),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: _Host(options: options ?? _customers, sort: sort, chosen: chosen),
    ));
    return tester.state(find.byType(_Host));
  }

  final dropdown = find.byType(SetesDropdown<String>);
  final arrow = find.descendant(of: find.byType(ListSortControl), matching: find.byType(IconButton));

  Future<void> settle(WidgetTester tester) => tester.pump(const Duration(milliseconds: 500));

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(dropdown);
    await tester.pump();
    await settle(tester);
    await tester.tap(find.text(label).last);
    await tester.pump();
    await settle(tester);
  }

  testWidgets('sem opções da API: o controle não aparece', (tester) async {
    await pump(tester, options: const []);
    expect(find.text('Ordenar por'), findsNothing);
    expect(find.byType(SetesTextField), findsOneWidget);
  });

  for (final (name, options, labels) in [
    ('Clientes', _customers, ['Código', 'Nome fantasia', 'Razão social']),
    (
      'Pedidos',
      _orders,
      ['Nº do pedido', 'Cliente', 'Vendedor', 'Data do pedido', 'Valor total', 'Nº da nota']
    ),
  ]) {
    testWidgets('$name: a lista oferece a ordem padrão e os campos da API', (tester) async {
      await pump(tester, options: options);
      expect(find.text('Ordenar por'), findsOneWidget);
      expect(find.text('Ordem padrão'), findsOneWidget);
      expect(arrow, findsNothing);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();
      for (final label in ['Ordem padrão', ...labels]) {
        expect(find.text(label).last.hitTestable(), findsOneWidget, reason: label);
      }
    });
  }

  testWidgets('escolher entra com a direção da API; a seta inverte; o padrão volta', (tester) async {
    await pump(tester, options: _orders);
    await choose(tester, 'Data do pedido');
    expect(chosen.last?.toText(), 'dtRecord:desc');
    expect(find.byIcon(Icons.arrow_downward), findsOneWidget);

    await tester.tap(arrow);
    await settle(tester);
    expect(chosen.last?.toText(), 'dtRecord:asc');
    expect(find.byIcon(Icons.arrow_upward), findsOneWidget);
    await tester.tap(arrow);
    await settle(tester);
    expect(chosen.last?.toText(), 'dtRecord:desc');

    await choose(tester, 'Data do pedido');
    expect(chosen, hasLength(3), reason: 'o mesmo campo não recarrega');

    await choose(tester, 'Ordem padrão');
    expect(chosen, hasLength(4));
    expect(chosen.last, isNull);
    expect(arrow, findsNothing);
  });

  testWidgets('ordem que a lista não oferece aparece como a padrão, sem quebrar', (tester) async {
    await pump(tester, sort: const ListSort(key: 'antiga', direction: SortDirection.asc));
    expect(tester.takeException(), isNull);
    expect(find.text('Ordem padrão'), findsOneWidget);
    expect(arrow, findsNothing);
  });

  testWidgets('a API devolveu a padrão no lugar da pedida: o controle acompanha', (tester) async {
    final host = await pump(tester);
    await choose(tester, 'Razão social');
    host.update(() {
      host.sort = null;
      host.loading = false;
    });
    await settle(tester);
    expect(find.text('Ordem padrão'), findsOneWidget);
  });

  testWidgets('teclado: Tab chega ao campo e à seta, Enter abre, Esc devolve o foco', (tester) async {
    await pump(tester, sort: _customers[1].initialSort);
    bool focusIn(Finder where) {
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) return false;
      return find
          .descendant(of: where, matching: find.byElementPredicate((e) => e == focused), matchRoot: true)
          .evaluate()
          .isNotEmpty;
    }

    await tester.tap(find.byType(TextField));
    await tester.pump();
    for (var i = 0; i < 4 && !focusIn(dropdown); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(focusIn(dropdown), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await settle(tester);
    expect(find.text('Razão social').hitTestable(), findsWidgets);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await settle(tester);
    expect(chosen, isEmpty);
    expect(focusIn(dropdown), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(focusIn(arrow), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(chosen.single?.toText(), 'nickTrade:desc');
    expect(focusIn(arrow), isTrue, reason: 'a lista recarrega e o foco fica na seta');
  });

  testWidgets('leitor de tela: o campo diz nome e valor; a seta diz a direção e a ação', (tester) async {
    final handle = tester.ensureSemantics();
    final host = await pump(tester, sort: _customers[1].initialSort);
    expect(find.bySemanticsLabel(RegExp('Ordenar por')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp('Nome fantasia')), findsWidgets);
    expect(find.byTooltip('Ordem crescente. Inverter'), findsOneWidget);
    host.update(() => host.sort = _customers[1].initialSort.reversed);
    await settle(tester);
    expect(find.byTooltip('Ordem decrescente. Inverter'), findsOneWidget);
    // só o controle: a lupa do filtro sem nome é a lacuna 3 da MATRIZ.md, de outro passo
    await tester.pumpWidget(MaterialApp(
      home: SetesScaffold(
        body: ListSortControl(
            options: _customers, sort: _customers[1].initialSort, onChanged: (_) {}),
      ),
    ));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('toque: campo e seta com pelo menos 48 px; desktop, 24', (tester) async {
    await pump(tester, sort: _customers[1].initialSort, width: 375, compact: false);
    for (final target in [dropdown, arrow]) {
      expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(target).width, greaterThanOrEqualTo(48));
    }
    await pump(tester, sort: _customers[1].initialSort);
    await settle(tester);
    expect(tester.getSize(arrow).height, greaterThanOrEqualTo(24));
  });

  testWidgets('largo: na linha do filtro; estreito: na linha de baixo', (tester) async {
    await pump(tester, sort: _customers[1].initialSort);
    final field = find.byType(SetesTextField);
    expect(tester.getTopLeft(dropdown).dy, closeTo(tester.getTopLeft(field).dy, 4));
    expect(tester.getTopLeft(dropdown).dx, greaterThan(tester.getTopRight(field).dx));
    await pump(tester, sort: _customers[1].initialSort, width: 375);
    expect(tester.getTopLeft(dropdown).dy, greaterThan(tester.getBottomLeft(field).dy));
  });

  for (final width in [320.0, 375.0, 700.0]) {
    testWidgets('${width.toInt()} px com o texto a 200%: nada estoura', (tester) async {
      await pump(tester, options: _orders, sort: _orders[3].initialSort, width: width, textScale: 2);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('o texto e o foco do filtro ficam quando a ordem aparece ou muda de linha', (tester) async {
    final host = await pump(tester, options: const []);
    await tester.enterText(find.byType(TextField), 'ana');
    host.update(() => host.options = _customers);
    await tester.pump();
    expect(find.byType(ListFilterBar), findsOneWidget);
    expect(dropdown, findsOneWidget);
    tester.view.physicalSize = const Size(400, 800);
    await tester.pump();
    expect(find.text('ana'), findsOneWidget);
    expect(tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus, isTrue);
  });

  test('os textos existem nos dois idiomas', () {
    for (final lang in ['pt', 'en']) {
      final all = _load(lang);
      Object? at(String path) =>
          path.split('.').fold<Object?>(all, (node, key) => (node as Map<String, dynamic>?)?[key]);
      for (final key in [
        'register.sortBy',
        'register.sortDefault',
        'register.sortAscending',
        'register.sortDescending',
        for (final option in [..._customers, ..._orders]) option.labelKey,
      ]) {
        expect(at(key), isA<String>(), reason: '$lang $key');
      }
    }
  });
}
