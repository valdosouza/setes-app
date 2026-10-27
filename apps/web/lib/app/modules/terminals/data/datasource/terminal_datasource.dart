import 'package:core/core.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/terminal_entity.dart';

/// Datasource remoto de Terminal: /api/terminals na setes-api (módulo fala
/// SÓ com o seu /api — ARQUITETURA_MODULOS.md). Acesso: admin do
/// estabelecimento (adminGuard — D-TM14); o super passa.
abstract class TerminalDatasource {
  /// Página da lista (paginação D3): [pageSize] null deixa a API resolver a
  /// config page_size do usuário (D4). [criteria] = pesquisa avançada (D-BA1).
  Future<PagedResult<TerminalEntity>> getList(String filter,
      {int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty});
  Future<int> post(TerminalEntity terminal);
  Future<void> put(TerminalEntity terminal);
  Future<void> delete(int id);
}

class TerminalDatasourceImpl implements TerminalDatasource {
  const TerminalDatasourceImpl({required this.client});

  final ApiClient client;

  @override
  Future<PagedResult<TerminalEntity>> getList(String filter,
      {int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty}) async {
    final params = [
      if (filter.isNotEmpty) 'filter=${Uri.encodeComponent(filter)}',
      'page=$page',
      if (pageSize != null) 'pageSize=$pageSize',
      if (!criteria.isEmpty) criteria.toQueryParam(),
    ];
    final json = await client.get('/api/terminals?${params.join('&')}');
    return PagedResult.fromJson(json, TerminalEntity.fromJson);
  }

  /// O número é cunhado pelo backend (MAX+1 contando excluídos — A-TM4):
  /// o body não envia id. 409 ancorados: description (repetida), kind
  /// (tipo × origem dos cadastros), active (servidor local nasce ativo).
  @override
  Future<int> post(TerminalEntity terminal) async {
    final json = await client.post('/api/terminals', terminal.toBody());
    return (json['data']['id'] as num).toInt();
  }

  @override
  Future<void> put(TerminalEntity terminal) async {
    await client.put('/api/terminals/${terminal.id}', terminal.toBody());
  }

  @override
  Future<void> delete(int id) async {
    await client.delete('/api/terminals/$id');
  }
}
