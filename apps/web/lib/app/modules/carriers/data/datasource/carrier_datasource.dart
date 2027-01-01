import 'package:core/core.dart';

import '../../domain/entity/object_carrier.dart';

/// Datasource remoto de Transportadora: /api/carriers na setes-api (módulo
/// gêmeo — cadastro do cliente; escopo por institution vem do JWT). POST
/// devolve { id, reused } — reused=true quando a API reaproveitou uma
/// entity existente pelo CPF/CNPJ (decisões 1 e 9 da Fase 3).
abstract class CarrierDatasource {
  /// Página da lista (paginação D3): filtro, página, tamanho, critérios e
  /// ordem vão no [ListRequest] (`SETES-APP#55`).
  Future<PagedResult<CarrierListItem>> getList(ListRequest request);

  /// Objeto COMPLETO (entity + fiscal + 3 listas + carrier + tax).
  Future<ObjectCarrier> get(int id);
  Future<CarrierPostResult> post(ObjectCarrier carrier);
  Future<void> put(ObjectCarrier carrier);
  Future<void> delete(int id);
}

class CarrierDatasourceImpl implements CarrierDatasource {
  const CarrierDatasourceImpl({required this.client});

  final ApiClient client;

  @override
  Future<PagedResult<CarrierListItem>> getList(ListRequest request) async {
    final json = await client
        .get('/api/carriers?${request.toQueryParams().join('&')}');
    return PagedResult.fromJson(json, CarrierListItem.fromJson);
  }

  @override
  Future<ObjectCarrier> get(int id) async {
    final json = await client.get('/api/carriers/$id');
    return ObjectCarrier.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<CarrierPostResult> post(ObjectCarrier carrier) async {
    final json = await client.post('/api/carriers', carrier.toJson());
    final data = json['data'] as Map<String, dynamic>? ?? const {};
    return CarrierPostResult(
      id:     (data['id'] as num).toInt(),
      reused: data['reused'] as bool? ?? false,
    );
  }

  @override
  Future<void> put(ObjectCarrier carrier) async {
    await client.put('/api/carriers/${carrier.id}', carrier.toJson());
  }

  @override
  Future<void> delete(int id) async {
    await client.delete('/api/carriers/$id');
  }
}
