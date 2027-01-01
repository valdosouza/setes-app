import 'package:core/core.dart';
import 'package:dartz/dartz.dart';

import '../entity/object_provider.dart';
import '../repository/provider_repository.dart';

/// Lista os Fornecedores da institution do usuário, uma PÁGINA por vez
/// (paginação D3).
class ProviderGetlist {
  const ProviderGetlist({required this.repository});

  final ProviderRepository repository;

  Future<Either<Failure, PagedResult<ProviderListItem>>> call(
          ListRequest request) =>
      repository.getList(request);
}
