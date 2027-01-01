import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/privilege_entity.dart';
import '../repository/privilege_repository.dart';

/// Lista os Privilégios (filtro por descrição), uma PÁGINA por vez
/// (paginação D3).
class PrivilegeGetlist {
  const PrivilegeGetlist({required this.repository});

  final PrivilegeRepository repository;

  Future<Either<Failure, PagedResult<PrivilegeEntity>>> call(
          ListRequest request) =>
      repository.getList(request);
}
