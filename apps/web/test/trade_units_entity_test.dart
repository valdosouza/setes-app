// PROD.E2.P3.T2 (ficha `projetos/setes-app/SUBJECT/PROD/ficha-prod-e2-p3-unidades-gtin.md`, ordem item 2): entidades e datasource
// da sub-rota "Unidades e GTIN" contra o CONTRATO da API — setes-api (branch merchandise, cdf7eeb)
// `merchandise.repository.ts:497-520` (GET), `merchandise.dto.ts:43-62` (PUT: `level` null = nível novo; designação AUSENTE =
// mantém a gravada, null = padrão — A-PR2) e `merchandise.interface.ts:95-126`. Nada fala com servidor: `ApiClient` mocktail.

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/merchandise/data/datasource/merchandise_datasource.dart';
import 'package:setes_web/app/modules/merchandise/domain/decimal_pt_br.dart';
import 'package:setes_web/app/modules/merchandise/domain/entity/trade_unit_entity.dart';

class _ApiMock extends Mock implements ApiClient {}

const _view = {
  'levels': [
    {
      'level': 1, 'measureId': 1, 'measureAbbreviation': 'UN', 'measureDescription': 'Unidade', 'packageId': null,
      'packageDescription': null, 'factor': 1, 'gtin': '7891234567895',
    },
    {
      'level': 3, 'measureId': 2, 'measureAbbreviation': 'CX', 'measureDescription': 'Caixa', 'packageId': 4,
      'packageDescription': 'Papelão', 'factor': 12.5, 'gtin': null,
    },
  ],
  'taxableTradeLevel': 1,
  'defaultSaleTradeLevel': null,
};

void main() {
  group('GET (merchandise.repository.ts:497-520)', () {
    test('a grade com as designações', () {
      final v = MerchandiseTradeUnits.fromJson(_view);
      expect(v.levels, hasLength(2));
      expect(v.levels.first.isBase, isTrue);
      expect(v.levels.first.gtin, '7891234567895');
      expect(v.levels.last.level, 3);
      expect(v.levels.last.factor, 12.5);
      expect(v.levels.last.packageDescription, 'Papelão');
      expect(v.levels.last.gtin, isNull);
      expect(v.taxableTradeLevel, 1);
      expect(v.defaultSaleTradeLevel, isNull);
    });
  });

  group('PUT (merchandise.dto.ts:43-62)', () {
    const levels = [
      MerchandiseTradeUnitInput(level: 1, measureId: 1, factor: 1, gtin: '7891234567895'),
      MerchandiseTradeUnitInput(measureId: 2, packageId: 4, factor: 6, gtin: '  '),
    ];

    test('nível novo vai com a chave level: null; vazios viram null; fator número', () {
      final json = const MerchandiseTradeUnitsInput(levels: levels).toJson();
      final list = json['levels'] as List;
      expect(list[0], {'level': 1, 'measureId': 1, 'packageId': null, 'factor': 1.0, 'gtin': '7891234567895'});
      expect(list[1], {'level': null, 'measureId': 2, 'packageId': 4, 'factor': 6.0, 'gtin': null});
      expect((list[1] as Map).containsKey('level'), isTrue);
    });

    test('A-PR2 — designação keep = chave AUSENTE', () {
      final json = const MerchandiseTradeUnitsInput(levels: levels).toJson();
      expect(json.containsKey('taxableTradeLevel'), isFalse);
      expect(json.containsKey('defaultSaleTradeLevel'), isFalse);
    });

    test('designação set(null) = null; set(3) = 3', () {
      final json = const MerchandiseTradeUnitsInput(
        levels: levels,
        taxable: TradeLevelDesignation.set(null),
        defaultSale: TradeLevelDesignation.set(3),
      ).toJson();
      expect(json.containsKey('taxableTradeLevel'), isTrue);
      expect(json['taxableTradeLevel'], isNull);
      expect(json['defaultSaleTradeLevel'], 3);
    });
  });

  group('datasource', () {
    late _ApiMock api;
    late MerchandiseDatasourceImpl ds;
    setUp(() {
      api = _ApiMock();
      ds = MerchandiseDatasourceImpl(client: api);
    });

    test('GET /api/merchandise/7/trade-units', () async {
      when(() => api.get('/api/merchandise/7/trade-units')).thenAnswer((_) async => {'ok': true, 'data': _view});
      final v = await ds.getTradeUnits(7);
      expect(v.levels.map((l) => l.level), [1, 3]);
    });

    test('PUT /api/merchandise/7/trade-units com o corpo do input', () async {
      when(() => api.put(any(), any())).thenAnswer((_) async => {'ok': true});
      const input = MerchandiseTradeUnitsInput(
        levels: [MerchandiseTradeUnitInput(level: 1, measureId: 1, factor: 1)],
        taxable: TradeLevelDesignation.set(1),
      );
      await ds.putTradeUnits(7, input);
      verify(() => api.put('/api/merchandise/7/trade-units', input.toJson())).called(1);
    });
  });

  group('decimal pt-BR', () {
    test('parse, casas e formato', () {
      expect(parseDecimalPtBr('1.234,56'), 1234.56);
      expect(parseDecimalPtBr(' '), isNull);
      expect(decimalPlacesPtBr('1,0000001'), 7);
      expect(decimalPlacesPtBr('12'), 0);
      expect(formatDecimalPtBr(12), '12');
      expect(formatDecimalPtBr(1.5), '1,5');
      expect(formatDecimalPtBr(0.000001), '0,000001');
    });
  });
}
