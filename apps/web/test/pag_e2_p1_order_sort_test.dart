// setes-app:PAG.E2.P1.T3 e T5 — Pedidos: a primeira carga já sai na ordem
// gravada do usuário; trocar volta à página 1 e mantém filtro e critérios;
// voltar do detalhe mantém; resposta velha não vence a nova.
import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/orders/data/datasource/order_datasource.dart';
import 'package:setes_web/app/modules/orders/domain/entity/order_entity.dart';
import 'package:setes_web/app/modules/orders/presentation/bloc/order_bloc.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';

import 'support/memory_preferences.dart';
import 'support/order_bloc_factory.dart';

class _ApiMock extends Mock implements ApiClient {}

const _saved = ListSort(key: 'dtRecord', direction: SortDirection.desc);
const _criteria = SearchCriteriaValues({'name': 'x'});
const _options = [
  ListSortOption(key: 'dtRecord', labelKey: 'sort.orders.dtRecord', initialDirection: SortDirection.desc),
];

void main() {
  late OrderRepoMock repo;
  late MemoryPreferences prefs;
  late OrderBloc bloc;
  late List<ListRequest> asked;
  late List<String> statuses;

  /// Quando presente, a resposta de cada pedido espera a vez dela.
  Map<int, Completer<void>>? gates;

  OrderBloc build() => buildOrderBloc(repo: repo, sortPreference: prefs.listSort());

  Future<void> add(OrderEvent event) async {
    bloc.add(event);
    await pumpEventQueue();
  }

  OrderListState list() => bloc.state as OrderListState;

  setUpAll(() => registerFallbackValue(const ListRequest()));

  setUp(() {
    repo = OrderRepoMock();
    prefs = MemoryPreferences({'list_sort.orders': _saved.toText()});
    asked = [];
    statuses = [];
    gates = null;
    // a API: devolve a ordem pedida e a página pedida, com 100 registros
    when(() => repo.getList(any(), any())).thenAnswer((call) async {
        statuses.add(call.positionalArguments[0] as String);
      final request = call.positionalArguments[1] as ListRequest;
      asked.add(request);
      await gates?[asked.length]?.future;
      return Right(PagedResult(
        items: [OrderListItem.fromJson(const {'id': 7, 'customerId': 1, 'salesmanId': 2, 'status': 'A'})],
        page: request.page,
        pageSize: 20,
        total: 100,
        sort: request.sort,
        sortOptions: _options,
      ));
    });
    when(() => repo.getById(any())).thenAnswer((_) async => const Left(Failure(message: 'fora do ar')));
    bloc = build();
  });

  tearDown(() => bloc.close());

  test('a primeira carga já sai com a ordem gravada, numa chamada só', () async {
    await add(const OrderListRequested(status: 'A', filter: ''));
    expect(asked, const [ListRequest(sort: _saved)]);
    expect(list().request.sort, _saved);
    expect(list().sortOptions, _options);
  });

  test('preferência fora do ar: carrega na padrão, e trocar funciona sem gravar', () async {
    prefs.fail = true;
    await add(const OrderListRequested(status: 'A', filter: ''));
    expect(asked, const [ListRequest()]);
    await add(OrderSortRequested(_saved.reversed));
    expect(asked.last.sort, _saved.reversed);
    expect(list().items, hasLength(1));
  });

  test('filtrar durante a leitura da preferência: uma carga só, com filtro e ordem', () async {
    final gate = prefs.readGate = Completer<void>();
    await add(const OrderListRequested(status: 'A', filter: ''));
    await add(const OrderListRequested(filter: 'ana', criteria: _criteria));
    expect(asked, isEmpty);
    gate.complete();
    await pumpEventQueue();
    expect(asked, const [ListRequest(filter: 'ana', criteria: _criteria, sort: _saved)]);
    expect(list().loading, isFalse);
  });

  test('trocar a ordem volta à página 1, mantém filtro e critérios, e grava', () async {
    await add(const OrderListRequested(filter: 'ana', criteria: _criteria));
    await add(const OrderListRequested(page: 3));
    expect(list().request.page, 3);
    await add(OrderSortRequested(_saved.reversed));
    expect(asked.last,
        ListRequest(filter: 'ana', pageSize: 20, criteria: _criteria, sort: _saved.reversed));
    expect(prefs.values['list_sort.orders'], _saved.reversed.toText());

    // a visita seguinte
    await bloc.close();
    bloc = build();
    await add(const OrderListRequested(status: 'A', filter: ''));
    expect(asked.last, ListRequest(sort: _saved.reversed));
  });

  test('voltar à ordem padrão grava vazio, e a visita seguinte abre na padrão', () async {
    await add(const OrderListRequested(status: 'A', filter: ''));
    await add(const OrderSortRequested(null));
    expect(asked.last.sort, isNull);
    expect(prefs.values['list_sort.orders'], '');
    await bloc.close();
    bloc = build();
    await add(const OrderListRequested(status: 'A', filter: ''));
    expect(asked.last.sort, isNull);
  });

  test('voltar à lista mantém a ordem, a página, o filtro e os critérios', () async {
    await add(const OrderListRequested(filter: 'ana', criteria: _criteria));
    await add(const OrderListRequested(page: 3));
    await add(const OrderBackToListPressed());
    expect(
        asked.last,
        const ListRequest(
            filter: 'ana', page: 3, pageSize: 20, criteria: _criteria, sort: _saved));
  });

  test('carregando, o estado já traz a ordem pedida e as opções', () async {
    await add(const OrderListRequested(status: 'A', filter: ''));
    final states = <OrderState>[];
    final sub = bloc.stream.listen(states.add);
    await add(OrderSortRequested(_saved.reversed));
    await sub.cancel();
    final loading = states.first as OrderListState;
    expect(loading.loading, isTrue);
    expect(loading.request.sort, _saved.reversed);
    expect(loading.sortOptions, _options);
  });

  test('duas trocas rápidas com as respostas invertidas: vale a última', () async {
    await add(const OrderListRequested(status: 'A', filter: ''));
    gates = {2: Completer<void>(), 3: Completer<void>()};
    await add(OrderSortRequested(_saved.reversed));
    await add(const OrderSortRequested(_saved));
    gates![3]!.complete();
    await pumpEventQueue();
    gates![2]!.complete();
    await pumpEventQueue();
    expect(list().request.sort, _saved);
    expect(list().loading, isFalse);
  });

  test('abrir um registro invalida a carga da lista que ainda não voltou', () async {
    await add(const OrderListRequested(status: 'A', filter: ''));
    final opening = Completer<void>();
    gates = {2: Completer<void>()};
    await add(OrderSortRequested(_saved.reversed));
    when(() => repo.getById(any())).thenAnswer((_) async {
      await opening.future;
      return const Left(Failure(message: 'fora do ar'));
    });
    bloc.add(const OrderViewRequested(7));
    await pumpEventQueue();
    gates![2]!.complete();
    await pumpEventQueue();
    expect(list().loading, isTrue, reason: 'a lista velha não passa por cima do registro');
    opening.complete();
    await pumpEventQueue();
  });

  test('trocar de aba volta à página 1 e mantém a ordem, o filtro e os critérios', () async {
    await add(const OrderListRequested(status: 'A', filter: 'ana', criteria: _criteria));
    await add(const OrderListRequested(page: 3));
    await add(const OrderListRequested(status: 'F'));
    expect(statuses.last, 'F');
    expect(asked.last,
        const ListRequest(filter: 'ana', pageSize: 20, criteria: _criteria, sort: _saved));
  });

  test('trocar de aba durante a leitura da preferência: a tela já fica na aba nova', () async {
    final gate = prefs.readGate = Completer<void>();
    await add(const OrderListRequested(status: 'A', filter: ''));
    await add(const OrderListRequested(status: 'F'));
    expect(list().status, 'F');
    expect(list().loading, isTrue);
    gate.complete();
    await pumpEventQueue();
    expect(statuses, ['F']);
    expect(asked.single.sort, _saved);
  });

  test('a API recusou a ordem gravada: a tela mostra a padrão e não apaga a escolha', () async {
    when(() => repo.getList(any(), any())).thenAnswer((_) async => const Right(PagedResult(
        items: [], page: 1, pageSize: 20, total: 0, sortOptions: _options)));
    await add(const OrderListRequested(status: 'A', filter: ''));
    expect(list().request.sort, isNull);
    expect(prefs.values['list_sort.orders'], _saved.toText());
  });

  test('o sort chega à URL, no fim', () async {
    final api = _ApiMock();
    when(() => api.get(any())).thenAnswer((_) async => {'data': <dynamic>[]});
    await OrderDatasourceImpl(client: api).getList(
        'A', const ListRequest(sort: _saved));
    verify(() => api.get('/api/orders?status=A&page=1&sort=dtRecord%3Adesc')).called(1);
  });
}
