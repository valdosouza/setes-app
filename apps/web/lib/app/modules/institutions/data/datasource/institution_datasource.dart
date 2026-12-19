import 'package:core/core.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/object_institution.dart';
import '../../domain/entity/sync_api_key.dart';

/// Datasource remoto de Estabelecimento: /api/institutions na setes-api.
/// Acesso exclusivo para role='super' (guard isSuper() no backend).
///
/// O POST cria a cadeia fiscal em transação única e provisiona o schema do
/// cliente (migrações); o estabelecimento nasce INATIVO. O resto do
/// onboarding — o administrador, as interfaces estruturais e a ativação — o
/// app compõe nas duas APIs, na ordem da D-AU25 (AUTH.E3.P3,
/// InstitutionRepositoryImpl).
abstract class InstitutionDatasource {
  /// Página da lista (paginação D3): [pageSize] null deixa a API resolver a
  /// config page_size do usuário (D4).
  /// [criteria] = pesquisa avançada (D-BA1) — soma em E com [filter].
  Future<PagedResult<InstitutionListItem>> getList(String filter,
      {int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty});

  /// Objeto COMPLETO (entity + fiscal + 3 listas + institution).
  Future<ObjectInstitution> get(int id);
  Future<int> post(ObjectInstitution institution);
  Future<void> put(ObjectInstitution institution);
  Future<void> delete(int id);

  // A licença (aba Interfaces) é da auth-api: InstitutionLicenseDatasource (AUTH.E3.P1).

  /// Chave de sincronização do Sincronizador (aba Estabelecimento) —
  /// null quando ainda não foi gerada.
  Future<SyncApiKey?> getSyncApiKey(int institutionId);

  /// Gera a chave quando não existe (409 se já houver — troca é
  /// intervenção manual no banco, nunca pela tela).
  Future<SyncApiKey> generateSyncApiKey(int institutionId);

  /// Bloqueia ([active] false) ou desbloqueia a MESMA chave (D-PR43/D-PR48):
  /// bloqueada, o ERP Desktop para de enviar — condição da troca D → W
  /// (D-PR73). Devolve a chave no estado que a API gravou.
  Future<SyncApiKey> setSyncApiKeyActive(int institutionId, bool active);
}

class InstitutionDatasourceImpl implements InstitutionDatasource {
  const InstitutionDatasourceImpl({required this.client});

  final ApiClient client;

  @override
  Future<PagedResult<InstitutionListItem>> getList(String filter,
      {int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty}) async {
    final params = [
      if (filter.isNotEmpty) 'filter=${Uri.encodeComponent(filter)}',
      'page=$page',
      if (pageSize != null) 'pageSize=$pageSize',
      if (!criteria.isEmpty) criteria.toQueryParam(),
    ];
    final json = await client.get('/api/institutions?${params.join('&')}');
    return PagedResult.fromJson(json, InstitutionListItem.fromJson);
  }

  @override
  Future<ObjectInstitution> get(int id) async {
    final json = await client.get('/api/institutions/$id');
    return ObjectInstitution.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<int> post(ObjectInstitution institution) async {
    final json = await client.post(
        '/api/institutions', institution.toJson(creating: true));
    return (json['data']['id'] as num).toInt();
  }

  @override
  Future<void> put(ObjectInstitution institution) async {
    await client.put('/api/institutions/${institution.id}',
        institution.toJson(creating: false));
  }

  @override
  Future<void> delete(int id) async {
    await client.delete('/api/institutions/$id');
  }

  @override
  Future<SyncApiKey?> getSyncApiKey(int institutionId) async {
    final json = await client.get('/api/institutions/$institutionId/sync-api-key');
    final data = json['data'];
    if (data == null) return null;
    return SyncApiKey.fromJson(data as Map<String, dynamic>);
  }

  @override
  Future<SyncApiKey> generateSyncApiKey(int institutionId) async {
    final json =
        await client.post('/api/institutions/$institutionId/sync-api-key', {});
    return SyncApiKey.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<SyncApiKey> setSyncApiKeyActive(int institutionId, bool active) async {
    final json = await client.put(
        '/api/institutions/$institutionId/sync-api-key/active',
        {'active': active ? 'S' : 'N'});
    return SyncApiKey.fromJson(json['data'] as Map<String, dynamic>);
  }
}
