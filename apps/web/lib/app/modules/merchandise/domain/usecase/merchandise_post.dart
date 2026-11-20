import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/merchandise_entity.dart';
import '../repository/merchandise_repository.dart';

/// Cria o produto (POST) — devolve o id.
class MerchandisePost {
  const MerchandisePost({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, int>> call(MerchandiseInput input) => repository.post(input);
}
