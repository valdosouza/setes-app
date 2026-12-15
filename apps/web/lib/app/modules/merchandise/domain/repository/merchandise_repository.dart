import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../entity/merchandise_entity.dart';
import '../entity/trade_unit_entity.dart';

/// Contrato do repositório de Produtos (Either/dartz).
abstract class MerchandiseRepository {
  Future<Either<Failure, PagedResult<MerchandiseListItem>>> getList(
      String filter,
      {int page, int? pageSize, SearchCriteriaValues criteria});
  Future<Either<Failure, MerchandiseFull>> getById(int id);

  /// Grade vazia do produto NOVO (tabelas de preço vivas).
  Future<Either<Failure, List<MerchandisePrice>>> priceLists();
  Future<Either<Failure, int>> post(MerchandiseInput input);
  Future<Either<Failure, Unit>> put(int id, MerchandiseInput input);
  Future<Either<Failure, Unit>> delete(int id);

  /// Sub-rota "Unidades e GTIN" (PROD.E2.P3).
  Future<Either<Failure, MerchandiseTradeUnits>> getTradeUnits(int id);
  Future<Either<Failure, Unit>> putTradeUnits(
      int id, MerchandiseTradeUnitsInput input);
  Future<Either<Failure, MerchandiseLinks>> getLinks(int id);
}
