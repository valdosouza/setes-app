// PROD.E2.P2.T1 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p2-lista-ficha-3-abas.md`, ordem item 3): entidades e
// datasources do módulo merchandise contra o CONTRATO da API. Os JSON abaixo seguem setes-api (branch merchandise)
// `src/modules/merchandise/merchandise.interface.ts` (MerchandiseListRow, MerchandiseFull, BaseUnitRow, MerchandisePriceRow) e o
// swagger de `merchandise.routes.ts` (envelopes { ok, data, page, pageSize, total }; POST de catálogo → { id, reused }). Nada fala
// com servidor: `ApiClient` mocktail.

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/merchandise/data/datasource/merchandise_datasource.dart';
import 'package:setes_web/app/modules/merchandise/data/datasource/merchandise_lookup_datasource.dart';
import 'package:setes_web/app/modules/merchandise/domain/entity/merchandise_entity.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';

class _ApiMock extends Mock implements ApiClient {}

const _listRow = {
  'id': 12, 'identifier': 'A-12', 'description': 'Parafuso', 'kind': 'M', 'categoryId': 3,
  'categoryDescription': 'Ferragens', 'brandId': 5, 'brandDescription': 'Acme', 'ncm': '73181500', 'active': 'N',
};

const _full = {
  ..._listRow,
  'financialPlansId': 8, 'financialPlansDescription': 'Vendas', 'note': 'obs', 'cest': '1000100', 'origin': '2',
  'purpose': '0', 'st': true,
  'baseUnit': {
    'measureId': 1, 'measureAbbreviation': 'UN', 'measureDescription': 'Unidade', 'packageId': 4,
    'packageDescription': 'Caixa', 'gtin': '7891234567895',
  },
  'taxableTradeLevel': null, 'defaultSaleTradeLevel': 2,
  'prices': [
    {'priceListId': 1, 'priceListDescription': 'Varejo', 'priceTag': 10.5, 'aliqKickback': 3},
    {'priceListId': 2, 'priceListDescription': 'Atacado', 'priceTag': null, 'aliqKickback': null},
  ],
};

