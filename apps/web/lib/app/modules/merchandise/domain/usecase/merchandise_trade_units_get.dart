import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/trade_unit_entity.dart';
import '../repository/merchandise_repository.dart';

/// Carrega a grade de níveis + designações (sub-rota "Unidades e GTIN").
class MerchandiseTradeUnitsGet {
  const MerchandiseTradeUnitsGet({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, MerchandiseTradeUnits>> call(int id) =>
      repository.getTradeUnits(id);
}
