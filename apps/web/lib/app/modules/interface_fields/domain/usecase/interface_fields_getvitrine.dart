import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../../../../shared/interface_vitrine/interface_vitrine_entity.dart';
import '../repository/interface_fields_repository.dart';

/// Vitrine de interfaces do painel de campos, uma PÁGINA por vez
/// (paginação D3).
class InterfaceFieldsGetvitrine {
  const InterfaceFieldsGetvitrine({required this.repository});

  final InterfaceFieldsRepository repository;

  Future<Either<Failure, PagedResult<InterfaceVitrineEntity>>> call(
          ListRequest request) =>
      repository.vitrine(request);
}
