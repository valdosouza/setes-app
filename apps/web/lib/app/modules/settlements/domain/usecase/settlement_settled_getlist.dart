import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/settlement_entity.dart';
import '../repository/settlement_repository.dart';

/// Página das baixas registradas (linha por EVENTO) — aba Baixados — pelo
/// pedido da lista.
class SettlementSettledGetlist {
  const SettlementSettledGetlist({required this.repository});

  final SettlementRepository repository;

  Future<Either<Failure, PagedResult<SettlementSettled>>> call(ListRequest request) =>
      repository.settled(request);
}
