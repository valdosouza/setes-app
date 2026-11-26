// setes-app:PROD.E3.P1.T1 e PROD.E3.P2.T1 — a FIAÇÃO da origem dos cadastros
// (achados MEDIUM dos gates do delta, 2026-11-23):
//  1. o datasource REAL bloqueia/desbloqueia pela rota e com o corpo da API
//     (`PUT /api/institutions/:id/sync-api-key/active`, `{active: 'S'|'N'}`);
//  2. a recusa 409 da troca D → W mostra a FRASE do envelope (o que fazer),
//     não só o detalhe curto de `fields[sourceKind]`;
//  3. a página declara a pendência `sourceKind` na aba Estabelecimento, com a
//     regra extraída e com a recusa tratada (cerca de fonte: a página monta a
//     lista dentro de um State privado).

import 'dart:io';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/institutions/data/datasource/institution_datasource.dart';
import 'package:setes_web/app/modules/institutions/presentation/page/institution_page.dart';

class _Client extends Mock implements ApiClient {}

void main() {
  group('datasource real — bloquear e desbloquear a chave', () {
    late _Client client;
    late InstitutionDatasourceImpl datasource;

    setUp(() {
      client = _Client();
      datasource = InstitutionDatasourceImpl(client: client);
    });

    Map<String, dynamic> answer(String active) => {
          'ok': true,
          'data': {'apiKey': 'chave-1', 'establishmentCode': '001', 'active': active},
        };

    test('bloquear: PUT …/sync-api-key/active com {active: N}; devolve a chave bloqueada', () async {
      when(() => client.put(any(), any())).thenAnswer((_) async => answer('N'));
      final key = await datasource.setSyncApiKeyActive(435, false);
      verify(() => client.put('/api/institutions/435/sync-api-key/active', {'active': 'N'})).called(1);
      expect(key.active, isFalse);
      expect(key.apiKey, 'chave-1');
    });

    test('desbloquear: o mesmo PUT com {active: S}; devolve a chave ativa', () async {
      when(() => client.put(any(), any())).thenAnswer((_) async => answer('S'));
      final key = await datasource.setSyncApiKeyActive(435, true);
      verify(() => client.put('/api/institutions/435/sync-api-key/active', {'active': 'S'})).called(1);
      expect(key.active, isTrue);
    });

    test('a tela mostra o estado que a API devolveu, não o pedido', () async {
      when(() => client.put(any(), any())).thenAnswer((_) async => answer('S'));
      final key = await datasource.setSyncApiKeyActive(435, false);
      expect(key.active, isTrue);
    });
  });

  group('recusa 409 da troca D → W', () {
    const sentence =
        'Bloqueie a chave do sincronizador antes de trocar a origem dos cadastros para Web';

    test('chave ativa: o campo ancorado mostra a frase do envelope', () {
      final refusal = institutionSourceKindRefusal(const Failure(
        message: sentence,
        statusCode: 409,
        code: 'SOURCE_KIND_SYNC_KEY_ACTIVE',
        fields: [FailureField(field: 'sourceKind', message: 'chave do sincronizador ativa')],
      ));
      expect(refusal.fields.single.field, 'sourceKind');
      expect(refusal.fields.single.message, sentence);
      expect(refusal.code, 'SOURCE_KIND_SYNC_KEY_ACTIVE');
      expect(refusal.statusCode, 409);
    });

    test('bloqueada há menos de 5 minutos: a frase traz o tempo que a API mandou (o app não conta)', () {
      const waiting = 'A chave do sincronizador foi bloqueada há menos de 5 minutos — aguarde 212 s';
      final refusal = institutionSourceKindRefusal(const Failure(
        message: waiting,
        statusCode: 409,
        fields: [FailureField(field: 'sourceKind', message: 'aguarde 212 s')],
      ));
      expect(refusal.fields.single.message, waiting);
    });

    test('outras falhas passam como vieram', () {
      const invalid = Failure(
        message: 'Dados inválidos',
        statusCode: 400,
        fields: [FailureField(field: 'sourceKind', message: 'W = a web é dona do catálogo')],
      );
      expect(institutionSourceKindRefusal(invalid), same(invalid));

      const otherField = Failure(
        message: 'CNPJ já cadastrado',
        statusCode: 409,
        fields: [FailureField(field: 'cnpj', message: 'duplicado')],
      );
      expect(institutionSourceKindRefusal(otherField), same(otherField));

      const noFields = Failure(message: 'Conflito', statusCode: 409);
      expect(institutionSourceKindRefusal(noFields), same(noFields));
    });
  });

  test('cerca: a página declara a pendência sourceKind na aba Estabelecimento, com a regra e a recusa', () {
    final source = File('lib/app/modules/institutions/presentation/page/institution_page.dart')
        .readAsStringSync()
        .replaceAll(RegExp(r'\s+'), ' ');
    expect(
      source,
      contains("PendencyField( name: 'sourceKind', beforeFocus: toInstitutionTab, "
          'focusNode: _sourceKindFocus, fieldKey: _sourceKindKey, '
          'validate: () => institutionSourceKindPendency( '
          'creating: widget.creating, sourceKind: _draft.sourceKind), )'),
    );
    expect(source, contains('institutionSourceKindRefusal(failure), _pendencyFields)'));
    expect(source, contains('sourceKindFocus: _sourceKindFocus, sourceKindKey: _sourceKindKey,'));
  });
}
