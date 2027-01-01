import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/city_entity.dart';
import '../repository/city_repository.dart';

/// Lista as Cidades (filtro por nome), uma PÁGINA por vez (paginação D3).
class CityGetlist {
  const CityGetlist({required this.repository});

  final CityRepository repository;

  Future<Either<Failure, PagedResult<CityEntity>>> call(
          ListRequest request) =>
      repository.getList(request);
}
