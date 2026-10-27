import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/search/search_criterion.dart';
import '../entity/terminal_entity.dart';
import '../repository/terminal_repository.dart';

/// Lista os terminais do estabelecimento, uma PÁGINA por vez (paginação D3).
class TerminalGetlist {
  const TerminalGetlist({required this.repository});

  final TerminalRepository repository;

  Future<Either<Failure, PagedResult<TerminalEntity>>> call(String filter,
          {int page = 1,
          int? pageSize,
          SearchCriteriaValues criteria = SearchCriteriaValues.empty}) =>
      repository.getList(filter,
          page: page, pageSize: pageSize, criteria: criteria);
}
