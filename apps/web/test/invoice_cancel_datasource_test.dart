// NFE.E1.P2 mudança 2 (T1, a parte dos contratos): o datasource comum do
// cancelamento da nota no ERP (`shared/fiscal`). O que este teste fixa:
// (1) o plano e o cancelamento falam SÓ com o setes-api, nas rotas
//     `/api/billing/*`, com o envelope `{ ok: true, data: {…} }`;
// (2) resposta fora do envelope é falha técnica (nunca "sem bloqueio");
// (3) a recusa do servidor chega inteira (status, `code` e `fields[]`);
// (4) o plano sem `orderId` leva o id pedido e o plano de OUTRO documento é
//     falha técnica (nunca autoriza ir ao fisco);
// (5) o nome do pedido (`OrderBillingCancel`) é apelido do resultado comum;
// (6) a régua comum do desfecho desconhecido trata o 409
//     `FISCAL_OUTCOME_NOT_RECORDED` como incerto (D-F238).

import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:setes_web/app/modules/orders/domain/entity/order_entity.dart' as orders;
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

const _reason = 'Cancelamento de teste em homologacao';

http.Response _json(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

/// Datasource sobre um MockClient que grava método, caminho e corpo.
({InvoiceCancelDatasource ds, List<String> calls}) _ds(http.Response Function(http.Request) answer) {
  final calls = <String>[];
  final mock = MockClient((req) async {
    calls.add('${req.method} ${req.url.path}${req.body.isEmpty ? '' : ' ${jsonDecode(req.body)}'}');
    return answer(req);
  });
  final client = ApiClient(client: mock, baseUrl: 'http://erp.local', session: ProductToken()..value = 'T');
  return (ds: InvoiceCancelDatasourceImpl(client: client), calls: calls);
}

Map<String, dynamic> _planBody({Object? orderId = 7}) => {
      'ok': true,
      'data': {
        if (orderId != null) 'orderId': orderId,
        'invoiceNumber': '6192',
        'cancellable': false,
        'blocks': [
          {
            'field': 'fiscal',
            'ref': 'NFS-e',
            'message': 'NFS-e autorizada no fisco',
            'barrier': {'kind': 'authorized', 'attempt': 1},
          },
          {
            'field': 'fiscal',
            'ref': 'NF-e',
            'message': 'NF-e autorizada no fisco',
            'barrier': {'kind': 'authorized', 'attempt': 2, 'branch': 'merchandise'},
          },
        ],
        'fiscalRecord': true,
        'effects': {'touchesCash': true, 'cashierOpen': true},
      },
    };

Future<Failure> _failureOf(Future<Object?> call) async {
  try {
    await call;
  } on Failure catch (failure) {
    return failure;
  }
  fail('a chamada devia lançar Failure');
}

void main() {
  group('o plano (GET /api/billing/:orderId/cancel-plan)', () {
    test('lê o plano na rota do documento, uma barreira por ramo', () async {
      final t = _ds((_) => _json(200, _planBody()));
      final plan = await t.ds.cancelPlan(7);
      expect(t.calls, ['GET /api/billing/7/cancel-plan']);
      expect(plan.orderId, 7);
      expect(plan.invoiceNumber, '6192');
      expect(plan.fiscalBarriers.map((b) => b.branch), [InvoiceBranch.service, InvoiceBranch.merchandise]);
      expect(plan.standing, {InvoiceBranch.service, InvoiceBranch.merchandise});
      expect(plan.cancelStep, InvoiceCancelStep.askAuthority);
      expect([plan.fiscalRecord, plan.touchesCash, plan.cashierOpen], [true, true, true]);
    });

    test('plano sem orderId leva o id pedido (nunca o documento 0)', () async {
      final t = _ds((_) => _json(200, _planBody(orderId: null)));
      expect((await t.ds.cancelPlan(7)).orderId, 7);
    });

    test('plano de OUTRO documento é falha técnica', () async {
      final t = _ds((_) => _json(200, _planBody(orderId: 8)));
      final f = await _failureOf(t.ds.cancelPlan(7));
      expect([f.code, f.supportRef], [ClientFailureCodes.invalidResponse, 'INVALID_RESPONSE · setes-api']);
    });

    test('resposta fora do envelope é falha técnica, nunca "sem bloqueio"', () async {
      for (final body in [
        <String, dynamic>{'orderId': 7, 'cancellable': true, 'blocks': <dynamic>[]},
        <String, dynamic>{'ok': true},
        <String, dynamic>{'ok': true, 'data': <dynamic>[]},
        <String, dynamic>{'ok': false, 'data': <String, dynamic>{'orderId': 7, 'cancellable': true}},
      ]) {
        final t = _ds((_) => _json(200, body));
        final f = await _failureOf(t.ds.cancelPlan(7));
        expect([f.code, f.supportRef], [ClientFailureCodes.invalidResponse, 'INVALID_RESPONSE · setes-api'],
            reason: '$body');
      }
    });

    test('403 sem CANCELAR chega como a recusa do servidor', () async {
      final t = _ds((_) => _json(403, {'ok': false, 'error': 'Sem privilégio', 'code': 'PRIVILEGE_REQUIRED'}));
      final f = await _failureOf(t.ds.cancelPlan(7));
      expect([f.statusCode, f.code, f.message], [403, 'PRIVILEGE_REQUIRED', 'Sem privilégio']);
    });
  });

  group('o cancelamento da nota (POST /api/billing/cancel)', () {
    test('manda {orderId, reason} e lê o que a API desfez', () async {
      final t = _ds((_) => _json(200, {
            'ok': true,
            'data': {
              'orderId': 7,
              'invoiceNumber': '6192',
              'event': 2,
              'checksReversed': [44, 45],
              'bankSlipsCancelled': [10],
              'releasedTitles': [1, 2, 3],
              'commissionsCompensated': 3,
            },
          }));
      final r = await t.ds.cancel(7, _reason);
      expect(t.calls, ['POST /api/billing/cancel {orderId: 7, reason: $_reason}']);
      expect(
          r,
          const InvoiceCancelResult(
              orderId: 7,
              invoiceNumber: '6192',
              event: 2,
              checksReversed: 2,
              bankSlipsCancelled: 1,
              commissionsCompensated: 3));
    });

    test('resposta fora do envelope é falha técnica, nunca "cancelada"', () async {
      final t = _ds((_) => _json(200, {'orderId': 7, 'invoiceNumber': '6192'}));
      final f = await _failureOf(t.ds.cancel(7, _reason));
      expect([f.code, f.supportRef], [ClientFailureCodes.invalidResponse, 'INVALID_RESPONSE · setes-api']);
    });

    test('409 INVOICE_CANCEL_BLOCKED chega com o code e os fields[]', () async {
      final t = _ds((_) => _json(409, {
            'ok': false,
            'error': 'A nota não pode ser cancelada',
            'code': FiscalCodes.invoiceCancelBlocked,
            'fields': [
              {'field': 'fiscal', 'message': 'NFS-e autorizada no fisco'},
              {'field': 'title', 'message': 'Título 12 baixado'},
            ],
          }));
      final f = await _failureOf(t.ds.cancel(7, _reason));
      expect([f.statusCode, f.code, f.message], [409, FiscalCodes.invoiceCancelBlocked, 'A nota não pode ser cancelada']);
      expect(f.fields.map((x) => '${x.field}: ${x.message}'), ['fiscal: NFS-e autorizada no fisco', 'title: Título 12 baixado']);
    });

    test('409 INVOICE_NOT_CANCELLABLE chega com o code (a tela relê)', () async {
      final t = _ds((_) => _json(409, {'ok': false, 'error': 'Nota já cancelada', 'code': FiscalCodes.invoiceNotCancellable}));
      final f = await _failureOf(t.ds.cancel(7, _reason));
      expect([f.statusCode, f.code], [409, FiscalCodes.invoiceNotCancellable]);
    });
  });

  group('o resultado é peça comum', () {
    test('o nome do pedido é apelido do MESMO tipo', () {
      expect(orders.OrderBillingCancel, InvoiceCancelResult);
      expect(orders.OrderBillingCancel.fromJson(const {'orderId': 7, 'invoiceNumber': '6192'}),
          const InvoiceCancelResult(orderId: 7, invoiceNumber: '6192'));
    });
  });

  group('a régua comum do desfecho desconhecido (D-F238)', () {
    test('409 FISCAL_OUTCOME_NOT_RECORDED é resultado incerto', () {
      expect(FiscalCodes.outcomeNotRecorded, 'FISCAL_OUTCOME_NOT_RECORDED');
      expect(
          isUnknownNfeOutcome(
              const Failure(message: 'resposta não gravada', statusCode: 409, code: FiscalCodes.outcomeNotRecorded)),
          isTrue);
    });

    test('a recusa do fisco e os outros 409 seguem recusa, e o que já era incerto segue incerto', () {
      for (final code in ['FISCAL_CANCEL_REFUSED', 'FISCAL_NOT_AUTHORIZED', 'FISCAL_CANCEL_IN_FLIGHT', FiscalCodes.cutoverPending]) {
        expect(isUnknownNfeOutcome(Failure(message: 'x', statusCode: 409, code: code)), isFalse, reason: code);
      }
      for (final f in const [
        NetworkFailure(),
        Failure(message: 'x', statusCode: 502, code: FiscalCodes.authorityUnknown),
        Failure(message: 'x', statusCode: 503, code: FiscalCodes.authorityUnavailable),
        Failure(message: 'x', statusCode: 409, code: FiscalCodes.resourceBusy),
        Failure(message: 'x', statusCode: 500),
        Failure(message: 'x', statusCode: 504),
      ]) {
        expect(isUnknownNfeOutcome(f), isTrue, reason: '${f.statusCode} ${f.code}');
      }
    });
  });
}
