import 'package:core/core.dart';

import '../../domain/entity/privilege_entity.dart';

/// Datasource remoto de Privilégio: `/v1/privileges` na auth-api, dona do
/// catálogo (AUTH.E3.P1, D-AU1). Acesso exclusivo do Super (`superGuard`).
abstract class PrivilegeDatasource {
  /// Página da lista (paginação D3): filtro, página, tamanho, critérios e
  /// ordem vão no [ListRequest] (`SETES-APP#55`).
  Future<PagedResult<PrivilegeEntity>> getList(ListRequest request);
  Future<int> post(PrivilegeEntity privilege);
  Future<void> put(PrivilegeEntity privilege);
  Future<void> delete(int id);
}

class PrivilegeDatasourceImpl implements PrivilegeDatasource {
  const PrivilegeDatasourceImpl({required this.client});

  final AuthApiClient client;

  @override
  Future<PagedResult<PrivilegeEntity>> getList(ListRequest request) async {
    final json = await client
        .get('/v1/privileges?${request.toQueryParams().join('&')}');
    return PagedResult.fromJson(json, PrivilegeEntity.fromJson);
  }

  /// O id é gerado pelo backend (MAX+1) — o body não envia id.
  @override
  Future<int> post(PrivilegeEntity privilege) async {
    final json = await client.post('/v1/privileges', {
      'description': privilege.description,
    });
    return (json['data']['id'] as num).toInt();
  }

  @override
  Future<void> put(PrivilegeEntity privilege) async {
    await client.put('/v1/privileges/${privilege.id}', {
      'description': privilege.description,
    });
  }

  @override
  Future<void> delete(int id) async {
    await client.delete('/v1/privileges/$id');
  }
}
