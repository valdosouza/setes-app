// setes-app:PAG.E2.P7 — quando o registro não abre, a lista volta como estava: linhas, total, página, filtro e ordem. 14 telas pelo MÓDULO REAL
// sobre um ApiClient simulado; Clientes pelo bloc. A linha da lista leva o número do pedido que a trouxe, para reconhecer resposta velha.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' hide Bind;
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/bank_accounts/bank_accounts_module.dart';
import 'package:setes_web/app/modules/bank_accounts/presentation/bloc/bank_account_bloc.dart';
import 'package:setes_web/app/modules/bank_charge_agreements/bank_charge_agreements_module.dart';
import 'package:setes_web/app/modules/bank_charge_agreements/presentation/bloc/bank_charge_agreement_bloc.dart';
import 'package:setes_web/app/modules/carriers/carriers_module.dart';
import 'package:setes_web/app/modules/carriers/presentation/bloc/carrier_bloc.dart';
import 'package:setes_web/app/modules/collaborators/collaborators_module.dart';
import 'package:setes_web/app/modules/collaborators/presentation/bloc/collaborator_bloc.dart';
import 'package:setes_web/app/modules/contracts/contracts_module.dart';
import 'package:setes_web/app/modules/contracts/presentation/bloc/contract_bloc.dart';
import 'package:setes_web/app/modules/customers/domain/entity/object_customer.dart';
import 'package:setes_web/app/modules/customers/domain/repository/customer_repository.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_delete.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_get.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_getlist.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_post.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_put.dart';
import 'package:setes_web/app/modules/customers/presentation/bloc/customer_bloc.dart';
import 'package:setes_web/app/modules/institutions/institutions_module.dart';
import 'package:setes_web/app/modules/institutions/presentation/bloc/institution_bloc.dart';
import 'package:setes_web/app/modules/merchandise/merchandise_module.dart';
import 'package:setes_web/app/modules/merchandise/presentation/bloc/merchandise_bloc.dart';
import 'package:setes_web/app/modules/price_lists/presentation/bloc/price_list_bloc.dart';
import 'package:setes_web/app/modules/price_lists/price_lists_module.dart';
import 'package:setes_web/app/modules/providers/presentation/bloc/provider_bloc.dart';
import 'package:setes_web/app/modules/providers/providers_module.dart';
import 'package:setes_web/app/modules/salesmen/presentation/bloc/salesman_bloc.dart';
import 'package:setes_web/app/modules/salesmen/salesmen_module.dart';
import 'package:setes_web/app/modules/service_tax_rules/presentation/bloc/service_tax_rule_bloc.dart';
import 'package:setes_web/app/modules/service_tax_rules/service_tax_rules_module.dart';
import 'package:setes_web/app/modules/services/presentation/bloc/service_bloc.dart';
import 'package:setes_web/app/modules/services/services_module.dart';
import 'package:setes_web/app/modules/settlement_rules/presentation/bloc/settlement_rule_bloc.dart';
import 'package:setes_web/app/modules/settlement_rules/settlement_rules_module.dart';
import 'package:setes_web/app/modules/tax_rules/domain/entity/tax_rule_list_item.dart';
import 'package:setes_web/app/modules/tax_rules/presentation/bloc/tax_rule_bloc.dart';
import 'package:setes_web/app/modules/tax_rules/tax_rules_module.dart';
import 'package:setes_web/app/shared/register/register_search_page.dart';
import 'package:setes_web/app/shared/users/datasource/user_datasource.dart';
import 'package:setes_web/app/shared/users/user_admission.dart';

import 'support/memory_preferences.dart';

class _ApiMock extends Mock implements ApiClient {}

class _AuthApiMock extends Mock implements AuthApiClient {}

class _UserDatasourceMock extends Mock implements UserDatasource {}

class _UserAdmissionMock extends Mock implements UserAdmission {}

class _CustomerRepoMock extends Mock implements CustomerRepository {}

typedef _AnyBloc = Bloc<dynamic, dynamic>;

/// Uma tela: o módulo, o bloc dela e como pedir o registro 7.
class _Screen {
  const _Screen(this.list, this.module, this.bloc, this.edit);

  /// Chave da lista — a mesma da rota `/api/<list>` e da preferência.
  final String list;
  final Module Function() module;
  final _AnyBloc Function() bloc;
  final Object edit;
}

