import 'package:core/core.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/merchandise_entity.dart';
import '../../domain/entity/trade_unit_entity.dart';

/// Datasource remoto de Produtos (mercadoria): /api/merchandise na
/// setes-api (módulo gêmeo, D-PR3 — escopo por institution vem do JWT; o
/// kind P/M é conferido pela API). O app fala SÓ com /api/merchandise,
/// nunca com o endpoint do módulo vizinho (a grade nova nasce de
/// GET /api/merchandise/price-lists).
abstract class MerchandiseDatasource {
  /// Página da lista (filtro rápido REMOTO: descrição/código contém, GTIN
  /// exato); [pageSize] null deixa a API usar a config page_size; [criteria]
  /// = pesquisa avançada (D-BA1), soma em E com [filter].
  Future<PagedResult<MerchandiseListItem>> getList(String filter,
      {int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty});

  /// Ficha completa (fiscal, unidade-base, designações e grade).
  Future<MerchandiseFull> getById(int id);

  /// Tabelas de preço vivas → grade vazia do produto NOVO.
  Future<List<MerchandisePrice>> priceLists();

  /// Cria — devolve o id.
  Future<int> post(MerchandiseInput input);

  /// Atualiza (grade sincronizada na mesma transação).
  Future<void> put(int id, MerchandiseInput input);

  /// Soft delete (D-PR11).
  Future<void> delete(int id);

  /// Sub-rota "Unidades e GTIN" (§12.1): níveis vivos + designações.
  Future<MerchandiseTradeUnits> getTradeUnits(int id);

  /// Grava a grade INTEIRA + as designações num PUT (uma transação).
  Future<void> putTradeUnits(int id, MerchandiseTradeUnitsInput input);

  /// Contagens do painel de vínculos (D-PR25 §10.5 item 4; PROD.E2.P4).
  Future<MerchandiseLinks> getLinks(int id);
}

class MerchandiseDatasourceImpl implements MerchandiseDatasource {
  const MerchandiseDatasourceImpl({required this.client});

  final ApiClient client;

  @override
  Future<PagedResult<MerchandiseListItem>> getList(String filter,
      {int page = 1,
      int? pageSize,
      SearchCriteriaValues criteria = SearchCriteriaValues.empty}) async {
    final params = [
      if (filter.isNotEmpty) 'filter=${Uri.encodeComponent(filter)}',
      'page=$page',
      if (pageSize != null) 'pageSize=$pageSize',
      if (!criteria.isEmpty) criteria.toQueryParam(),
    ];
    final json = await client.get('/api/merchandise?${params.join('&')}');
    return PagedResult.fromJson(json, MerchandiseListItem.fromJson);
  }

  @override
  Future<MerchandiseFull> getById(int id) async {
    final json = await client.get('/api/merchandise/$id');
    return MerchandiseFull.fromJson(json['data'] as Map<String, dynamic>);
  }

  @override
  Future<List<MerchandisePrice>> priceLists() async {
    final json = await client.get('/api/merchandise/price-lists');
    final data = json['data'] as List<dynamic>? ?? [];
    return data
        .map((e) =>
            MerchandisePrice.fromPriceListJson(e as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<int> post(MerchandiseInput input) async {
    final json = await client.post('/api/merchandise', input.toJson());
    final data = json['data'] as Map<String, dynamic>? ?? const {};
    return jsonInt(data['id']) ?? 0;
  }

  @override
  Future<void> put(int id, MerchandiseInput input) async {
    await client.put('/api/merchandise/$id', input.toJson());
  }

  @override
  Future<void> delete(int id) async {
    await client.delete('/api/merchandise/$id');
  }

  @override
  Future<MerchandiseTradeUnits> getTradeUnits(int id) async {
    final json = await client.get('/api/merchandise/$id/trade-units');
    return MerchandiseTradeUnits.fromJson(
        json['data'] as Map<String, dynamic>? ?? const {});
  }

  @override
  Future<void> putTradeUnits(int id, MerchandiseTradeUnitsInput input) async {
    await client.put('/api/merchandise/$id/trade-units', input.toJson());
  }

  @override
  Future<MerchandiseLinks> getLinks(int id) async {
    final json = await client.get('/api/merchandise/$id/links');
    return MerchandiseLinks.fromJson(
        json['data'] as Map<String, dynamic>? ?? const {});
  }
}
