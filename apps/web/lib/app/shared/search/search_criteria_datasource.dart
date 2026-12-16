import 'package:core/core.dart';

import 'search_criterion.dart';

/// Item da lista de apoio de um critério `lookup` (resposta `{ id, name }`).
class SearchLookupItem {
  const SearchLookupItem({required this.id, required this.name});

  factory SearchLookupItem.fromJson(Map<String, dynamic> json) =>
      SearchLookupItem(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String? ?? '',
      );

  final int id;
  final String name;
}

/// Datasource da pesquisa avançada (D-BA2), AMARRADO ao `/api` do módulo
/// que o instancia: o módulo do app só fala com o SEU `/api/<modulo>`
/// (ARQUITETURA_MODULOS.md) — por construção, caminho de lookup fora do
/// [basePath] é recusado (a definição vem da API, mas o app não confia
/// cegamente numa URL).
abstract class SearchCriteriaDatasource {
  Future<List<SearchCriterion>> criteria();
  Future<List<SearchLookupItem>> lookup(String path, String filter);
}

abstract class _SearchCriteriaOverHttp implements SearchCriteriaDatasource {
  const _SearchCriteriaOverHttp();

  /// O cliente da API do módulo — cada subclasse pública o TIPA (o setes-api
  /// ou a auth-api; F2B-SOC-08: o compilador nunca entrega o cliente de outra).
  ProductApiClient get client;

  /// Ex.: '/api/customers'.
  String get basePath;

  @override
  Future<List<SearchCriterion>> criteria() async {
    final json = await client.get('$basePath/search-criteria');
    final data = json['data'] as List<dynamic>? ?? const [];
    return data
        .map((e) => SearchCriterion.tryFromJson(e as Map<String, dynamic>))
        .whereType<SearchCriterion>()
        .toList();
  }

  @override
  Future<List<SearchLookupItem>> lookup(String path, String filter) async {
    if (!path.startsWith('$basePath/')) {
      throw ArgumentError('Lookup fora do módulo: $path');
    }
    final query =
        filter.isEmpty ? '' : '?filter=${Uri.encodeComponent(filter)}';
    final json = await client.get('$path$query');
    final data = json['data'] as List<dynamic>? ?? const [];
    return data
        .map((e) => SearchLookupItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

/// A pesquisa avançada de um módulo do setes-api (`/api/<modulo>`).
class SearchCriteriaDatasourceImpl extends _SearchCriteriaOverHttp {
  const SearchCriteriaDatasourceImpl({
    required this.client,
    required this.basePath,
  });

  @override
  final ApiClient client;

  @override
  final String basePath;
}

/// A pesquisa avançada de um módulo da auth-api (`/v1/<modulo>` — usuários,
/// privilégios e interfaces; AUTH.E3.P1). Irmã da [SearchCriteriaDatasourceImpl],
/// com o tipo do cliente da auth-api.
class AuthSearchCriteriaDatasourceImpl extends _SearchCriteriaOverHttp {
  const AuthSearchCriteriaDatasourceImpl({
    required this.client,
    required this.basePath,
  });

  @override
  final AuthApiClient client;

  @override
  final String basePath;
}
