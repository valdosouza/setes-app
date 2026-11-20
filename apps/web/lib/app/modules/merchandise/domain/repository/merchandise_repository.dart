import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../entity/merchandise_entity.dart';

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
}
