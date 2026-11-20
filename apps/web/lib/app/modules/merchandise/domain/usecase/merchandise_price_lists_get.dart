import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/merchandise_entity.dart';
import '../repository/merchandise_repository.dart';

/// Tabelas de preço vivas → grade vazia do produto NOVO.
class MerchandisePriceListsGet {
  const MerchandisePriceListsGet({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, List<MerchandisePrice>>> call() => repository.priceLists();
}
