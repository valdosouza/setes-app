// setes-app:PAG.E2.P1 (SETES-APP#55): o pedido único da lista e a ordem.
import 'package:core/core.dart';
import 'package:core/search.dart';
import 'package:flutter_test/flutter_test.dart';

const _sort = ListSort(key: 'nickTrade', direction: SortDirection.asc);
const _criteria = SearchCriteriaValues({'name': 'ana'});
const _full = ListRequest(
    filter: 'x', page: 4, pageSize: 50, criteria: _criteria, sort: _sort);

void main() {
  group('ListRequest', () {
    test('o que muda o conjunto ou a ordem volta à página 1 e mantém o resto', () {
      expect(_full.withFilter('y'),
          const ListRequest(filter: 'y', pageSize: 50, criteria: _criteria, sort: _sort));
      expect(_full.withCriteria(SearchCriteriaValues.empty),
          const ListRequest(filter: 'x', pageSize: 50, sort: _sort));
      expect(_full.withPageSize(20),
          const ListRequest(filter: 'x', pageSize: 20, criteria: _criteria, sort: _sort));
      expect(_full.withSort(_sort.reversed),
          ListRequest(filter: 'x', pageSize: 50, criteria: _criteria, sort: _sort.reversed));
      expect(_full.withSort(null),
          const ListRequest(filter: 'x', pageSize: 50, criteria: _criteria));
    });

    test('withPage só navega', () {
      expect(_full.withPage(2),
          const ListRequest(filter: 'x', page: 2, pageSize: 50, criteria: _criteria, sort: _sort));
    });

    test('withApplied adota página, tamanho e ordem da resposta', () {
      const result = PagedResult<int>(items: [], page: 3, pageSize: 25, total: 60);
      expect(_full.withApplied(result),
          const ListRequest(filter: 'x', page: 3, pageSize: 25, criteria: _criteria));
    });

    test('toQueryParams: a ordem de hoje, com sort no fim', () {
      expect(const ListRequest().toQueryParams(), ['page=1']);
      expect(const ListRequest(filter: 'a&b', page: 2, pageSize: 50, criteria: _criteria, sort: _sort).toQueryParams(), [
        'filter=a%26b',
        'page=2',
        'pageSize=50',
        'criteria=${Uri.encodeComponent('{"name":"ana"}')}',
        'sort=nickTrade%3Aasc',
      ]);
    });
  });

  group('ListSort', () {
    test('texto ida e volta, e a inversão', () {
      expect(ListSort.tryParse('nickTrade:asc'), _sort);
      expect(_sort.toText(), 'nickTrade:asc');
      expect(_sort.reversed.toText(), 'nickTrade:desc');
      expect(_sort.reversed.reversed, _sort);
    });

    test('ausente ou malformado = null', () {
      for (final text in [null, '', 'nickTrade', ':asc', 'nickTrade:', 'nickTrade:up', 7]) {
        expect(ListSort.tryParse(text), isNull, reason: '$text');
      }
    });
  });

  group('PagedResult', () {
    test('lê a ordem aplicada e as opções; descarta a opção malformada', () {
      final result = PagedResult<int>.fromJson(const {
        'data': [],
        'page': 1,
        'pageSize': 20,
        'total': 0,
        'sort': 'number:desc',
        'sortOptions': [
          {'key': 'number', 'labelKey': 'sort.orders.number', 'initialDirection': 'desc'},
          {'key': 'semRotulo'},
        ],
      }, (_) => 0);
      expect(result.sort, const ListSort(key: 'number', direction: SortDirection.desc));
      expect(result.sortOptions, const [
        ListSortOption(
            key: 'number', labelKey: 'sort.orders.number', initialDirection: SortDirection.desc),
      ]);
      expect(result.sortOptions.single.initialSort.toText(), 'number:desc');
    });

    test('API sem ordenação: sem ordem e sem opções', () {
      final result = PagedResult<int>.fromJson(const {'data': []}, (_) => 0);
      expect(result.sort, isNull);
      expect(result.sortOptions, isEmpty);
    });
  });
}
