// setes-app:PAG.E2.P1.T3 e T5 — Clientes: a primeira carga já sai na ordem
// gravada do usuário; trocar volta à página 1 e mantém filtro e critérios;
// voltar do formulário mantém; resposta velha não vence a nova.
import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/customers/data/datasource/customer_datasource.dart';
import 'package:setes_web/app/modules/customers/domain/entity/object_customer.dart';
import 'package:setes_web/app/modules/customers/domain/repository/customer_repository.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_delete.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_get.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_getlist.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_post.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_put.dart';
import 'package:setes_web/app/modules/customers/presentation/bloc/customer_bloc.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';

import 'support/memory_preferences.dart';

class _RepoMock extends Mock implements CustomerRepository {}

class _ApiMock extends Mock implements ApiClient {}

const _saved = ListSort(key: 'nickTrade', direction: SortDirection.asc);
const _criteria = SearchCriteriaValues({'name': 'x'});
const _options = [
  ListSortOption(key: 'nickTrade', labelKey: 'sort.customers.nickTrade', initialDirection: SortDirection.asc),
];

void main() {
  late _RepoMock repo;
  late MemoryPreferences prefs;
  late CustomerBloc bloc;
  late List<ListRequest> asked;

  /// Quando presente, a resposta de cada pedido espera a vez dela.
  Map<int, Completer<void>>? gates;

  CustomerBloc build() => CustomerBloc(
        getlist: CustomerGetlist(repository: repo),
        get: CustomerGet(repository: repo),
        post: CustomerPost(repository: repo),
        put: CustomerPut(repository: repo),
        delete: CustomerDelete(repository: repo),
        sortPreference: prefs.listSort(),
      );

  Future<void> add(CustomerEvent event) async {
    bloc.add(event);
    await pumpEventQueue();
  }

  CustomerListState list() => bloc.state as CustomerListState;

  setUpAll(() => registerFallbackValue(const ListRequest()));

  setUp(() {
    repo = _RepoMock();
    prefs = MemoryPreferences({'list_sort.customers': _saved.toText()});
    asked = [];
    gates = null;
    // a API: devolve a ordem pedida e a página pedida, com 100 registros
    when(() => repo.getList(any())).thenAnswer((call) async {
      final request = call.positionalArguments[0] as ListRequest;
      asked.add(request);
      await gates?[asked.length]?.future;
      return Right(PagedResult(
        items: [CustomerListItem.fromJson(const {'id': 7, 'nickTrade': 'Ana'})],
        page: request.page,
        pageSize: 20,
        total: 100,
        sort: request.sort,
        sortOptions: _options,
      ));
    });
    when(() => repo.get(any())).thenAnswer((_) async => const Left(Failure(message: 'fora do ar')));
    bloc = build();
  });

  tearDown(() => bloc.close());

  test('a primeira carga já sai com a ordem gravada, numa chamada só', () async {
    await add(const CustomerListRequested(''));
    expect(asked, const [ListRequest(sort: _saved)]);
    expect(list().request.sort, _saved);
    expect(list().sortOptions, _options);
  });

  test('preferência fora do ar: carrega na padrão, e trocar funciona sem gravar', () async {
    prefs.fail = true;
    await add(const CustomerListRequested(''));
    expect(asked, const [ListRequest()]);
    await add(CustomerSortRequested(_saved.reversed));
    expect(asked.last.sort, _saved.reversed);
    expect(list().items, hasLength(1));
  });

  test('filtrar durante a leitura da preferência: uma carga só, com filtro e ordem', () async {
    final gate = prefs.readGate = Completer<void>();
    await add(const CustomerListRequested(''));
    await add(const CustomerListRequested('ana', criteria: _criteria));
    expect(asked, isEmpty);
    gate.complete();
    await pumpEventQueue();
    expect(asked, const [ListRequest(filter: 'ana', criteria: _criteria, sort: _saved)]);
    expect(list().loading, isFalse);
  });

  test('trocar a ordem volta à página 1, mantém filtro e critérios, e grava', () async {
    await add(const CustomerListRequested('ana', criteria: _criteria));
    await add(const CustomerListRequested('ana', page: 3));
    expect(list().request.page, 3);
    await add(CustomerSortRequested(_saved.reversed));
    expect(asked.last,
        ListRequest(filter: 'ana', pageSize: 20, criteria: _criteria, sort: _saved.reversed));
    expect(prefs.values['list_sort.customers'], _saved.reversed.toText());

    // a visita seguinte
    await bloc.close();
    bloc = build();
    await add(const CustomerListRequested(''));
    expect(asked.last, ListRequest(sort: _saved.reversed));
  });

  test('voltar à ordem padrão grava vazio, e a visita seguinte abre na padrão', () async {
    await add(const CustomerListRequested(''));
    await add(const CustomerSortRequested(null));
    expect(asked.last.sort, isNull);
    expect(prefs.values['list_sort.customers'], '');
    await bloc.close();
    bloc = build();
    await add(const CustomerListRequested(''));
    expect(asked.last.sort, isNull);
  });

  test('voltar à lista mantém a ordem, a página, o filtro e os critérios', () async {
    await add(const CustomerListRequested('ana', criteria: _criteria));
    await add(const CustomerListRequested('ana', page: 3));
    await add(const CustomerBackToListPressed());
    expect(
        asked.last,
        const ListRequest(
            filter: 'ana', page: 3, pageSize: 20, criteria: _criteria, sort: _saved));
  });

  test('carregando, o estado já traz a ordem pedida e as opções', () async {
    await add(const CustomerListRequested(''));
    final states = <CustomerBlocState>[];
    final sub = bloc.stream.listen(states.add);
    await add(CustomerSortRequested(_saved.reversed));
    await sub.cancel();
    final loading = states.first as CustomerListState;
    expect(loading.loading, isTrue);
    expect(loading.request.sort, _saved.reversed);
    expect(loading.sortOptions, _options);
  });

  test('duas trocas rápidas com as respostas invertidas: vale a última', () async {
    await add(const CustomerListRequested(''));
    gates = {2: Completer<void>(), 3: Completer<void>()};
    await add(CustomerSortRequested(_saved.reversed));
    await add(const CustomerSortRequested(_saved));
    gates![3]!.complete();
    await pumpEventQueue();
    gates![2]!.complete();
    await pumpEventQueue();
    expect(list().request.sort, _saved);
    expect(list().loading, isFalse);
  });

  test('abrir um registro invalida a carga da lista que ainda não voltou', () async {
    await add(const CustomerListRequested(''));
    final opening = Completer<void>();
    gates = {2: Completer<void>()};
    await add(CustomerSortRequested(_saved.reversed));
    when(() => repo.get(any())).thenAnswer((_) async {
      await opening.future;
      return const Left(Failure(message: 'fora do ar'));
    });
    bloc.add(const CustomerEditPressed(7));
    await pumpEventQueue();
    gates![2]!.complete();
    await pumpEventQueue();
    expect(list().loading, isTrue, reason: 'a lista velha não passa por cima do registro');
    opening.complete();
    await pumpEventQueue();
  });

  test('a API recusou a ordem gravada: a tela mostra a padrão e não apaga a escolha', () async {
    when(() => repo.getList(any())).thenAnswer((_) async => const Right(PagedResult(
        items: [], page: 1, pageSize: 20, total: 0, sortOptions: _options)));
    await add(const CustomerListRequested(''));
    expect(list().request.sort, isNull);
    expect(prefs.values['list_sort.customers'], _saved.toText());
  });

  test('o sort chega à URL, no fim', () async {
    final api = _ApiMock();
    when(() => api.get(any())).thenAnswer((_) async => {'data': <dynamic>[]});
    await CustomerDatasourceImpl(client: api)
        .getList(const ListRequest(sort: _saved));
    verify(() => api.get('/api/customers?page=1&sort=nickTrade%3Aasc')).called(1);
  });
}