final _screens = [
  _Screen('bank-accounts', BankAccountsModule.new, Modular.get<BankAccountBloc>, const BankAccountEditPressed(7)),
  _Screen('bank-charge-agreements', BankChargeAgreementsModule.new, Modular.get<BankChargeAgreementBloc>,
      const BankChargeAgreementEditPressed(7)),
  _Screen('carriers', CarriersModule.new, Modular.get<CarrierBloc>, const CarrierEditPressed(7)),
  _Screen('collaborators', CollaboratorsModule.new, Modular.get<CollaboratorBloc>, const CollaboratorEditPressed(7)),
  _Screen('contracts', ContractsModule.new, Modular.get<ContractBloc>, const ContractEditPressed(7)),
  _Screen('institutions', InstitutionsModule.new, Modular.get<InstitutionBloc>, const InstitutionEditPressed(7)),
  _Screen('merchandise', MerchandiseModule.new, Modular.get<MerchandiseBloc>, const MerchandiseEditPressed(7)),
  _Screen('price-lists', PriceListsModule.new, Modular.get<PriceListBloc>, const PriceListEditPressed(7)),
  _Screen('providers', ProvidersModule.new, Modular.get<ProviderBloc>, const ProviderEditPressed(7)),
  _Screen('salesmen', SalesmenModule.new, Modular.get<SalesmanBloc>, const SalesmanEditPressed(7)),
  _Screen('service-tax-rules', ServiceTaxRulesModule.new, Modular.get<ServiceTaxRuleBloc>,
      const ServiceTaxRuleEditPressed(7)),
  _Screen('services', ServicesModule.new, Modular.get<ServiceBloc>, const ServiceEditPressed(7)),
  _Screen('settlement-rules', SettlementRulesModule.new, Modular.get<SettlementRuleBloc>,
      const SettlementRuleEditPressed(7)),
  _Screen('tax-rules', TaxRulesModule.new, Modular.get<TaxRuleBloc>, const TaxRuleEditPressed(TaxRuleListItem(id: 7))),
];

_Screen _screen(String list) => _screens.firstWhere((s) => s.list == list);

/// O módulo da tela com o que o AppModule lhe daria.
class _Host extends Module {
  _Host(this.target, this.api, this.prefs);
  final Module target;
  final ApiClient api;
  final MemoryPreferences prefs;

  @override
  List<Bind> get binds => [
        Bind.instance<ApiClient>(api),
        Bind.instance<AuthApiClient>(_AuthApiMock()),
        Bind.instance<UserDatasource>(_UserDatasourceMock()),
        Bind.instance<UserAdmission>(_UserAdmissionMock()),
        Bind.instance<ListSortPreference>(prefs.listSort()),
        ...target.binds,
      ];
}

const _saved = ListSort(key: 'code', direction: SortDirection.desc);
const _chosen = ListSort(key: 'description', direction: SortDirection.asc);

late List<String> _asked;

/// Quando presente, a resposta do n-ésimo pedido da lista espera a vez dela.
late Map<int, Completer<void>> _gates;

/// Quando presente, a leitura do registro (ou das opções dos campos) espera por ele.
Completer<void>? _recordGate;
Completer<void>? _catalogsGate;

/// O registro abre (para estar num formulário antes de a abertura seguinte falhar).
late bool _recordOpens;
late bool _catalogsFail;

