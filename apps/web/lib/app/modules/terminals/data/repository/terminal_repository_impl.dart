import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/terminal_entity.dart';
import '../../domain/repository/terminal_repository.dart';
import '../datasource/terminal_datasource.dart';

class TerminalRepositoryImpl implements TerminalRepository {
  const TerminalRepositoryImpl({required this.datasource});

  final TerminalDatasource datasource;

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
  Future<Either<Failure, PagedResult<TerminalEntity>>> getList(String filter,
          {int page = 1,
          int? pageSize,
          SearchCriteriaValues criteria = SearchCriteriaValues.empty}) =>
      _guard(() => datasource.getList(filter,
          page: page, pageSize: pageSize, criteria: criteria));

  @override
  Future<Either<Failure, int>> post(TerminalEntity terminal) =>
      _guard(() => datasource.post(terminal));

  @override
  Future<Either<Failure, Unit>> put(TerminalEntity terminal) =>
      _guard(() async {
        await datasource.put(terminal);
        return unit;
      });

  @override
  Future<Either<Failure, Unit>> delete(int id) => _guard(() async {
        await datasource.delete(id);
        return unit;
      });
}
