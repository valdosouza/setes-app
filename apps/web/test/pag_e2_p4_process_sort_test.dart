// setes-app:PAG.E2.P4.T1 e T2 — a ordenação nas telas de processo: cinco telas, seis listas. Um teste só para todas: monta o MÓDULO REAL de
// cada tela sobre um ApiClient simulado e as preferências em memória, e confere a URL que chega à API.
import 'dart:async';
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
import 'package:setes_web/app/modules/bank_slips/bank_slips_module.dart';
import 'package:setes_web/app/modules/bank_slips/presentation/bloc/bank_slip_bloc.dart';
import 'package:setes_web/app/modules/checks/checks_module.dart';
import 'package:setes_web/app/modules/checks/presentation/bloc/check_bloc.dart';
import 'package:setes_web/app/modules/order_returns/order_returns_module.dart';
import 'package:setes_web/app/modules/order_returns/presentation/bloc/order_return_bloc.dart';
import 'package:setes_web/app/modules/service_orders/presentation/bloc/service_order_bloc.dart';
import 'package:setes_web/app/modules/service_orders/service_orders_module.dart';
import 'package:setes_web/app/modules/settlements/domain/entity/settlement_entity.dart';
import 'package:setes_web/app/modules/settlements/presentation/bloc/settlement_bloc.dart';
import 'package:setes_web/app/modules/settlements/settlements_module.dart';
import 'package:setes_web/app/shared/register/list_filter_bar.dart';
import 'package:setes_web/app/shared/register/list_sort_control.dart';
import 'package:setes_web/app/shared/register/register_paging_bar.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';
import 'package:setes_web/app/shared/session/current_interface.dart';
import 'package:setes_widgets/setes_widgets.dart';

import 'support/memory_preferences.dart';

class _ApiMock extends Mock implements ApiClient {}

class _NfseApiMock extends Mock implements NfseApiClient {}

const _criteria = SearchCriteriaValues({'x': 'y'});

/// Uma lista: o módulo da tela, a rota, os campos na ordem da API e a aba.
class _Screen {
  const _Screen(this.list, this.module, this.path, this.fields,
      {required this.applyCriteria, required this.otherTab, this.tab = 0, this.status, this.otherStatus, this.detail = true});

  /// Chave da lista — a da preferência e das traduções.
  final String list;
  final Module Function() module;
  final String path;
  final List<String> fields;
  final void Function() applyCriteria;

  /// Aba em que a lista está, e uma outra da tela.
  final int tab;
  final int otherTab;

  /// O recorte da aba na URL, e o da outra (null = a outra aba é outra lista).
  final String? status;
  final String? otherStatus;

  /// Tem detalhe (as baixas não têm).
  final bool detail;

  List<Map<String, String>> get options => [
        for (final f in fields) {'key': f, 'labelKey': 'sort.$list.$f', 'initialDirection': 'asc'},
      ];

  String get saved => '${fields.first}:desc';
}

final _screens = [
  _Screen('order-returns', OrderReturnsModule.new, '/api/order-returns',
      ['number', 'customerName', 'originNumber', 'dtRecord', 'totalValue'],
      status: 'A', otherStatus: 'F', otherTab: 1,
      applyCriteria: () => Modular.get<OrderReturnBloc>().add(const OrderReturnListRequested(criteria: _criteria))),
  _Screen('bank-slips', BankSlipsModule.new, '/api/bank-slips', ['code', 'customerName', 'ourNumber', 'dtExpiration', 'value'],
      status: 'open', otherStatus: 'settled', otherTab: 1,
      applyCriteria: () => Modular.get<BankSlipBloc>().add(const BankSlipListRequested(criteria: _criteria))),
  _Screen('checks', ChecksModule.new, '/api/checks', ['code', 'entityName', 'number', 'issuer', 'value', 'dtCheck'],
      status: 'custody', otherStatus: 'bank', otherTab: 1,
      applyCriteria: () => Modular.get<CheckBloc>().add(const CheckListRequested(criteria: _criteria))),
  _bills,
  _settled,
  _orders,
];

final _bills = _Screen('settlements-bills', SettlementsModule.new, '/api/settlements/bills',
    ['entityName', 'number', 'dtExpiration', 'tagValue', 'balance'],
    status: 'open', otherTab: 1, detail: false,
    applyCriteria: () => Modular.get<SettlementBloc>().add(const SettlementBillsRequested(criteria: _criteria)));
