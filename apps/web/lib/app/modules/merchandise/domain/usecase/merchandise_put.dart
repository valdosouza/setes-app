import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/merchandise_entity.dart';
import '../repository/merchandise_repository.dart';

/// Atualiza o produto (PUT).
class MerchandisePut {
  const MerchandisePut({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, Unit>> call(int id, MerchandiseInput input) => repository.put(id, input);
}
