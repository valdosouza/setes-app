import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// Carga direta das traduções no teste (sem o widget EasyLocalization) —
// mesmo recurso do service_order_fiscal_section_test.
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

/// NFE.E1.P1 mudança 3 (T1): o app fala com a nfe-api por datasource dedicado
/// (`NfeApiClient`) e a peça `shared/fiscal` traz entidades, kinds e selo da NF-e.
Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

http.Response _json(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// Datasource sobre um MockClient que grava (método, caminho, corpo).
({NfeDatasource ds, List<String> calls}) _ds(http.Response Function(http.Request) answer) {
  final calls = <String>[];
  final mock = MockClient((req) async {
    calls.add('${req.method} ${req.url.path}${req.url.hasQuery ? '?${req.url.query}' : ''} ${req.body}'.trim());
    return answer(req);
  });
  final client = NfeApiClient(client: mock, baseUrl: 'http://nfe.local', session: ProductToken()..value = 'T');
  return (ds: NfeDatasourceImpl(client: client), calls: calls);
}

const _viewJson = {
  'invoiceId': 3437,
  'state': 'authorized',
  'authorityRecorded': true,
  'currentAttempt': 2,
  'transmissions': [
    {'attempt': 1, 'environment': 'H', 'lastKind': 'R', 'lastCode': '778', 'number': 3},
    {'attempt': 2, 'environment': 'H', 'protocol': '141260000753808', 'lastKind': 'A', 'lastCode': '100', 'number': 3, 'serie': 1},
  ],
  'voices': [
    {'attempt': 1, 'event': 1, 'kind': 'R', 'authorityCode': '778', 'message': 'Rejeicao', 'source': 'P'},
    {'attempt': 2, 'event': 2, 'kind': 'A', 'authorityCode': '100', 'dh': '2026-11-30T10:00:00-03:00', 'source': 'P'},
  ],
  'documentEvents': [
    {'eventType': '110111', 'sequence': 1, 'kind': 'C', 'authorityCode': '135', 'protocol': '141260000753713'},
  ],
  'localCancelPending': true,
  'cancelDeadline': '2026-12-07T10:00:00-03:00',
  'xmlAvailable': true,
  'danfeAvailable': true,
};

void main() {
  setUpAll(() {
    Localization.load(const Locale('pt'), translations: Translations(_load('pt')));
  });

  group('entidades (parse tolerante)', () {
    test('a FiscalView lê tudo e a tentativa vigente é a que o SERVIDOR escolheu', () {
      final v = NfeFiscalView.fromJson(_viewJson);
      expect(v.state, FiscalState.authorized);
      expect(v.authorityRecorded, isTrue);
      expect(v.transmissions, hasLength(2));
      expect(v.voices.map((e) => e.kind), ['R', 'A']);
      expect(v.documentEvents.single.eventType, '110111');
      expect(v.current!.attempt, 2);
      expect(v.current!.protocol, '141260000753808');
      expect(v.number, '3');
      expect(v.localCancelPending, isTrue);
      expect(v.cancelDeadline, '2026-12-07T10:00:00-03:00');
      expect(v.xmlAvailable && v.danfeAvailable, isTrue);
    });

    test('currentAttempt fora das tentativas → sem vigente e sem número (nunca "a última")', () {
      final v = NfeFiscalView.fromJson({..._viewJson, 'currentAttempt': 9});
      expect(v.current, isNull);
      expect(v.number, isNull);
    });

    test('resposta sem state vira "unknown" (ausência nunca é "nunca transmitida")', () {
      final v = NfeFiscalView.fromJson({'invoiceId': 1});
      expect(v.state, FiscalState.unknown);
      expect(v.canTransmitState, isFalse);
    });

    test('só nunca transmitida, rejeitada ou com falha cabe transmitir; denegada e em processamento não', () {
      bool can(String s) => NfeFiscalView.fromJson({'state': s}).canTransmitState;
      expect([can('none'), can('rejected'), can('failed')], [true, true, true]);
      expect([can('denied'), can('processing'), can('authorized'), can('cancelled'), can('in_flight')],
          [false, false, false, false, false]);
    });

    test('lixo no lugar de listas e tipos trocados não derrubam o parse', () {
      final v = NfeFiscalView.fromJson({'state': 'none', 'transmissions': 'x', 'voices': [1, null], 'localCancelPending': 'sim'});
      expect(v.transmissions, isEmpty);
      expect(v.voices, isEmpty);
      expect(v.localCancelPending, isFalse);
    });

    test('transmitir: 150 = autorizada fora de prazo; incident é pendência crítica', () {
      final r = NfeTransmitResult.fromJson({'invoiceId': 7, 'kind': 'A', 'authorityCode': '150', 'number': 12, 'incident': 'digest-absent'});
      expect(r.authorizedLate, isTrue);
      expect(r.number, '12');
      expect(r.incident, 'digest-absent');
      expect(NfeTransmitResult.fromJson({'invoiceId': 7, 'kind': 'A', 'authorityCode': '100'}).authorizedLate, isFalse);
    });

    test('cancelar: nextStep apply-local-cancel e avisos de prazo', () {
      final r = NfeCancelResult.fromJson({
        'invoiceId': 7, 'atAuthority': true, 'state': 'cancelled', 'nextStep': 'apply-local-cancel',
        'warnings': ['FISCAL_CANCEL_DEADLINE', ''],
      });
      expect(r.applyLocalCancel, isTrue);
      expect(r.warnings, ['FISCAL_CANCEL_DEADLINE']);
      expect(NfeCancelResult.fromJson({'invoiceId': 7, 'atAuthority': false}).atAuthority, isFalse);
    });

    test('consulta: 217 não grava (notRegistered) e a saída next', () {
      final r = NfeRefreshResult.fromJson({'changed': false, 'notRegistered': true, 'next': 'consult-key', 'reason': 'nao consta'});
      expect([r.changed, r.notRegistered, r.next], [false, true, 'consult-key']);
    });
  });

  group('datasource (nfe-api, rotas e envelope)', () {
    test('getView e as rotas de leitura vão ao caminho certo, com o token do produto', () async {
      final t = _ds((req) {
        expect(req.headers['Authorization'], 'Bearer T');
        return req.url.path.endsWith('/xml')
            ? _json(200, {'ok': true, 'data': {'accessKey': 'K', 'procNFe': '<nfeProc/>', 'cancelEvent': null}})
            : req.url.path.endsWith('/danfe')
                ? _json(200, {'ok': true, 'data': {'accessKey': 'K', 'pdfBase64': 'JVBERi0='}})
                : _json(200, {'ok': true, 'data': _viewJson});
      });
      expect((await t.ds.getView(3437)).state, 'authorized');
      final xml = await t.ds.xml(3437);
      expect([xml.procNfe, xml.cancelEvent], ['<nfeProc/>', null]);
      expect(await t.ds.danfe(3437), 'JVBERi0=');
      expect(t.calls, [
        'GET /v1/nfe/invoices/3437',
        'GET /v1/nfe/invoices/3437/xml',
        'GET /v1/nfe/invoices/3437/danfe',
      ]);
    });

    test('transmitir e reconfirmar: POST sem corpo; consultar com all=true só quando pedido', () async {
      final t = _ds((req) => _json(200, {'ok': true, 'data': {'invoiceId': 5, 'changed': true, 'recorded': true}}));
      await t.ds.transmit(5);
      await t.ds.reconfirm(5);
      await t.ds.refresh(5);
      await t.ds.refresh(5, all: true);
      expect(t.calls, [
        'POST /v1/nfe/invoices/5/transmit {}',
        'POST /v1/nfe/invoices/5/reconfirm {}',
        'POST /v1/nfe/invoices/5/refresh {}',
        'POST /v1/nfe/invoices/5/refresh?all=true {}',
      ]);
    });

    test('202 (em processamento) volta como resultado, não como erro', () async {
      final t = _ds((req) => _json(202, {'ok': true, 'data': {'invoiceId': 5, 'kind': 'P', 'receipt': '411000000000001'}}));
      final r = await t.ds.transmit(5);
      expect([r.kind, r.receipt], ['P', '411000000000001']);
    });

    test('cancelar leva o motivo no corpo', () async {
      final t = _ds((req) => _json(200, {'ok': true, 'data': {'invoiceId': 5, 'state': 'cancelled'}}));
      await t.ds.cancel(5, 'Erro de digitacao no pedido');
      expect(t.calls.single, 'POST /v1/nfe/invoices/5/cancel {"reason":"Erro de digitacao no pedido"}');
    });

    test('409 e 422 chegam como Failure com o código e os campos da nfe-api', () async {
      final t = _ds((req) => req.url.path.endsWith('/transmit')
          ? _json(422, {
              'ok': false,
              'error': {'code': 'FISCAL_DOCUMENT_INVALID', 'message': 'XML fora do leiaute'},
              'fields': [{'field': 'dhEmi', 'message': 'fora da janela'}],
            })
          : _json(409, {'ok': false, 'error': {'code': 'FISCAL_NOT_AUTHORIZED', 'message': 'sem autorização'}}));
      await expectLater(
          t.ds.transmit(5), throwsA(isA<Failure>().having((f) => f.statusCode, 'status', 422)));
      await expectLater(t.ds.cancel(5, 'Erro de digitacao no pedido'),
          throwsA(isA<Failure>().having((f) => f.statusCode, 'status', 409)));
    });

    test('resposta 200 sem data não vira "nunca transmitida": falha técnica', () async {
      final t = _ds((req) => _json(200, {'ok': true}));
      await expectLater(t.ds.getView(1), throwsA(isA<Failure>()));
    });
  });

  group('selo e linha do tempo (D-NE280, pt)', () {
    test('textos do selo da NF-e', () {
      expect(nfeSealLabel(FiscalState.none), 'Sem NF-e');
      expect(nfeSealLabel(FiscalState.authorized, number: '3'), 'NF-e 3');
      expect(nfeSealLabel(FiscalState.authorized), 'Autorizada');
      expect(nfeSealLabel(FiscalState.processing), 'Em processamento no fisco');
      expect(nfeSealLabel(FiscalState.denied), 'Denegada');
      expect(nfeSealLabel(FiscalState.cancelled), 'Cancelada');
      expect(nfeSealLabel(FiscalState.rejected), 'Rejeitada');
      expect(nfeSealLabel('estado-novo'), 'Situação desconhecida');
    });

    test('homologação é sempre sinalizada no selo', () {
      expect(nfeSealLabel(FiscalState.authorized, number: '3', environment: 'H'), 'NF-e 3 · Homologação');
      expect(nfeSealLabel(FiscalState.authorized, number: '3', environment: 'P'), 'NF-e 3');
    });

    test('linha do tempo: kinds P e D têm rótulo; kind desconhecido passa cru', () {
      expect(fiscalKindLabel('P'), 'Em processamento no fisco');
      expect(fiscalKindLabel('D'), 'Denegada');
      expect(fiscalKindLabel('A'), 'Autorizada');
      expect(fiscalKindLabel('Z'), 'Z');
    });

    test('pt e en trazem as mesmas chaves forms.fiscal.*', () {
      final pt = (_load('pt')['forms'] as Map)['fiscal'] as Map;
      final en = (_load('en')['forms'] as Map)['fiscal'] as Map;
      expect(en.keys.toSet(), pt.keys.toSet());
      // as do selo e da linha do tempo (mudança 3); a seção (mudanças 4 e 5) acrescenta as dela
      expect(pt.keys.toSet(), containsAll({'nfeStateNone', 'nfeSealAuthorized', 'stateProcessing', 'stateDenied', 'kindProcessing', 'kindDenied'}));
    });
  });
}