final _settled = _Screen('settlements-settled', SettlementsModule.new, '/api/settlements/settled',
    ['entityName', 'number', 'paidValue', 'dtPayment', 'dtRealPayment', 'settledCode'],
    tab: 1, otherTab: 0, detail: false,
    applyCriteria: () => Modular.get<SettlementBloc>().add(const SettlementSettledRequested(criteria: _criteria)));
final _orders = _Screen('service-orders', ServiceOrdersModule.new, '/api/service-orders',
    ['number', 'customerName', 'dtRecord', 'totalValue', 'invoiceNumber'],
    status: 'A', otherStatus: 'F', otherTab: 1,
    applyCriteria: () => Modular.get<ServiceOrderBloc>().add(const ServiceOrderListRequested(criteria: _criteria)));

/// A linha das listas e o registro do detalhe (cada tela lê só o que tem).
Map<String, dynamic> _record(int id) => {
      'id': id, 'orderId': id, 'parcel': 1, 'event': 1, 'number': '$id', 'customerId': 1, 'customerName': 'Ana', 'entityName': 'Ana',
      'dtRecord': '2027-01-01', 'dtExpiration': '2027-02-01', 'dtCheck': '2027-01-01', 'dtPayment': '2027-01-01',
      'items': <dynamic>[], 'events': <dynamic>[], 'titles': 1,
    };

/// O módulo da tela com o que o AppModule lhe daria.
class _Host extends Module {
  _Host(this.target, this.api, this.prefs);
  final Module target;
  final ApiClient api;
  final MemoryPreferences prefs;

  @override
  List<Bind> get binds => [
        Bind.instance<ApiClient>(api),
        Bind.instance<NfseApiClient>(_NfseApiMock()),
        Bind.instance<ListSortPreference>(prefs.listSort()),
        ...target.binds,
      ];
}

Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

late MemoryPreferences _prefs;

/// Os pedidos de LISTA, na ordem em que chegaram (as duas listas das baixas juntas).
late List<String> _asked;

/// Quando presente, a resposta do n-ésimo pedido de lista espera a vez dela.
late Map<int, Completer<void>> _gates;

/// Quando presente, a resposta do POST espera.
Completer<void>? _postGate;

/// A API que não aceita ordem nenhuma: responde sempre na padrão.
late bool _refuseSort;

