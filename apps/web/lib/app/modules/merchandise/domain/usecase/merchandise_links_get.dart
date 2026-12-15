import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/merchandise_entity.dart';
import '../repository/merchandise_repository.dart';

/// Contagens do painel de vínculos da ficha (D-PR25 §10.5 item 4; PROD.E2.P4).
class MerchandiseLinksGet {
  const MerchandiseLinksGet({required this.repository});

  final MerchandiseRepository repository;

  Future<Either<Failure, MerchandiseLinks>> call(int id) =>
      repository.getLinks(id);
}
