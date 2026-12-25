import 'package:core/core.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/interface_entity.dart';
import '../../domain/entity/privilege_entity.dart';

/// Datasource remoto de Interface: o REGISTRO (interface × privilégios) na
/// auth-api — `/v1/interfaces` e o catálogo `/v1/privileges` (AUTH.E3.P1,
/// D-AU2). Acesso exclusivo do Super (`superGuard` da auth-api). As
/// configurações da interface ficam no setes-api:
/// [InterfaceConfigCatalogDatasource] (D-F4 — um datasource por API).
abstract class InterfaceDatasource {
  /// Página da lista (paginação D3): [pageSize] null deixa a API resolver a
  /// config page_size do usuário (D4).
  /// [criteria] = pesquisa avançada (D-BA1) — soma em E com [filter].
  Future<PagedResult<InterfaceEntity>> getList(String filter,
      {int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty});
  Future<int> post(InterfaceEntity entity);
  Future<void> put(InterfaceEntity entity);
  Future<void> delete(int id);

  /// Lista de apoio dos checkboxes de privilégios (tb_privilege).
  Future<List<PrivilegeEntity>> getPrivileges();
}

class InterfaceDatasourceImpl implements InterfaceDatasource {
  const InterfaceDatasourceImpl({required this.client});

  final AuthApiClient client;

  Map<String, dynamic> _body(InterfaceEntity entity) => {
        'groupDefault': entity.groupDefault,
        'i18nKey':      entity.i18nKey,
        'description':  entity.description,
        'kind':         entity.kind,
        // a marca "tela só da Setes" (setes-app:AUTH.E4.P1): obrigatória na criação — a tela não salva sem
        // ela (SETES-APP#49); ausente na alteração, a auth-api mantém a que está.
        if (entity.vendorOnly != null) 'vendorOnly': entity.vendorOnly,
        'position':     entity.position,
        'privilegeIds': entity.privilegeIds,
      };

  @override
  Future<PagedResult<InterfaceEntity>> getList(String filter,
      {int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty}) async {
    final params = [
      if (filter.isNotEmpty) 'filter=${Uri.encodeComponent(filter)}',
      'page=$page',
      if (pageSize != null) 'pageSize=$pageSize',
      if (!criteria.isEmpty) criteria.toQueryParam(),
    ];
    final json = await client.get('/v1/interfaces?${params.join('&')}');
    return PagedResult.fromJson(json, InterfaceEntity.fromJson);
  }

  /// O id é gerado pelo backend (MAX+1) — o body não envia id.
  @override
  Future<int> post(InterfaceEntity entity) async {
    final json = await client.post('/v1/interfaces', _body(entity));
    return (json['data']['id'] as num).toInt();
  }

  @override
  Future<void> put(InterfaceEntity entity) async {
    await client.put('/v1/interfaces/${entity.id}', _body(entity));
  }

  @override
  Future<void> delete(int id) async {
    await client.delete('/v1/interfaces/$id');
  }

  @override
  Future<List<PrivilegeEntity>> getPrivileges() async {
    // Lista de apoio NÃO pagina (D6), mas o envelope agora traz pageSize
    // default 25 — pageSize=100 mantém o alcance dos checkboxes.
    final json = await client.get('/v1/privileges?pageSize=100');
    final data = json['data'] as List<dynamic>? ?? [];
    return data
        .map((e) => PrivilegeEntity.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
