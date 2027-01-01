import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/check_entity.dart';
import '../repository/check_repository.dart';

/// Página da lista de cheques por [status] derivado (a aba, recorte desta
/// tela) e pelo pedido da lista.
class CheckGetlist {
  const CheckGetlist({required this.repository});

  final CheckRepository repository;

  Future<Either<Failure, PagedResult<CheckListRow>>> call(
          String status, ListRequest request) =>
      repository.getList(status, request);
}
