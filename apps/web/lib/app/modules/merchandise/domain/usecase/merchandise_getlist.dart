import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/merchandise_entity.dart';
import '../repository/merchandise_repository.dart';

/// Lista os Produtos da institution (filtro REMOTO), uma PÁGINA por vez.
class MerchandiseGetlist {
  const MerchandiseGetlist({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, PagedResult<MerchandiseListItem>>> call(
          ListRequest request) =>
      repository.getList(request);
}
