// Monta o OrderBloc (12 dependências) com o repositório do módulo e a saga
// comum do cancelamento da nota (`shared/fiscal` — NFE.E1.P2). Os testes
// passam mocks; o que não interessa ao teste recebe um mock vazio (chamá-lo
// falha alto — mocktail sem stub).
import 'package:core/core.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/orders/domain/repository/order_repository.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_billing_invoice.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_billing_validate.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_delete.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_get.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_getlist.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_item_delete.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_item_save.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_negotiation_get.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_negotiation_save.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_post.dart';
import 'package:setes_web/app/modules/orders/domain/usecase/order_return_open.dart';
import 'package:setes_web/app/modules/orders/presentation/bloc/order_bloc.dart';
import 'package:setes_web/app/shared/fiscal/invoice_cancel_saga.dart';

import 'memory_preferences.dart';

class OrderRepoMock extends Mock implements OrderRepository {}

/// A saga FALSA: o teste do bloc diz o que o plano e a saga respondem.
class InvoiceCancelSagaMock extends Mock implements InvoiceCancelSaga {}

OrderBloc buildOrderBloc({
  OrderRepository? repo,
  InvoiceCancelSaga? cancelSaga,
  ListSortPreference? sortPreference,
}) {
  final r = repo ?? OrderRepoMock();
  return OrderBloc(
    getlist: OrderGetlist(repository: r),
    get: OrderGet(repository: r),
    post: OrderPost(repository: r),
    delete: OrderDelete(repository: r),
    itemSave: OrderItemSave(repository: r),
    itemDelete: OrderItemDelete(repository: r),
    billingValidate: OrderBillingValidate(repository: r),
    billingInvoice: OrderBillingInvoiceUsecase(repository: r),
    cancelSaga: cancelSaga ?? InvoiceCancelSagaMock(),
    returnOpen: OrderReturnOpen(repository: r),
    negotiationGet: OrderNegotiationGet(repository: r),
    negotiationSave: OrderNegotiationSave(repository: r),
    sortPreference: sortPreference ?? MemoryPreferences().listSort(),
  );
}
