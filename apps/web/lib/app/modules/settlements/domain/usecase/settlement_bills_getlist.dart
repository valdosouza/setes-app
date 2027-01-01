import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/settlement_entity.dart';
import '../repository/settlement_repository.dart';

/// Página da carteira de títulos por [status] 'open'|'settled' e [kind]
/// (recortes desta tela) e pelo pedido da lista.
class SettlementBillsGetlist {
  const SettlementBillsGetlist({required this.repository});

  final SettlementRepository repository;

  Future<Either<Failure, PagedResult<SettlementBill>>> call(
          String status, String kind, ListRequest request) =>
      repository.bills(status, kind, request);
}
