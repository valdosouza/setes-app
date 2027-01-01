import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/country_entity.dart';
import '../repository/country_repository.dart';

/// Lista os Países (filtro por nome), uma PÁGINA por vez (paginação D3).
class CountryGetlist {
  const CountryGetlist({required this.repository});

  final CountryRepository repository;

  Future<Either<Failure, PagedResult<CountryEntity>>> call(
          ListRequest request) =>
      repository.getList(request);
}
