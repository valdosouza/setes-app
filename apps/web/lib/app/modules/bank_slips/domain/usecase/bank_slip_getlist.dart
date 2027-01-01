import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/bank_slip_entity.dart';
import '../repository/bank_slip_repository.dart';

/// Página da lista de boletos por [status] derivado e [pendingOnly] (só
/// boletos com voz do banco de efeito recusado — D-I28), recortes desta tela,
/// e pelo pedido da lista.
class BankSlipGetlist {
  const BankSlipGetlist({required this.repository});

  final BankSlipRepository repository;

  Future<Either<Failure, PagedResult<BankSlipListRow>>> call(
          String status, ListRequest request,
      {bool pendingOnly = false}) =>
      repository.getList(status, request, pendingOnly: pendingOnly);
}
