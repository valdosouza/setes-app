// setes-app:PROD.E3.P1.T1 e PROD.E3.P2.T1 — a ORIGEM DOS CADASTROS no payload
// do cadastro de estabelecimento (D-PR66, D-PR73, D-PR76).
//
// A cerca da API (setes-api src/__tests__/institutions-contract-fence.test.ts)
// usa um payload FIXO e não lê o Dart: quem prova o payload do app é este
// teste. Desde o AUTH.E3.P3 o POST não leva o `admin` (o app o cria depois,
// nas duas APIs — D-AU25); o `appPayload` da cerca ainda o tem, e o setes-api
// o descarta (achado registrado na árvore do setes-app, 2026-12-18).

import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/institutions/domain/entity/object_institution.dart';
import 'package:setes_web/app/shared/entity/domain/object_entity_fiscal.dart';

ObjectInstitution _new({String? sourceKind}) => ObjectInstitution(
      schemaName: 'setes_cliente_novo',
      nameCompany: 'CLIENTE NOVO LTDA',
      nickTrade: 'Cliente Novo',
      personType: 'J',
      company: const CompanyData(cnpj: '11222333000181'),
      admin: const InstitutionAdmin(
          nameCompany: 'Dono', nickTrade: 'Dono', email: 'dono@cliente.com.br', password: 'segredo'),
      sourceKind: sourceKind,
    );

const _apiJson = <String, dynamic>{
  'id': 7,
  'schemaName': 'setes_cliente',
  'active': 'S',
  'sourceKind': 'D',
  'transitionEndedAt': null,
  'transitionEndedBy': null,
  'transitionEndedByName': null,
  'entity': {'nameCompany': 'CLIENTE LTDA', 'nickTrade': 'Cliente'},
  'personType': 'J',
  'company': {'cnpj': '11222333000181'},
  'addresses': [],
  'phones': [],
  'socialMedia': [],
};

