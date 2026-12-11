import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/data/datasource/invoice_number_void_datasource.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/data/datasource/invoice_sequence_datasource.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/entity/invoice_sequence_entity.dart';
import 'package:setes_web/app/modules/invoice_sequence_control/domain/entity/number_void_entity.dart';

/// setes-app:NFE.E1.P3 mudança 1 (T1): a consulta da sequência no setes-api e a
/// inutilização e o emitente na nfe-api, cada um pelo seu cliente (D-F4).
http.Response _json(int status, Object body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// Os pedidos que o MockClient recebeu.
final _requests = <http.Request>[];

InvoiceSequenceDatasource _sequence(http.Response Function(http.Request) answer) {
  final mock = MockClient((req) async {
    _requests.add(req);
    return answer(req);
  });
  return InvoiceSequenceDatasourceImpl(
      client: ApiClient(client: mock, baseUrl: 'http://api.local', session: ProductToken()..value = 'T'));
}

InvoiceNumberVoidDatasource _voids(http.Response Function(http.Request) answer) {
  final mock = MockClient((req) async {
    _requests.add(req);
    return answer(req);
  });
  return InvoiceNumberVoidDatasourceImpl(
      client: NfeApiClient(client: mock, baseUrl: 'http://nfe.local', session: ProductToken()..value = 'T'));
}

const _query = InvoiceSequenceQuery(serie: 1, environment: 'H', from: 1, to: 5);

final _items = [
  {'number': 1, 'situation': 'cancelled', 'orderId': 3436, 'accessKey': '4126${'1' * 40}', 'dtRecord': '2026-12-05 10:00:00', 'note': null, 'pendingOrderId': null},
  {'number': 2, 'situation': 'authorized', 'orderId': 3437, 'accessKey': '4126${'2' * 40}', 'dtRecord': '2026-12-05 10:01:00', 'note': null, 'pendingOrderId': null},
  {'number': 3, 'situation': 'denied', 'orderId': 3438, 'accessKey': '4126${'3' * 40}', 'dtRecord': null, 'note': null, 'pendingOrderId': null},
  {'number': 4, 'situation': 'voided', 'orderId': null, 'accessKey': null, 'dtRecord': '2026-11-30 09:00:00', 'note': 'faixa 4-4', 'pendingOrderId': null},
  {'number': 5, 'situation': 'missing', 'orderId': null, 'accessKey': null, 'dtRecord': null, 'note': null, 'pendingOrderId': 3440},
  {'number': 6, 'situation': 'missing', 'orderId': null, 'accessKey': null, 'dtRecord': null, 'note': null, 'pendingOrderId': null},
];

const _reason = 'Numeros pulados por falha no sistema';

void main() {
  setUp(_requests.clear);

  group('consulta da sequência (setes-api)', () {
    test('o GET vai à rota do setes-api com os cinco parâmetros', () async {
      final ds = _sequence((_) => _json(200, {'ok': true, 'data': []}));
      await ds.getList(_query);
      final req = _requests.single;
      expect(req.method, 'GET');
      expect(req.url.host, 'api.local');
      expect(req.url.path, '/api/invoice-sequence-control');
      expect(req.url.queryParameters,
          {'model': '55', 'serie': '1', 'environment': 'H', 'from': '1', 'to': '5'});
    });

    test('{ ok: true, data: [] } = lista vazia', () async {
      final ds = _sequence((_) => _json(200, {'ok': true, 'data': []}));
      expect(await ds.getList(_query), isEmpty);
    });

    test('data objeto e corpo vazio = falha técnica, nunca lista vazia', () async {
      for (final body in [
        {'ok': true, 'data': <String, dynamic>{}},
        <String, dynamic>{},
      ]) {
        final ds = _sequence((_) => _json(200, body));
        await expectLater(
          ds.getList(_query),
          throwsA(isA<Failure>().having((f) => f.code, 'code', ClientFailureCodes.invalidResponse)),
          reason: 'corpo $body',
        );
      }
    });

    test('cada situação do fio vira a situação certa; o número em uso é distinto do faltando', () async {
      final ds = _sequence((_) => _json(200, {'ok': true, 'data': _items}));
      final list = await ds.getList(_query);
      expect(list.map((e) => e.situation), [
        InvoiceSequenceSituation.cancelled,
        InvoiceSequenceSituation.authorized,
        InvoiceSequenceSituation.denied,
        InvoiceSequenceSituation.voided,
        InvoiceSequenceSituation.missing,
        InvoiceSequenceSituation.missing,
      ]);
      expect(list[1].orderId, 3437);
      expect(list[1].accessKey, '4126${'2' * 40}');
      expect(list[3].note, 'faixa 4-4');
      expect(list[4].inUse, isTrue);
      expect(list[5].inUse, isFalse);
      // a linha abre o "No fisco" do dono do número ou do pedido ao lado (Q-NFE-P3-6)
      expect(list.map((e) => e.panelInvoiceId), [3436, 3437, 3438, null, 3440, null]);
    });

    test('situação desconhecida ou número ausente = falha técnica', () async {
      for (final item in [
        {'number': 1, 'situation': 'pending'},
        {'situation': 'authorized'},
      ]) {
        final ds = _sequence((_) => _json(200, {'ok': true, 'data': [item]}));
        await expectLater(
          ds.getList(_query),
          throwsA(isA<Failure>().having((f) => f.code, 'code', ClientFailureCodes.invalidResponse)),
          reason: 'item $item',
        );
      }
    });

    test('erro do setes-api chega como Failure com o código e os campos', () async {
      final ds = _sequence((_) => _json(400, {
            'error': 'Dados inválidos',
            'code': 'VALIDATION_FAILED',
            'fields': [
              {'field': 'to', 'message': 'Peça no máximo 1000 números por vez'}
            ],
          }));
      await expectLater(
        ds.getList(_query),
        throwsA(isA<Failure>()
            .having((f) => f.statusCode, 'status', 400)
            .having((f) => f.fieldMessage('to'), 'to', 'Peça no máximo 1000 números por vez')),
      );
    });
  });

  group('inutilização (nfe-api)', () {
    test('o 1º envio vai sem year; o reenvio leva o ano', () async {
      final ds = _voids((_) => _json(201, {
            'ok': true,
            'data': {'id': 7, 'environment': 'H', 'serie': '1', 'year': 2026, 'from': 4, 'to': 4, 'reason': _reason,
              'voidId': 'ID41261251945800013055001000000004000000004', 'state': 'done', 'authorityCode': '102', 'protocol': '141260000000001'},
          }));
      final r = await ds.requestVoid(const NumberVoidRequest(serie: 1, from: 4, to: 4, reason: _reason));
      final first = _requests.single;
      expect(first.method, 'POST');
      expect(first.url.toString(), 'http://nfe.local/v1/nfe/voids');
      expect(jsonDecode(first.body), {'serie': '1', 'from': 4, 'to': 4, 'reason': _reason});
      expect(r.authorityCode, '102');
      expect(r.serie, 1);
      expect(r.environment, 'H');

      await ds.requestVoid(const NumberVoidRequest(serie: 1, from: 4, to: 4, reason: _reason, year: 2026));
      expect(jsonDecode(_requests.last.body), {'serie': '1', 'year': 2026, 'from': 4, 'to': 4, 'reason': _reason});
    });

    test('o fields do erro chega em lista e é lido por fieldMessage', () async {
      final ds = _voids((_) => _json(502, {
            'error': 'O fisco não respondeu à inutilização',
            'code': 'FISCAL_AUTHORITY_UNKNOWN_RESPONSE',
            'fields': [
              {'field': 'voidId', 'message': 'ID41261251945800013055001000000004000000004'},
              {'field': 'next', 'message': 'resend-same-range'},
            ],
          }));
      await expectLater(
        ds.requestVoid(const NumberVoidRequest(serie: 1, from: 4, to: 4, reason: _reason)),
        throwsA(isA<Failure>()
            .having((f) => f.statusCode, 'status', 502)
            .having((f) => f.code, 'code', 'FISCAL_AUTHORITY_UNKNOWN_RESPONSE')
            .having((f) => f.fieldMessage('next'), 'next', 'resend-same-range')
            .having((f) => f.fieldMessage('voidId'), 'voidId', 'ID41261251945800013055001000000004000000004')),
      );
    });

    test('o Id de 43 dá a faixa e o ano; texto fora da forma = nulo', () {
      expect(VoidRange.parse('ID41261251945800013055001000000004000000004'),
          const VoidRange(year: 2026, serie: 1, from: 4, to: 4));
      expect(VoidRange.parse('ID41271251945800013055009000000010000000020'),
          const VoidRange(year: 2027, serie: 9, from: 10, to: 20));
      expect(VoidRange.parse(null), isNull);
      expect(VoidRange.parse('ID4126'), isNull);
      expect(VoidRange.parse('XX41261251945800013055001000000004000000004'), isNull);
    });
  });

  group('emitente (nfe-api)', () {
    Map<String, dynamic> issuers(List<Map<String, dynamic>> list) => {
          'ok': true,
          'data': {'issuers': list, 'certificate': null},
        };

    test('o 55 habilitado dá o ambiente da habilitação', () async {
      final ds = _voids((_) => _json(200, issuers([
            {'model': 'SE', 'environment': 'P', 'serie': '1', 'enabled': true, 'authority': 'ADN'},
            {'model': '55', 'environment': 'H', 'serie': null, 'enabled': true, 'authority': 'SEFAZ'},
          ])));
      expect(await ds.emitter(), const NfeEmitterAccess.enabled('H'));
      expect(_requests.single.url.toString(), 'http://nfe.local/v1/emitter');
    });

    test('sem 55, ou com o 55 desabilitado = não habilitado', () async {
      for (final list in [
        [
          {'model': 'SE', 'environment': 'P', 'enabled': true},
        ],
        [
          {'model': '55', 'environment': 'H', 'enabled': false},
        ],
      ]) {
        final ds = _voids((_) => _json(200, issuers(list)));
        expect(await ds.emitter(), const NfeEmitterAccess.notEnabled(), reason: '$list');
      }
    });

    test('o 403 ADMIN_REQUIRED vira "não admin", sem falha; outro 403 é falha', () async {
      final admin = _voids((_) => _json(403, {'error': 'Ação exclusiva do administrador do estabelecimento', 'code': 'ADMIN_REQUIRED'}));
      expect(await admin.emitter(), const NfeEmitterAccess.notAdmin());

      final other = _voids((_) => _json(403, {'error': 'Sem privilégio', 'code': 'PRIVILEGE_REQUIRED'}));
      await expectLater(other.emitter(), throwsA(isA<Failure>().having((f) => f.code, 'code', 'PRIVILEGE_REQUIRED')));
    });

    test('emitente sem issuers = falha técnica', () async {
      final ds = _voids((_) => _json(200, {'ok': true, 'data': {'certificate': null}}));
      await expectLater(
        ds.emitter(),
        throwsA(isA<Failure>().having((f) => f.code, 'code', ClientFailureCodes.invalidResponse)),
      );
    });
  });

  group('filtro (espelho do DTO do setes-api)', () {
    test('a primeira regra quebrada dá a chave do erro', () {
      expect(_query.invalidKey, isNull);
      expect(const InvoiceSequenceQuery(serie: 1000, environment: 'H', from: 1, to: 5).invalidKey,
          'forms.invoiceSequence.errors.serie');
      expect(const InvoiceSequenceQuery(serie: 1, environment: 'X', from: 1, to: 5).invalidKey,
          'forms.invoiceSequence.errors.environment');
      expect(const InvoiceSequenceQuery(serie: 1, environment: 'H', from: 0, to: 5).invalidKey,
          'forms.invoiceSequence.errors.number');
      expect(const InvoiceSequenceQuery(serie: 1, environment: 'H', from: 6, to: 5).invalidKey,
          'forms.invoiceSequence.errors.order');
      expect(const InvoiceSequenceQuery(serie: 1, environment: 'P', from: 1, to: 1000).invalidKey, isNull);
      expect(const InvoiceSequenceQuery(serie: 1, environment: 'P', from: 1, to: 1001).invalidKey,
          'forms.invoiceSequence.errors.range');
    });
  });
}
