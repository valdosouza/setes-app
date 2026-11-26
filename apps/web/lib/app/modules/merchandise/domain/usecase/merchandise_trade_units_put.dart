import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/trade_unit_entity.dart';
import '../repository/merchandise_repository.dart';

/// Grava a grade inteira + as designações num PUT só (§12.1).
class MerchandiseTradeUnitsPut {
  const MerchandiseTradeUnitsPut({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, Unit>> call(
          int id, MerchandiseTradeUnitsInput input) =>
      repository.putTradeUnits(id, input);
}
