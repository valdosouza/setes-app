import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../entity/terminal_entity.dart';

/// Contrato do repositório de Terminal (decisão 12: `Either<Failure, T>` via dartz).
abstract class TerminalRepository {
  Future<Either<Failure, PagedResult<TerminalEntity>>> getList(String filter,
      {int page, int? pageSize, SearchCriteriaValues criteria});
  Future<Either<Failure, int>> post(TerminalEntity terminal);
  Future<Either<Failure, Unit>> put(TerminalEntity terminal);
  Future<Either<Failure, Unit>> delete(int id);
}
