import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/service_order_entity.dart';

/// Contrato do repositório de Ordens de Serviço (Either/dartz) — operações
/// do PROCESSO: lista por status, detalhe, abrir/cancelar OS, itens,
/// rotina mensal e Gerar Faturamento.
abstract class ServiceOrderRepository {
  Future<Either<Failure, PagedResult<ServiceOrderListItem>>> getList(
      String status, ListRequest request);
  Future<Either<Failure, ServiceOrderFull>> getById(int id);
  Future<Either<Failure, int>> open(int customerId);
  Future<Either<Failure, Unit>> cancel(int id);
  Future<Either<Failure, int>> itemPost(
      int orderId, ServiceOrderItemInput input);
  Future<Either<Failure, Unit>> itemPut(
      int orderId, int itemId, ServiceOrderItemInput input);
  Future<Either<Failure, Unit>> itemDelete(int orderId, int itemId);
  Future<Either<Failure, MonthlyRunReport>> monthlyRun(int year, int month);

  Future<Either<Failure, ServiceOrderInvoiceResult>> invoice(
      int orderId, ServiceOrderInvoiceInput input);

  /// LOTE da cobrança mensal (D6/D7) — ordens selecionadas, mesmas condições.
  Future<Either<Failure, BatchInvoiceReport>> batchInvoice(
      List<int> orderIds, ServiceOrderInvoiceInput input);
}
