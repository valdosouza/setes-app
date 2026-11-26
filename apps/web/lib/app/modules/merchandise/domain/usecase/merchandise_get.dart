import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/merchandise_entity.dart';
import '../repository/merchandise_repository.dart';

/// Carrega a ficha COMPLETA (GET /:id) para edição.
class MerchandiseGet {
  const MerchandiseGet({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, MerchandiseFull>> call(int id) => repository.getById(id);
}