ApiClient _api() {
  final api = _ApiMock();
  when(() => api.get(any())).thenAnswer((call) async {
    final path = call.positionalArguments[0] as String;
    if (path.endsWith('/search-criteria')) return {'ok': true, 'data': <dynamic>[]};
    for (final screen in _screens) {
      if (path == '${screen.path}/7') {
        return {'ok': true, 'data': screen.list == 'bank-slips' ? {..._record(7), 'titles': <dynamic>[]} : _record(7)};
      }
      if (!path.startsWith('${screen.path}?')) continue;
      _asked.add(path);
      await _gates[_asked.length]?.future;
      final query = Uri.parse(path).queryParameters;
      return {
        'ok': true,
        'data': [_record(7), _record(8)],
        'page': int.parse(query['page']!),
        'pageSize': int.parse(query['pageSize'] ?? '20'),
        'total': 100,
        'sort': _refuseSort ? null : query['sort'],
        'sortOptions': screen.options,
      };
    }
    throw const NetworkFailure();
  });
  when(() => api.post(any(), any())).thenAnswer((call) async {
    await _postGate?.future;
    return {'ok': true, 'data': <String, dynamic>{'settledCode': 9}};
  });
  return api;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Abre a tela na aba da lista. Na segunda aba das baixas, o primeiro pedido é o dos títulos: sai da conta.
Future<void> _open(WidgetTester tester, _Screen screen) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  final target = screen.module();
  Modular.init(_Host(target, _api(), _prefs));
  addTearDown(() {
    try {
      Modular.destroy();
    } catch (_) {}
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final route = target.routes.whereType<ChildRoute>().first;
  await tester.pumpWidget(MaterialApp(
    home: Builder(builder: (context) => route.child!(context, Modular.args.copyWith(uri: Uri.parse('/')))),
  ));
  await _settle(tester);
  if (screen.tab != 0) {
    await _tab(tester, screen.tab);
    _asked.removeAt(0);
  }
}

/// Sai da tela: a visita acabou (o bloc é do módulo).
Future<void> _leave(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  Modular.destroy();
  await tester.pump();
}

Future<void> _tab(WidgetTester tester, int index) async {
  await tester.tap(find.byType(Tab).at(index));
  await _settle(tester);
}

ListFilterBar _bar(WidgetTester tester) => tester.widget<ListFilterBar>(find.byType(ListFilterBar));
RegisterPagingBar _paging(WidgetTester tester) => tester.widget<RegisterPagingBar>(find.byType(RegisterPagingBar));

Future<void> _filter(WidgetTester tester, String text) async {
  final field = find.descendant(of: find.byType(ListFilterBar), matching: find.byType(EditableText)).first;
  await tester.enterText(field, text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await _settle(tester);
}

Map<String, String> _query(String path) => Uri.parse(path).queryParameters;
Map<String, String> _last() => _query(_asked.last);
ListSort _sort(String text) => ListSort.tryParse(text)!;

/// Escolhe [label] no "Ordenar por", pela tela.
Future<void> _choose(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(ListSortControl), matching: find.byIcon(Icons.arrow_drop_down)));
  await _settle(tester);
  await tester.tap(find.text(label).last);
  await _settle(tester);
}

void main() {
  final pt = _load('pt');

  setUp(() {
    Localization.load(const Locale('pt'), translations: Translations(pt));
    _asked = [];
    _gates = {};
    _postGate = null;
    _refuseSort = false;
  });
  tearDown(CurrentInterface.reset);

  test('as seis listas do passo, com 32 campos, cada uma com a sua chave de preferência', () {
    expect({for (final s in _screens) s.list}, hasLength(6));
    expect(_screens.expand((s) => s.fields), hasLength(32));
    expect({for (final s in _screens) s.list}.difference(ListSortKeys.values.toSet()), isEmpty);
  });

  for (final screen in _screens) {
    final labels = ((pt['sort'] as Map)[screen.list] as Map?)?.cast<String, String>() ?? const {};
    final saved = screen.saved;
    final other = screen.fields[1];
    final status = screen.status == null ? '' : 'status=${screen.status}&';

    group(screen.list, () {
      setUp(() {
        _prefs = MemoryPreferences({'list_sort.${screen.list}': saved});
        // sem CONSULTAR, Boletos não pergunta ao banco ao abrir (essa recarga tem teste próprio)
        CurrentInterface.value = const MenuInterface(id: 1, description: 'x', privileges: ['FATURAR', 'ALTERAR', 'EXCLUIR']);
      });

      testWidgets('abre na ordem gravada, numa chamada só, e mostra as opções traduzidas', (tester) async {
        await _open(tester, screen);
        expect(_asked, ['${screen.path}?${status}page=1&sort=${Uri.encodeComponent(saved)}']);
        expect(_bar(tester).sort, _sort(saved));
        expect(labels.keys.toSet(), screen.fields.toSet());
        expect(find.descendant(of: find.byType(ListSortControl), matching: find.text(labels[screen.fields.first]!)),
            findsWidgets);
      });

      testWidgets('trocar volta à página 1, mantém aba, filtro, critérios e tamanho, e grava; a visita seguinte abre nela',
          (tester) async {
        await _open(tester, screen);
        await _filter(tester, 'ana');
        screen.applyCriteria();
        await _settle(tester);
        _paging(tester).onPageSizeChanged!(50);
        await _settle(tester);
        _paging(tester).onPageChanged(2);
        await _settle(tester);
        expect(_last()['page'], '2');

        await _choose(tester, labels[other]!);
        final asked = _last();
        expect(asked['page'], '1');
        expect(asked['filter'], 'ana');
        expect(asked['pageSize'], '50');
        expect(jsonDecode(asked['criteria']!), {'x': 'y'});
        expect(asked['status'], screen.status);
        expect(asked['sort'], '$other:asc');
        expect(_prefs.values['list_sort.${screen.list}'], '$other:asc');

        await _leave(tester);
        _asked = [];
        await _open(tester, screen);
        expect(_asked, ['${screen.path}?${status}page=1&sort=${Uri.encodeComponent('$other:asc')}']);
      });

      testWidgets('voltar à ordem padrão pede sem ordem e grava vazio', (tester) async {
        await _open(tester, screen);
        await _choose(tester, (pt['register'] as Map)['sortDefault'] as String);
        expect(_last().containsKey('sort'), isFalse);
        expect(_prefs.values['list_sort.${screen.list}'], '');
      });

      testWidgets('ir a outra aba e voltar: a lista continua na ordem dela', (tester) async {
        await _open(tester, screen);
        await _filter(tester, 'ana');
        await _tab(tester, screen.otherTab);
        if (screen.otherStatus != null) {
          expect(_last(), {'status': screen.otherStatus, 'filter': 'ana', 'page': '1', 'pageSize': '20', 'sort': saved});
        } else {
          expect(_last().containsKey('sort'), isFalse, reason: 'a outra lista tem a ordem dela, e ali ninguém escolheu');
        }
        await _tab(tester, screen.tab);
        expect(_last()['status'], screen.status);
        expect(_last()['filter'], 'ana');
        expect(_last()['sort'], saved);
        expect(_bar(tester).sort, _sort(saved));
      });

      testWidgets('preferência fora do ar: abre na padrão, e trocar funciona', (tester) async {
        _prefs.fail = true;
        await _open(tester, screen);
        expect(_asked, ['${screen.path}?${status}page=1']);
        await _choose(tester, labels[other]!);
        expect(_last()['sort'], '$other:asc');
      });

      testWidgets('duas trocas rápidas com as respostas invertidas: vale a última', (tester) async {
        await _open(tester, screen);
        final bar = _bar(tester);
        _gates = {2: Completer<void>(), 3: Completer<void>()};
        bar.onSortChanged!(_sort(saved).reversed);
        await _settle(tester);
        bar.onSortChanged!(_sort('$other:asc'));
        await _settle(tester);
        expect(_asked, hasLength(3));
        _gates[3]!.complete();
        await _settle(tester);
        _gates[2]!.complete();
        await _settle(tester);
        expect(_bar(tester).sort, _sort('$other:asc'));
        expect(find.byType(SetesListTile), findsNWidgets(2), reason: 'a lista carregou');
      });

      testWidgets('a API não aceitou a ordem gravada: mostra a padrão e não apaga a escolha', (tester) async {
        _refuseSort = true;
        await _open(tester, screen);
        expect(_bar(tester).sort, isNull);
        expect(find.byType(SetesListTile), findsNWidgets(2));
        expect(_prefs.values['list_sort.${screen.list}'], saved);
      });

      if (screen.detail) {
        testWidgets('abrir um registro invalida a carga que ainda não voltou, e a volta mantém ordem, filtro e página',
            (tester) async {
          await _open(tester, screen);
          await _filter(tester, 'ana');
          _paging(tester).onPageChanged(3);
          await _settle(tester);
          final openRecord = tester.widget<SetesListTile>(find.byType(SetesListTile).first).onTap!;
          final page = _asked.length + 1;
          _gates = {page: Completer<void>()};
          _paging(tester).onPageChanged(2);
          await _settle(tester);
          openRecord();
          await _settle(tester);
          expect(find.byType(ListFilterBar), findsNothing);
          _gates[page]!.complete();
          await _settle(tester);
          expect(find.byType(ListFilterBar), findsNothing, reason: 'a lista velha não cobre o detalhe');

          await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded).first);
          await _settle(tester);
          expect(_last(), {if (screen.status != null) 'status': screen.status, 'filter': 'ana', 'page': '2', 'pageSize': '20', 'sort': saved});
          expect(_bar(tester).sort, _sort(saved));
        });
      }
    });
  }

  group('Boletos', () {
    final screen = _screens[1];

    testWidgets('a consulta ao banco que volta antes da preferência não pede a lista sem a ordem', (tester) async {
      _prefs = MemoryPreferences({'list_sort.bank-slips': screen.saved})..readGate = Completer<void>();
      await _open(tester, screen);
      expect(_asked, isEmpty, reason: 'o banco já respondeu, e a lista espera a ordem gravada');
      _prefs.readGate!.complete();
      await _settle(tester);
      expect(_asked, ['/api/bank-slips?status=open&page=1&sort=${Uri.encodeComponent(screen.saved)}']);
    });

    testWidgets('trocar a ordem mantém o "só pendências do banco"', (tester) async {
      _prefs = MemoryPreferences();
      await _open(tester, screen);
      await tester.tap(find.byType(SetesCheckbox));
      await _settle(tester);
      expect(_last()['pending'], 'true');
      _bar(tester).onSortChanged!(_sort('value:desc'));
      await _settle(tester);
      expect(_last(), {'status': 'open', 'pending': 'true', 'page': '1', 'pageSize': '20', 'sort': 'value:desc'});
    });
  });

  group('Baixas', () {
    SettlementBloc bloc() => Modular.get<SettlementBloc>();

    testWidgets('cada lista com a sua ordem: trocar numa não mexe na outra', (tester) async {
      _prefs = MemoryPreferences({'list_sort.settlements-bills': 'balance:desc', 'list_sort.settlements-settled': 'paidValue:asc'});
      await _open(tester, _bills);
      expect(_last()['sort'], 'balance:desc');
      await _tab(tester, 1);
      expect(_asked.last, startsWith('/api/settlements/settled?'));
      expect(_last()['sort'], 'paidValue:asc');
      await _choose(tester, 'Data da baixa');
      expect(_asked.last, startsWith('/api/settlements/settled?'));
      expect(_prefs.values, {'list_sort.settlements-bills': 'balance:desc', 'list_sort.settlements-settled': 'dtPayment:asc'});
      await _tab(tester, 0);
      expect(_asked.last, startsWith('/api/settlements/bills?'));
      expect(_last()['sort'], 'balance:desc');
    });

    testWidgets('T2: trocar a ordem não apaga a seleção; critério novo continua apagando (D-BA40)', (tester) async {
      _prefs = MemoryPreferences();
      await _open(tester, _bills);
      await tester.tap(find.byType(SetesListTile).first);
      await _settle(tester);
      Set<String> selected() => (bloc().state as SettlementBillsState).selectedKeys;
      expect(selected(), {'7-1'});
      await _choose(tester, 'Vencimento');
      expect(_last()['sort'], 'dtExpiration:asc');
      expect(selected(), {'7-1'});
      expect(tester.widget<SetesCheckbox>(find.byType(SetesCheckbox).first).value, isTrue);
      _bills.applyCriteria();
      await _settle(tester);
      expect(selected(), isEmpty);
    });

    testWidgets('a resposta atrasada de uma aba não cobre a outra', (tester) async {
      _prefs = MemoryPreferences();
      await _open(tester, _bills);
      _gates = {2: Completer<void>()};
      _bar(tester).onSortChanged!(_sort('number:asc'));
      await _settle(tester);
      await _tab(tester, 1);
      expect(bloc().state, isA<SettlementSettledState>());
      _gates[2]!.complete();
      await _settle(tester);
      expect(bloc().state, isA<SettlementSettledState>());
      expect((bloc().state as SettlementSettledState).items, hasLength(2));
    });

    testWidgets('trocar de aba com a baixa no ar: ao terminar, atualiza a aba que está na tela', (tester) async {
      _prefs = MemoryPreferences({'list_sort.settlements-settled': 'paidValue:asc'});
      await _open(tester, _bills);
      _postGate = Completer<void>();
      bloc().add(const SettlementSettleRequested(SettlementBatchInput(titles: [], bankAccountId: 0, dtPayment: '2027-01-01')));
      await _settle(tester);
      await _tab(tester, 1);
      final before = _asked.length;
      _postGate!.complete();
      await _settle(tester);
      expect(_asked.skip(before), ['/api/settlements/settled?page=1&pageSize=20&sort=${Uri.encodeComponent('paidValue:asc')}']);
      expect(bloc().state, isA<SettlementSettledState>());
      expect((bloc().state as SettlementSettledState).items, hasLength(2));
      await tester.pump(const Duration(seconds: 10));   // a SnackBar do desfecho
    });
  });

  testWidgets('ordens de serviço: trocar a ordem limpa a seleção do lote (a página à vista mudou)', (tester) async {
    _prefs = MemoryPreferences();
    await _open(tester, _orders);
    await tester.tap(find.descendant(of: find.byType(SetesListTile), matching: find.byType(SetesCheckbox)).first);
    await _settle(tester);
    SetesIconButton batch() =>
        tester.widget<SetesIconButton>(find.byWidgetPredicate((w) => w is SetesIconButton && w.icon == Icons.receipt_long_outlined));
    expect(batch().onPressed, isNotNull);
    expect(batch().badgeLabel, '1');
    await _choose(tester, 'Valor total');
    expect(_last()['sort'], 'totalValue:asc');
    expect(batch().onPressed, isNull);
    expect(batch().badgeLabel, '0');
  });

  group('as opções são as que o setes-api declara, com nome nos dois idiomas', () {
    final api = Directory(Platform.environment['SETES_API_DIR'] ?? '../../../setes-api');
    final skip = api.existsSync() ? false : 'setes-api ausente (defina SETES_API_DIR)';
    for (final screen in _screens) {
      test(screen.list, () {
        final module = screen.list.startsWith('settlements') ? 'settlements' : screen.list;
        final keys = [
          for (final m in RegExp("\\{ key: '(\\w+)', labelKey: 'sort\\.${screen.list}\\.(\\w+)'")
              .allMatches(File('${api.path}/src/modules/$module/$module.repository.ts').readAsStringSync()))
            m.group(1)!,
        ];
        expect(keys, screen.fields);
        for (final lang in ['pt', 'en']) {
          final texts = (_load(lang)['sort'] as Map)[screen.list] as Map;
          expect(texts.keys.toSet(), keys.toSet(), reason: lang);
          expect(texts.values.toSet(), hasLength(keys.length), reason: '$lang: nome repetido ou vazio');
          expect(texts.values, everyElement(isNotEmpty));
        }
      }, skip: skip);
    }
  });
}