void main() {
  group('POST (inclusão)', () {
    test('as chaves do POST: o cadastro, o schema e a origem — sem o admin (AUTH.E3.P3)', () {
      final json = _new(sourceKind: 'D').toJson(creating: true);
      expect(json.keys.toSet(), {
        'entity', 'personType', 'company', 'addresses', 'phones', 'socialMedia', 'schemaName', 'sourceKind',
      });
      expect(json['sourceKind'], 'D');
    });

    test('W e D viajam como a letra (D-OI10)', () {
      expect(_new(sourceKind: ObjectInstitution.sourceKindWeb).toJson(creating: true)['sourceKind'], 'W');
      expect(_new(sourceKind: ObjectInstitution.sourceKindDesktop).toJson(creating: true)['sourceKind'], 'D');
    });

    test('sem escolha a chave NÃO viaja (o DTO recusa null; a API responde 400 em fields[sourceKind])', () {
      expect(_new().toJson(creating: true).containsKey('sourceKind'), isFalse);
    });
  });

  group('GET → rascunho', () {
    test('fromJson lê a origem como escolhida E como gravada; sem troca, data e autor nulos', () {
      final institution = ObjectInstitution.fromJson(_apiJson);
      expect(institution.sourceKind, 'D');
      expect(institution.recordedSourceKind, 'D');
      expect(institution.transitionEndedAt, isNull);
      expect(institution.transitionEndedByName, isNull);
      expect(institution.canSwitchToWeb, isTrue);
    });

    test('estabelecimento já trocado: W gravado, com data e autor; não troca mais', () {
      final institution = ObjectInstitution.fromJson({
        ..._apiJson,
        'sourceKind': 'W',
        'transitionEndedAt': '2026-11-22T18:30:00.000Z',
        'transitionEndedBy': 3,
        'transitionEndedByName': 'Valdo',
      });
      expect(institution.recordedSourceKind, 'W');
      expect(institution.transitionEndedAt, '2026-11-22T18:30:00.000Z');
      expect(institution.transitionEndedByName, 'Valdo');
      expect(institution.canSwitchToWeb, isFalse);
    });

    test('o "ativo" gravado (AUTH.E3.P3): só o fromJson preenche, a edição não o muda e ele nunca viaja', () {
      final inactive = ObjectInstitution.fromJson({..._apiJson, 'active': 'N'});
      expect([inactive.active, inactive.recordedActive], [false, false]);
      final activated = inactive.copyWith(active: true);
      expect([activated.active, activated.recordedActive], [true, false]);
      expect(activated.mergeFiscal(activated).recordedActive, isFalse);
      expect(ObjectInstitution.fromJson(_apiJson).recordedActive, isTrue);
      expect(activated.toJson(creating: false).containsKey('recordedActive'), isFalse);
      expect(activated.toJson(creating: false)['active'], 'S');
    });

    test('API sem o campo (antes da janela): tudo nulo e nada troca', () {
      final institution = ObjectInstitution.fromJson({..._apiJson}..remove('sourceKind'));
      expect(institution.sourceKind, isNull);
      expect(institution.recordedSourceKind, isNull);
      expect(institution.canSwitchToWeb, isFalse);
    });
  });

  group('PUT (edição)', () {
    test('sem mexer, manda a origem gravada (igual ao gravado passa — D-PR76)', () {
      final json = ObjectInstitution.fromJson(_apiJson).toJson(creating: false);
      expect(json['sourceKind'], 'D');
      expect(json.containsKey('schemaName'), isFalse);
      expect(json.containsKey('admin'), isFalse);
      expect(json['active'], 'S');
    });

    test('a troca D → W: o rascunho manda W e a origem GRAVADA segue D até a API confirmar', () {
      final draft = ObjectInstitution.fromJson(_apiJson).copyWith(sourceKind: 'W');
      expect(draft.toJson(creating: false)['sourceKind'], 'W');
      expect(draft.sourceKind, 'W');
      expect(draft.recordedSourceKind, 'D');
      expect(draft.canSwitchToWeb, isTrue);
    });

    test('a origem gravada, a data e o autor nunca viajam', () {
      final json = ObjectInstitution.fromJson({
        ..._apiJson,
        'sourceKind': 'W',
        'transitionEndedAt': '2026-11-22T18:30:00.000Z',
        'transitionEndedByName': 'Valdo',
      }).toJson(creating: false);
      expect(json.keys.where((k) => k.startsWith('transition') || k.startsWith('recorded')), isEmpty);
    });
  });

  group('as outras abas não apagam a origem', () {
    final loaded = ObjectInstitution.fromJson({
      ..._apiJson,
      'transitionEndedAt': '2026-11-22T18:30:00.000Z',
      'transitionEndedByName': 'Valdo',
    }).copyWith(sourceKind: 'W');

    void expectKept(ObjectInstitution institution) {
      expect(institution.sourceKind, 'W');
      expect(institution.recordedSourceKind, 'D');
      expect(institution.transitionEndedAt, '2026-11-22T18:30:00.000Z');
      expect(institution.transitionEndedByName, 'Valdo');
    }

    test('copyWith de outro campo preserva os quatro', () {
      expectKept(loaded.copyWith(active: false));
      expectKept(loaded.copyWith(nickTrade: 'Outro'));
    });

    test('mergeFiscal (aba Principal) preserva os quatro', () {
      const ObjectEntityFiscal fiscal = ObjectInstitution(nameCompany: 'NOVA RAZAO', nickTrade: 'Nova');
      final merged = loaded.mergeFiscal(fiscal);
      expect(merged.nameCompany, 'NOVA RAZAO');
      expectKept(merged);
    });

    test('a origem entra na igualdade (o bloc reemite quando ela muda)', () {
      final a = ObjectInstitution.fromJson(_apiJson);
      expect(a == a.copyWith(sourceKind: 'W'), isFalse);
      expect(a == ObjectInstitution.fromJson(_apiJson), isTrue);
    });
  });
}