void main() {
  group('fromJson (merchandise.interface.ts)', () {
    test('contagens do painel de vínculos (PROD.E2.P4)', () {
      const links = MerchandiseLinks(tradeUnits: 2, taxRules: 3);
      expect(MerchandiseLinks.fromJson(const {'tradeUnits': 2, 'taxRules': 3}), links);
      expect(MerchandiseLinks.fromJson(const {}),
          const MerchandiseLinks(tradeUnits: 0, taxRules: 0));
    });

    test('linha da lista', () {
      final row = MerchandiseListItem.fromJson(_listRow);
      expect(row.id, 12);
      expect(row.kind, 'M');
      expect(row.brandDescription, 'Acme');
      expect(row.ncm, '73181500');
      expect(row.active, 'N');
    });

    test('ficha completa: fiscal, st derivado, unidade-base, designações e grade com comissão', () {
      final m = MerchandiseFull.fromJson(_full);
      expect(m.cest, '1000100');
      expect(m.origin, '2');
      expect(m.purpose, '0');
      expect(m.st, isTrue);
      expect(m.baseUnit!.measureDisplay, 'UN — Unidade');
      expect(m.baseUnit!.packageId, 4);
      expect(m.baseUnit!.gtin, '7891234567895');
      expect(m.taxableTradeLevel, isNull);
      expect(m.defaultSaleTradeLevel, 2);
      expect(m.prices, const [
        MerchandisePrice(priceListId: 1, priceListDescription: 'Varejo', priceTag: 10.5, aliqKickback: 3),
        MerchandisePrice(priceListId: 2, priceListDescription: 'Atacado'),
      ]);
    });

    test('produto do legado: baseUnit null, origem/finalidade ausentes = padrões da API', () {
      final m = MerchandiseFull.fromJson({'id': 1, 'description': 'X', 'baseUnit': null});
      expect(m.baseUnit, isNull);
      expect(m.origin, '0');
      expect(m.purpose, '1');
      expect(m.st, isFalse);
    });
  });

  group('toJson (merchandiseDto)', () {
    test('payload completo no shape do DTO', () {
      const input = MerchandiseInput(
        identifier: '  ', description: 'Parafuso', kind: 'M', categoryId: 3, financialPlansId: null, brandId: 5,
        active: 'S', note: '', ncm: '73181500', cest: '1000100', origin: '2', purpose: '0',
        baseUnit: MerchandiseBaseUnitInput(measureId: 1, packageId: 4, gtin: '7891234567895'),
        prices: [
          MerchandisePriceInput(priceListId: 1, priceTag: 10.5, aliqKickback: 3),
          MerchandisePriceInput(priceListId: 2),
        ],
      );
      expect(input.toJson(), {
        'identifier': null, // em branco → a API usa o id
        'description': 'Parafuso', 'kind': 'M', 'categoryId': 3, 'financialPlansId': null, 'brandId': 5, 'active': 'S',
        'note': null, 'ncm': '73181500', 'cest': '1000100', 'origin': '2', 'purpose': '0',
        'baseUnit': {'measureId': 1, 'packageId': 4, 'gtin': '7891234567895'},
        'prices': [
          {'priceListId': 1, 'priceTag': 10.5, 'aliqKickback': 3.0},
          {'priceListId': 2, 'priceTag': null, 'aliqKickback': null},
        ],
      });
    });

    test('NCM e CEST vazios viajam null', () {
      const input = MerchandiseInput(
          description: 'X', categoryId: 1, brandId: 1, ncm: ' ', cest: '',
          baseUnit: MerchandiseBaseUnitInput(measureId: 1));
      final json = input.toJson();
      expect(json['ncm'], isNull);
      expect(json['cest'], isNull);
      expect(json['kind'], 'P');
      expect(json['origin'], '0');
      expect(json['purpose'], '1');
    });
  });

  group('datasources (rotas da API)', () {
    late _ApiMock api;
    setUp(() => api = _ApiMock());

    test('lista: filter, page, pageSize e criteria na query', () async {
      when(() => api.get(any())).thenAnswer((_) async => {
            'ok': true, 'data': [_listRow], 'page': 2, 'pageSize': 20, 'total': 21,
          });
      final ds = MerchandiseDatasourceImpl(client: api);
      final page = await ds.getList(const ListRequest(
          filter: 'para fuso', page: 2, pageSize: 20, criteria: SearchCriteriaValues({'kind': ['M']})));
      final url = verify(() => api.get(captureAny())).captured.single as String;
      expect(url, startsWith('/api/merchandise?filter=para%20fuso&page=2&pageSize=20&criteria='));
      expect(Uri.decodeComponent(url.split('criteria=').last), '{"kind":["M"]}');
      expect(page.items.single.id, 12);
      expect(page.total, 21);
    });

    test('ficha e grade nova', () async {
      when(() => api.get('/api/merchandise/12')).thenAnswer((_) async => {'ok': true, 'data': _full});
      when(() => api.get('/api/merchandise/price-lists')).thenAnswer((_) async => {
            'ok': true, 'data': [{'id': 1, 'description': 'Varejo'}],
          });
      final ds = MerchandiseDatasourceImpl(client: api);
      expect((await ds.getById(12)).cest, '1000100');
      expect(await ds.priceLists(), const [MerchandisePrice(priceListId: 1, priceListDescription: 'Varejo')]);
    });

    test('contagens do painel: GET /api/merchandise/:id/links', () async {
      when(() => api.get(any())).thenAnswer((_) async => {
            'ok': true, 'data': {'tradeUnits': 2, 'taxRules': 3},
          });
      final ds = MerchandiseDatasourceImpl(client: api);
      expect(await ds.getLinks(12), const MerchandiseLinks(tradeUnits: 2, taxRules: 3));
      verify(() => api.get('/api/merchandise/12/links')).called(1);
    });

    test('POST/PUT/DELETE nas rotas do módulo', () async {
      when(() => api.post(any(), any())).thenAnswer((_) async => {'ok': true, 'data': {'id': 99}});
      when(() => api.put(any(), any())).thenAnswer((_) async => {'ok': true});
      when(() => api.delete(any())).thenAnswer((_) async => {'ok': true});
      final ds = MerchandiseDatasourceImpl(client: api);
      const input = MerchandiseInput(description: 'X', categoryId: 1, brandId: 1,
          baseUnit: MerchandiseBaseUnitInput(measureId: 1));
      expect(await ds.post(input), 99);
      await ds.put(99, input);
      await ds.delete(99);
      verify(() => api.post('/api/merchandise', input.toJson())).called(1);
      verify(() => api.put('/api/merchandise/99', input.toJson())).called(1);
      verify(() => api.delete('/api/merchandise/99')).called(1);
    });

    test('listas de apoio do próprio módulo', () async {
      when(() => api.get(any())).thenAnswer((_) async => {
            'ok': true, 'data': [{'id': 1, 'description': 'Unidade', 'abbreviation': 'UN', 'name': 'Unidade'}],
          });
      final ds = MerchandiseLookupDatasourceImpl(client: api);
      final measures = await ds.measures('un');
      await ds.brands('');
      await ds.categories('x');
      await ds.financialPlans('');
      await ds.packages('');
      expect(measures.single.displayWithAbbreviation, 'UN — Unidade');
      expect(measures.single.display, 'Unidade');
      final urls = verify(() => api.get(captureAny())).captured;
      expect(urls, [
        '/api/merchandise/measures?filter=un', '/api/merchandise/brands', '/api/merchandise/categories?filter=x',
        '/api/merchandise/financial-plans', '/api/merchandise/packages',
      ]);
    });

    test('criar na hora: corpo de cada POST e o item montado com o id (reused incluído)', () async {
      when(() => api.post(any(), any())).thenAnswer((_) async => {'ok': true, 'data': {'id': 9, 'reused': true}});
      final ds = MerchandiseLookupDatasourceImpl(client: api);
      final brand = await ds.createBrand('Acme');
      final measure = await ds.createMeasure('Caixa com 12', 'CX12');
      final package = await ds.createPackage('Fardo', null);
      verify(() => api.post('/api/merchandise/brands', {'description': 'Acme'})).called(1);
      verify(() => api.post('/api/merchandise/measures', {'description': 'Caixa com 12', 'abbreviation': 'CX12'})).called(1);
      verify(() => api.post('/api/merchandise/packages', {'description': 'Fardo', 'abbreviation': null})).called(1);
      expect(brand, const MerchandiseLookup(id: 9, description: 'Acme'));
      expect(measure.displayWithAbbreviation, 'CX12 — Caixa com 12');
      expect(package.display, 'Fardo');
    });
  });
}
