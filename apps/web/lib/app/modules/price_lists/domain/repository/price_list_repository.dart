import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/price_list_entity.dart';

/// Contrato do repositório de Tabelas de Preço (Either/dartz).
abstract class PriceListRepository {
  Future<Either<Failure, PagedResult<PriceListEntity>>> getList(
      ListRequest request);
  Future<Either<Failure, PriceListEntity>> getById(int id);
  Future<Either<Failure, int>> post(PriceListInput input);
  Future<Either<Failure, Unit>> put(int id, PriceListInput input);
  Future<Either<Failure, Unit>> delete(int id);
}
