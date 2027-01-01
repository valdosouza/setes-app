// setes-app:PAG.E2.P3.T5 — nas 16 telas do PAG.E2.P1 e do P2, aplicar a ordem gravada conserva a página pedida: a ordem chega depois
// do pedido e não pode devolvê-lo à página 1. As 14 pelo módulo real; Clientes e Pedidos pelo bloc.
import 'dart:async';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart' hide Bind;
import 'package:flutter/material.dart';
import 'package:flutter_modular/flutter_modular.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/bank_accounts/bank_accounts_module.dart';
import 'package:setes_web/app/modules/bank_charge_agreements/bank_charge_agreements_module.dart';
import 'package:setes_web/app/modules/banks/banks_module.dart';
import 'package:setes_web/app/modules/carriers/carriers_module.dart';
import 'package:setes_web/app/modules/collaborators/collaborators_module.dart';
import 'package:setes_web/app/modules/contracts/contracts_module.dart';
import 'package:setes_web/app/modules/customers/domain/repository/customer_repository.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_delete.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_get.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_getlist.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_post.dart';
import 'package:setes_web/app/modules/customers/domain/usecase/customer_put.dart';
import 'package:setes_web/app/modules/customers/presentation/bloc/customer_bloc.dart';
import 'package:setes_web/app/modules/merchandise/merchandise_module.dart';
import 'package:setes_web/app/modules/orders/presentation/bloc/order_bloc.dart';
import 'package:setes_web/app/modules/payment_types/payment_types_module.dart';
import 'package:setes_web/app/modules/price_lists/price_lists_module.dart';
import 'package:setes_web/app/modules/providers/providers_module.dart';
import 'package:setes_web/app/modules/salesmen/salesmen_module.dart';
import 'package:setes_web/app/modules/service_tax_rules/service_tax_rules_module.dart';
import 'package:setes_web/app/modules/settlement_rules/settlement_rules_module.dart';
import 'package:setes_web/app/modules/tax_rules/tax_rules_module.dart';
import 'package:setes_web/app/shared/register/register_search_page.dart';

import 'support/memory_preferences.dart';
import 'support/order_bloc_factory.dart';

class _ApiMock extends Mock implements ApiClient {}

class _CustomerRepoMock extends Mock implements CustomerRepository {}

/// O módulo da tela com o que o AppModule lhe daria.
class _Host extends Module {
  _Host(this.target, this.api, this.prefs);
  final Module target;
  final ApiClient api;
  final MemoryPreferences prefs;

  @override
  List<Bind> get binds => [
        Bind.instance<ApiClient>(api),
        Bind.instance<ListSortPreference>(prefs.listSort()),
        ...target.binds,
      ];
}

final _modules = <String, Module Function()>{
  'bank-accounts': BankAccountsModule.new,
  'bank-charge-agreements': BankChargeAgreementsModule.new,
  'banks': BanksModule.new,
  'carriers': CarriersModule.new,
  'collaborators': CollaboratorsModule.new,
  'contracts': ContractsModule.new,
  'merchandise': MerchandiseModule.new,
  'payment-types': PaymentTypesModule.new,
  'price-lists': PriceListsModule.new,
  'providers': ProvidersModule.new,
  'salesmen': SalesmenModule.new,
  'service-tax-rules': ServiceTaxRulesModule.new,
  'settlement-rules': SettlementRulesModule.new,
  'tax-rules': TaxRulesModule.new,
};

const _saved = ListSort(key: 'code', direction: SortDirection.desc);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

void main() {
  setUpAll(() => registerFallbackValue(const ListRequest()));

  for (final MapEntry(key: list, value: module) in _modules.entries) {
    testWidgets('$list: a página pedida antes de a preferência responder é conservada', (tester) async {
      tester.view.physicalSize = const Size(1600, 1200);
      tester.view.devicePixelRatio = 1;
      final asked = <String>[];
      final api = _ApiMock();
      when(() => api.get(any())).thenAnswer((call) async {
        final path = call.positionalArguments[0] as String;
        if (path.startsWith('/api/$list?')) asked.add(path);
        throw const NetworkFailure();
      });
      final prefs = MemoryPreferences({'list_sort.$list': _saved.toText()});
      final gate = prefs.readGate = Completer<void>();
      final target = module();
      Modular.init(_Host(target, api, prefs));
      addTearDown(() {
        Modular.destroy();
        tester.view.reset();
      });
      final route = target.routes.whereType<ChildRoute>().first;
      await tester.pumpWidget(MaterialApp(
        home: Builder(builder: (context) => route.child!(context, Modular.args.copyWith(uri: Uri.parse('/')))),
      ));
      await _settle(tester);
      final page = tester.widget(find.byWidgetPredicate((w) => w is RegisterSearchPage)) as RegisterSearchPage<dynamic>;
      page.onPageChanged!(3);
      await _settle(tester);
      expect(asked, isEmpty);
      gate.complete();
      await _settle(tester);
      expect(asked, ['/api/$list?page=3&sort=${Uri.encodeComponent(_saved.toText())}']);
    });
  }

  const expected = ListRequest(page: 3, sort: _saved);

  test('customers: a página pedida antes de a preferência responder é conservada', () async {
    final repo = _CustomerRepoMock();
    when(() => repo.getList(any())).thenAnswer((_) async => const Left(NetworkFailure()));
    final prefs = MemoryPreferences({'list_sort.customers': _saved.toText()});
    final gate = prefs.readGate = Completer<void>();
    final bloc = CustomerBloc(
      getlist: CustomerGetlist(repository: repo),
      get: CustomerGet(repository: repo),
      post: CustomerPost(repository: repo),
      put: CustomerPut(repository: repo),
      delete: CustomerDelete(repository: repo),
      sortPreference: prefs.listSort(),
    );
    addTearDown(bloc.close);
    bloc.add(const CustomerListRequested('', page: 3));
    await pumpEventQueue();
    gate.complete();
    await pumpEventQueue();
    expect(verify(() => repo.getList(captureAny())).captured, [expected]);
  });

  test('orders: a página pedida antes de a preferência responder é conservada', () async {
    final repo = OrderRepoMock();
    when(() => repo.getList(any(), any())).thenAnswer((_) async => const Left(NetworkFailure()));
    final prefs = MemoryPreferences({'list_sort.orders': _saved.toText()});
    final gate = prefs.readGate = Completer<void>();
    final bloc = buildOrderBloc(repo: repo, sortPreference: prefs.listSort());
    addTearDown(bloc.close);
    bloc.add(const OrderListRequested(page: 3));
    await pumpEventQueue();
    gate.complete();
    await pumpEventQueue();
    expect(verify(() => repo.getList(any(), captureAny())).captured, [expected]);
  });
}
