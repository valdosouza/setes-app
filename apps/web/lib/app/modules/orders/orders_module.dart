import 'package:core/core.dart';
import 'package:flutter_modular/flutter_modular.dart';

import '../../shared/fiscal/fiscal_number_datasource.dart';
import '../../shared/fiscal/invoice_cancel_datasource.dart';
import '../../shared/fiscal/invoice_cancel_saga.dart';
import '../../shared/fiscal/nfe_datasource.dart';
import '../../shared/fiscal/nfse_datasource.dart';
import '../../shared/lookup/datasource/salesman_lookup_datasource.dart';
import '../../shared/search/search_criteria_datasource.dart';
import 'data/datasource/order_datasource.dart';
import 'data/repository/order_repository_impl.dart';
import 'domain/repository/order_repository.dart';
import 'domain/usecase/order_billing_invoice.dart';
import 'domain/usecase/order_billing_validate.dart';
import 'domain/usecase/order_delete.dart';
import 'domain/usecase/order_get.dart';
import 'domain/usecase/order_getlist.dart';
import 'domain/usecase/order_item_delete.dart';
import 'domain/usecase/order_item_save.dart';
import 'domain/usecase/order_negotiation_get.dart';
import 'domain/usecase/order_negotiation_save.dart';
import 'domain/usecase/order_post.dart';
import 'domain/usecase/order_return_open.dart';
import 'presentation/bloc/order_bloc.dart';
import 'presentation/page/order_page.dart';

/// Módulo da interface 'orders' — Pedido de Venda / Conjugado (1 interface
/// = 1 módulo, ARQUITETURA_MODULOS.md). 2ª TELA DE PROCESSO do grupo
/// Vendas: pedido aberto acumulando itens (mercadoria e, por presença,
/// serviço) → NEGOCIAÇÃO (forma + prazo × parcelamento elaborado, em
/// /api/orders/:id/negotiation) → Validar e Faturar chama /api/billing
/// direto (sem módulo billing próprio; cheques por parcela coletados no
/// próprio faturamento — D5). Gêmeo do /api/orders na setes-api. Vendedor
/// reusa o shared/lookup/salesman_lookup_datasource (também usado por
/// customers) apontado para a lista do PRÓPRIO módulo (D-PV2).
/// O cancelamento da nota é a saga comum de `shared/fiscal` (NFE.E1.P2),
/// montada aqui sobre os três datasources globais (setes-api, nfe-api,
/// nfse-api) — o módulo não tem usecase próprio para isso.
class OrdersModule extends Module {
  @override
  List<Bind> get binds => [
        Bind.lazySingleton<OrderDatasource>(
            (i) => OrderDatasourceImpl(client: i.get<ApiClient>())),
        // Pesquisa avançada (D-BA2) — amarrada ao /api do PRÓPRIO módulo
        Bind.lazySingleton<SearchCriteriaDatasource>((i) =>
            SearchCriteriaDatasourceImpl(
                client: i.get<ApiClient>(), basePath: '/api/orders')),
        Bind.lazySingleton<OrderRepository>(
            (i) => OrderRepositoryImpl(datasource: i.get<OrderDatasource>())),
        Bind.lazySingleton<SalesmanLookupDatasource>((i) =>
            SalesmanLookupDatasourceImpl(
                client: i.get<ApiClient>(),
                path: '/api/orders/active-salesman-lookup')),
        Bind.factory<OrderGetlist>(
            (i) => OrderGetlist(repository: i.get<OrderRepository>())),
        Bind.factory<OrderGet>(
            (i) => OrderGet(repository: i.get<OrderRepository>())),
        Bind.factory<OrderPost>(
            (i) => OrderPost(repository: i.get<OrderRepository>())),
        Bind.factory<OrderDelete>(
            (i) => OrderDelete(repository: i.get<OrderRepository>())),
        Bind.factory<OrderItemSave>(
            (i) => OrderItemSave(repository: i.get<OrderRepository>())),
        Bind.factory<OrderItemDelete>(
            (i) => OrderItemDelete(repository: i.get<OrderRepository>())),
        Bind.factory<OrderBillingValidate>((i) =>
            OrderBillingValidate(repository: i.get<OrderRepository>())),
        Bind.factory<OrderBillingInvoiceUsecase>((i) =>
            OrderBillingInvoiceUsecase(repository: i.get<OrderRepository>())),
        Bind.factory<OrderReturnOpen>(
            (i) => OrderReturnOpen(repository: i.get<OrderRepository>())),
        Bind.factory<InvoiceCancelSaga>((i) => InvoiceCancelSaga(
              invoice: i.get<InvoiceCancelDatasource>(),
              nfe:     i.get<NfeDatasource>(),
              nfse:    i.get<NfseDatasource>(),
              // NFE.E1.P7 (D-NE302): o aviso ao ERP depois do cancelar no fisco
              fiscalNumber: i.get<FiscalNumberDatasource>(),
            )),
        Bind.factory<OrderNegotiationGet>(
            (i) => OrderNegotiationGet(repository: i.get<OrderRepository>())),
        Bind.factory<OrderNegotiationSave>(
            (i) => OrderNegotiationSave(repository: i.get<OrderRepository>())),
        Bind.singleton<OrderBloc>((i) => OrderBloc(
              getlist:         i.get<OrderGetlist>(),
              get:             i.get<OrderGet>(),
              post:            i.get<OrderPost>(),
              delete:          i.get<OrderDelete>(),
              itemSave:        i.get<OrderItemSave>(),
              itemDelete:      i.get<OrderItemDelete>(),
              billingValidate: i.get<OrderBillingValidate>(),
              billingInvoice:  i.get<OrderBillingInvoiceUsecase>(),
              returnOpen:      i.get<OrderReturnOpen>(),
              cancelSaga:      i.get<InvoiceCancelSaga>(),
              negotiationGet:  i.get<OrderNegotiationGet>(),
              negotiationSave: i.get<OrderNegotiationSave>(),
              sortPreference:  i.get<ListSortPreference>(),
            )),
      ];

  @override
  List<ModularRoute> get routes => [
        ChildRoute('/', child: (_, args) => OrderPage(
              title: args.data as String? ??
                  trCatalog('orders', 'Orders', prefix: 'menu.interfaces'),
            )),
      ];
}
