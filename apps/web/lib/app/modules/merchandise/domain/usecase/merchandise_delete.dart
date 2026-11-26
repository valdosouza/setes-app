import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../repository/merchandise_repository.dart';

/// Soft delete (D-PR11).
class MerchandiseDelete {
  const MerchandiseDelete({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, Unit>> call(int id) => repository.delete(id);
}
