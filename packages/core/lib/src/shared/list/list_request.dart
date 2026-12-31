import 'package:equatable/equatable.dart';

import '../http/paged_result.dart';
import 'list_sort.dart';
import 'search_criterion.dart';

/// O PEDIDO de uma página de lista (PAG.E2, `SETES-APP#55`) — par do
/// [PagedResult]: um objeto só atravessa bloc → usecase → repository →
/// datasource, e o parâmetro novo da lista entra AQUI, não em cada camada de
/// cada módulo.
///
/// O que muda o conjunto ou a ordem volta à página 1 por construção
/// ([withFilter], [withCriteria], [withSort], [withPageSize]); só [withPage]
/// navega. O recorte próprio de uma tela (ex.: a aba 'A'/'F' de Pedidos) NÃO
/// entra: é argumento da lista daquela tela.
class ListRequest extends Equatable {
  const ListRequest({
    this.filter = '',
    this.page = 1,
    this.pageSize,
    this.criteria = SearchCriteriaValues.empty,
    this.sort,
  });

  /// Filtro rápido.
  final String filter;

  /// 1-based, como na API.
  final int page;

  /// null = a API resolve a config page_size do usuário (D4).
  final int? pageSize;

  /// Pesquisa avançada (D-BA1) — soma em E com o filtro.
  final SearchCriteriaValues criteria;

  /// null = a ordem padrão da lista.
  final ListSort? sort;

  ListRequest withFilter(String filter) => ListRequest(
      filter: filter, pageSize: pageSize, criteria: criteria, sort: sort);

  ListRequest withCriteria(SearchCriteriaValues criteria) => ListRequest(
      filter: filter, pageSize: pageSize, criteria: criteria, sort: sort);

  /// [sort] null volta à ordem padrão.
  ListRequest withSort(ListSort? sort) => ListRequest(
      filter: filter, pageSize: pageSize, criteria: criteria, sort: sort);

  ListRequest withPageSize(int pageSize) => ListRequest(
      filter: filter, pageSize: pageSize, criteria: criteria, sort: sort);

  ListRequest withPage(int page) => ListRequest(
      filter: filter,
      page: page,
      pageSize: pageSize,
      criteria: criteria,
      sort: sort);

  /// A resposta é a fonte da verdade: página, tamanho e ordem APLICADOS.
  ListRequest withApplied(PagedResult<Object?> result) => ListRequest(
      filter: filter,
      page: result.page,
      pageSize: result.pageSize,
      criteria: criteria,
      sort: result.sort);

  /// Fragmentos `nome=valor` da query string, já codificados.
  List<String> toQueryParams() {
    final order = sort;
    return [
      if (filter.isNotEmpty) 'filter=${Uri.encodeComponent(filter)}',
      'page=$page',
      if (pageSize != null) 'pageSize=$pageSize',
      if (!criteria.isEmpty) criteria.toQueryParam(),
      if (order != null) 'sort=${Uri.encodeComponent(order.toText())}',
    ];
  }

  @override
  List<Object?> get props => [filter, page, pageSize, criteria, sort];
}
