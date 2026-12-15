import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/merchandise_entity.dart';
import '../../domain/entity/trade_unit_entity.dart';
import '../../domain/repository/merchandise_repository.dart';
import '../datasource/merchandise_datasource.dart';

class MerchandiseRepositoryImpl implements MerchandiseRepository {
  const MerchandiseRepositoryImpl({required this.datasource});

  final MerchandiseDatasource datasource;

  Future<Either<Failure, T>> _guard<T>(Future<T> Function() run) async {
    try {
      return Right(await run());
    } on Failure catch (failure) {
      return Left(failure);
    } catch (err) {
      return Left(Failure(message: err.toString()));
    }
  }

  @override
  Future<Either<Failure, PagedResult<MerchandiseListItem>>> getList(
          String filter,
          {int page = 1,
          int? pageSize,
          SearchCriteriaValues criteria = SearchCriteriaValues.empty}) =>
      _guard(() => datasource.getList(filter,
          page: page, pageSize: pageSize, criteria: criteria));

  @override
  Future<Either<Failure, MerchandiseFull>> getById(int id) =>
      _guard(() => datasource.getById(id));

  @override
  Future<Either<Failure, List<MerchandisePrice>>> priceLists() =>
      _guard(datasource.priceLists);

  @override
  Future<Either<Failure, int>> post(MerchandiseInput input) =>
      _guard(() => datasource.post(input));

  @override
  Future<Either<Failure, Unit>> put(int id, MerchandiseInput input) =>
      _guard(() async {
        await datasource.put(id, input);
        return unit;
      });

  @override
  Future<Either<Failure, Unit>> delete(int id) => _guard(() async {
        await datasource.delete(id);
        return unit;
      });

  @override
  Future<Either<Failure, MerchandiseTradeUnits>> getTradeUnits(int id) =>
      _guard(() => datasource.getTradeUnits(id));

  @override
  Future<Either<Failure, Unit>> putTradeUnits(
          int id, MerchandiseTradeUnitsInput input) =>
      _guard(() async {
        await datasource.putTradeUnits(id, input);
        return unit;
      });

  @override
  Future<Either<Failure, MerchandiseLinks>> getLinks(int id) =>
      _guard(() => datasource.getLinks(id));
}
