import 'package:core/core.dart';

import '../../domain/entity/service_list_entity.dart';

/// Datasource remoto da Lista de Serviços: /api/service-list na setes-api.
/// Acesso exclusivo para role='super' (guard isSuper() no backend).
abstract class ServiceListDatasource {
  /// Página da lista (paginação D3): filtro, página, tamanho, critérios e
  /// ordem vão no [ListRequest] (`SETES-APP#55`).
  Future<PagedResult<ServiceListEntity>> getList(ListRequest request);
  Future<void> post(ServiceListEntity item);
  Future<void> put(ServiceListEntity item);
  Future<void> delete(String id);
}

class ServiceListDatasourceImpl implements ServiceListDatasource {
  const ServiceListDatasourceImpl({required this.client});

  final ApiClient client;

  @override
  Future<PagedResult<ServiceListEntity>> getList(ListRequest request) async {
    final json = await client
        .get('/api/service-list?${request.toQueryParams().join('&')}');
    return PagedResult.fromJson(json, ServiceListEntity.fromJson);
  }

  /// O item é digitado pelo usuário (409 com fields[id] se já existir).
  @override
  Future<void> post(ServiceListEntity item) async {
    await client.post('/api/service-list', item.toCreateJson());
  }

  @override
  Future<void> put(ServiceListEntity item) async {
    await client.put('/api/service-list/${item.id}', item.toJson());
  }

  @override
  Future<void> delete(String id) async {
    await client.delete('/api/service-list/$id');
  }
}