ApiClient _api(String list) {
  final api = _ApiMock();
  final record = RegExp('^/api/$list/\\d+\$');
  when(() => api.get(any())).thenAnswer((call) async {
    final path = call.positionalArguments[0] as String;
    if (path.endsWith('/search-criteria')) return {'ok': true, 'data': <dynamic>[]};
    if (path == '/api/tax-rules/catalogs') {
      await _catalogsGate?.future;
      if (_catalogsFail) throw const NetworkFailure();
      return {'ok': true, 'data': <String, dynamic>{}};
    }
    if (record.hasMatch(path)) {
      if (_recordOpens) return {'ok': true, 'data': {'id': 7, 'nickTrade': 'Ana'}};
      await _recordGate?.future;
      throw const NetworkFailure();
    }
    if (!path.startsWith('/api/$list?')) throw const NetworkFailure();
    _asked.add(path);
    final n = _asked.length;
    await _gates[n]?.future;
    final query = Uri.parse(path).queryParameters;
    return {
      'ok': true,
      'data': [
        {'id': 100 + n, 'description': 'Arruela', 'name': 'Ana'},
      ],
      'page': int.parse(query['page']!),
      'pageSize': int.parse(query['pageSize'] ?? '20'),
      'total': 100,
      'sort': query['sort'],
      'sortOptions': [
        for (final key in ['code', 'description']) {'key': key, 'labelKey': 'sort.$list.$key', 'initialDirection': 'asc'},
      ],
    };
  });
  return api;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// As falhas avisadas pelo bloc da tela aberta.
late List<Object?> _failures;

Future<_AnyBloc> _open(WidgetTester tester, _Screen screen, {String query = ''}) async {
  tester.view.physicalSize = const Size(1600, 1200);
  tester.view.devicePixelRatio = 1;
  final target = screen.module();
  Modular.init(_Host(target, _api(screen.list), MemoryPreferences({'list_sort.${screen.list}': _saved.toText()})));
  addTearDown(() {
    Modular.destroy();
    tester.view.reset();
  });
  final bloc = screen.bloc();
  final failures = bloc.stream.where((s) => '${s.runtimeType}'.endsWith('ActionFailure')).listen(_failures.add);
  addTearDown(failures.cancel);
  final route = target.routes.whereType<ChildRoute>().first;
  await tester.pumpWidget(MaterialApp(
    home: Builder(builder: (context) => route.child!(context, Modular.args.copyWith(uri: Uri.parse('/$query')))),
  ));
  await _settle(tester);
  return bloc;
}

Finder get _listPage => find.byWidgetPredicate((w) => w is RegisterSearchPage);
RegisterSearchPage<dynamic> _page(WidgetTester tester) => tester.widget(_listPage) as RegisterSearchPage<dynamic>;

/// A lista à vista é a do [n]-ésimo pedido, inteira, na tela e no bloc.
void _expectList(WidgetTester tester, _AnyBloc bloc, int n,
    {int page = 1, String filter = '', ListSort sort = _saved}) {
  final shown = _page(tester);
  expect([for (final i in shown.items) (i as dynamic).id], [100 + n], reason: 'as linhas do pedido $n');
  expect(shown.total, 100);
  expect(shown.page, page);
  expect(shown.filter, filter);
  expect(shown.sort, sort);
  expect(shown.loading, isFalse);
  expect('${bloc.state.runtimeType}', endsWith('ListState'), reason: 'o bloc não fica parado na falha');
  expect([for (final i in (bloc.state as dynamic).items as List) (i as dynamic).id], [100 + n]);
}

/// Filtro, ordem e página 2: três pedidos depois do da abertura.
Future<void> _browse(WidgetTester tester) async {
  _page(tester).onFilterChanged('ana');
  await _settle(tester);
  _page(tester).onSortChanged!(_chosen);
  await _settle(tester);
  _page(tester).onPageChanged!(2);
  await _settle(tester);
  expect(_asked, hasLength(4));
}

/// [press] falha na página 2, com filtro e ordem: a lista fica igual, sem pedido novo.
Future<void> _failsOnLoadedList(WidgetTester tester, _Screen screen, void Function(_AnyBloc) press) async {
  final bloc = await _open(tester, screen);
  await _browse(tester);
  press(bloc);
  await _settle(tester);
  _expectList(tester, bloc, 4, page: 2, filter: 'ana', sort: _chosen);
  expect(_asked, hasLength(4), reason: 'nada é pedido de novo');
  expect(_failures, hasLength(1));
}

/// [event] falha com a lista ainda carregando: ela é pedida de novo, e a resposta velha não conta.
Future<void> _failsOnLoadingList(WidgetTester tester, _Screen screen, Object event) async {
  _gates = {2: Completer<void>()};
  final bloc = await _open(tester, screen);
  _page(tester).onSortChanged!(_chosen);
  await _settle(tester);
  expect(_asked, hasLength(2));
  bloc.add(event);
  await _settle(tester);
  expect(_asked, hasLength(3));
  expect(_asked[2], _asked[1]);
  _expectList(tester, bloc, 3, sort: _chosen);
  _gates[2]!.complete();
  await _settle(tester);
  _expectList(tester, bloc, 3, sort: _chosen);
  expect(_failures, hasLength(1));
}

/// A lista é pedida de novo durante a leitura, e a falha chega depois.
Future<void> _failsLate(WidgetTester tester, _Screen screen, Object event, Completer<void> gate) async {
  final bloc = await _open(tester, screen);
  final page = _page(tester);
  bloc.add(event);
  await _settle(tester);
  page.onFilterChanged('bia');
  await _settle(tester);
  _expectList(tester, bloc, 2, filter: 'bia');
  expect(_failures, isEmpty);
  gate.complete();
  await _settle(tester);
  _expectList(tester, bloc, 2, filter: 'bia');
  expect(_asked, hasLength(2));
  expect(_failures, hasLength(1));
}

void main() {
  final pt = jsonDecode(File('assets/translations/pt.json').readAsStringSync()) as Map<String, dynamic>;

  setUpAll(() => registerFallbackValue(const ListRequest()));

  setUp(() {
    Localization.load(const Locale('pt'), translations: Translations(pt));
    _asked = [];
    _gates = {};
    _failures = [];
    _recordGate = null;
    _catalogsGate = null;
    _recordOpens = false;
    _catalogsFail = false;
  });

  test('as 14 telas pelo módulo, cada uma com a sua chave', () {
    expect({for (final s in _screens) s.list}, hasLength(14));
    expect({for (final s in _screens) s.list}.difference(ListSortKeys.values.toSet()), isEmpty);
  });

  for (final screen in _screens) {
    group(screen.list, () {
      testWidgets('(a) não abriu: a lista fica como estava', (tester) async {
        await _failsOnLoadedList(tester, screen, (_) {
          final page = _page(tester) as dynamic;
          page.onView(page.items.first);
        });
      });

      testWidgets('(b) não abriu com a lista ainda carregando: ela é pedida de novo',
          (tester) => _failsOnLoadingList(tester, screen, screen.edit));

      testWidgets('(c) a falha atrasada não troca a lista pedida depois',
          (tester) => _failsLate(tester, screen, screen.edit, _recordGate = Completer<void>()));
    });
  }

  for (final list in ['carriers', 'collaborators', 'providers', 'salesmen']) {
    testWidgets('$list: (d2) o cadastro existente, pedido do formulário, não abriu: a lista é pedida', (tester) async {
      final screen = _screen(list);
      final bloc = await _open(tester, screen);
      _recordOpens = true;
      bloc.add(screen.edit);
      await _settle(tester);
      expect(_listPage, findsNothing);
      _recordOpens = false;
      bloc.add(screen.edit);
      await _settle(tester);
      expect(_asked, hasLength(2));
      _expectList(tester, bloc, 2);
      expect(_failures, hasLength(1));
    });
  }

  testWidgets('merchandise: (d3) aberto por ?id=7, não abriu: a lista é pedida pela primeira vez', (tester) async {
    final bloc = await _open(tester, _screen('merchandise'), query: '?id=7');
    expect(_asked, ['/api/merchandise?page=1&sort=${Uri.encodeComponent(_saved.toText())}']);
    _expectList(tester, bloc, 1);
    expect(_failures, hasLength(1));
  });

  group('tax-rules: (e) as opções dos campos não vieram', () {
    final screen = _screen('tax-rules');
    setUp(() => _catalogsFail = true);

    testWidgets('ao abrir', (tester) => _failsOnLoadedList(tester, screen, (bloc) => bloc.add(screen.edit)));

    testWidgets('ao criar', (tester) => _failsOnLoadedList(tester, screen, (_) => _page(tester).onNew!()));

    testWidgets('ao criar, com a lista ainda carregando',
        (tester) => _failsOnLoadingList(tester, screen, const TaxRuleNewPressed(productId: 7)));

    for (final (name, event) in [('abrir', screen.edit), ('criar', const TaxRuleNewPressed())]) {
      testWidgets('ao $name, depois de a lista ser pedida de novo',
          (tester) => _failsLate(tester, screen, event, _catalogsGate = Completer<void>()));
    }
  });

  group('customers', () {
    late _CustomerRepoMock repo;
    late MemoryPreferences prefs;
    late CustomerBloc bloc;
    late List<ListRequest> asked;

    setUp(() {
      asked = [];
      repo = _CustomerRepoMock();
      when(() => repo.getList(any())).thenAnswer((call) async {
        final request = call.positionalArguments[0] as ListRequest;
        asked.add(request);
        final n = asked.length;
        await _gates[n]?.future;
        return Right(PagedResult(
          items: [CustomerListItem(id: 100 + n)],
          page: request.page,
          pageSize: 20,
          total: 100,
          sort: request.sort,
        ));
      });
      when(() => repo.get(7)).thenAnswer((_) async {
        await _recordGate?.future;
        return const Left(NetworkFailure());
      });
      prefs = MemoryPreferences({'list_sort.customers': _saved.toText()});
      bloc = CustomerBloc(
        getlist: CustomerGetlist(repository: repo),
        get: CustomerGet(repository: repo),
        post: CustomerPost(repository: repo),
        put: CustomerPut(repository: repo),
        delete: CustomerDelete(repository: repo),
        sortPreference: prefs.listSort(),
      );
      addTearDown(bloc.close);
      bloc.stream.where((s) => s is CustomerActionFailure).listen(_failures.add);
    });

    Future<void> send(CustomerEvent event) async {
      bloc.add(event);
      await pumpEventQueue();
    }

    void expectList(int n, {int page = 1, String filter = '', ListSort sort = _saved}) {
      final state = bloc.state;
      expect(state, isA<CustomerListState>());
      state as CustomerListState;
      expect([for (final i in state.items) i.id], [100 + n]);
      expect(state.total, 100);
      expect(state.loading, isFalse);
      expect((state.request.page, state.request.filter, state.request.sort), (page, filter, sort));
    }

    test('(a) não abriu: a lista fica como estava', () async {
      await send(const CustomerListRequested('ana'));
      await send(const CustomerSortRequested(_chosen));
      await send(const CustomerListRequested('ana', page: 2));
      await send(const CustomerEditPressed(7));
      expectList(3, page: 2, filter: 'ana', sort: _chosen);
      expect(asked, hasLength(3));
      expect(_failures, hasLength(1));
    });

    test('(b) não abriu com a lista ainda carregando: ela é pedida de novo', () async {
      _gates = {1: Completer<void>()};
      await send(const CustomerListRequested('ana'));
      await send(const CustomerEditPressed(7));
      expect(asked, hasLength(2));
      expectList(2, filter: 'ana');
      _gates[1]!.complete();
      await pumpEventQueue();
      expectList(2, filter: 'ana');
      expect(_failures, hasLength(1));
    });

    test('(c) a falha atrasada não troca a lista pedida depois', () async {
      _recordGate = Completer<void>();
      await send(const CustomerListRequested(''));
      await send(const CustomerEditPressed(7));
      await send(const CustomerListRequested('bia'));
      _recordGate!.complete();
      await pumpEventQueue();
      expectList(2, filter: 'bia');
      expect(asked, hasLength(2));
      expect(_failures, hasLength(1));
    });

    test('(d) não abriu antes de a ordem gravada chegar: a lista sai nela, uma vez só', () async {
      final gate = prefs.readGate = Completer<void>();
      await send(const CustomerListRequested('', page: 3));
      await send(const CustomerEditPressed(7));
      expect(asked, isEmpty);
      gate.complete();
      await pumpEventQueue();
      expect(asked, hasLength(1));
      expectList(1, page: 3);
    });

    test('(d) a falha atrasada não cobre o formulário novo, que segue aceitando mudança', () async {
      _recordGate = Completer<void>();
      await send(const CustomerListRequested(''));
      await send(const CustomerEditPressed(7));
      await send(const CustomerNewPressed());
      _recordGate!.complete();
      await pumpEventQueue();
      expect(_failures, hasLength(1));
      const draft = ObjectCustomer(nickTrade: 'Ana');
      await send(const CustomerDraftChanged(draft));
      expect(bloc.state, const CustomerFormState(draft: draft, creating: true));
    });

    test('(d2) o cadastro existente, pedido do formulário, não abriu: a lista é pedida', () async {
      await send(const CustomerListRequested('ana'));
      await send(const CustomerNewPressed());
      await send(const CustomerEditPressed(7));
      expect(asked, hasLength(2));
      expectList(2, filter: 'ana');
      expect(_failures, hasLength(1));
    });
  });
}
