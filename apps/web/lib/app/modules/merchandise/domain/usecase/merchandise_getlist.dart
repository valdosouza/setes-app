import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../entity/merchandise_entity.dart';
import '../repository/merchandise_repository.dart';

/// Lista os Produtos da institution (filtro REMOTO), uma PÁGINA por vez.
class MerchandiseGetlist {
  const MerchandiseGetlist({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, PagedResult<MerchandiseListItem>>> call(String filter,
          {int page = 1,
          int? pageSize,
          SearchCriteriaValues criteria = SearchCriteriaValues.empty}) =>
      repository.getList(filter,
          page: page, pageSize: pageSize, criteria: criteria);
}
