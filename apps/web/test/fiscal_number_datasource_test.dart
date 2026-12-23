// NFE.E1.P7 mudança 1 (T1, a parte do contrato): o datasource do AVISO ao ERP
// depois de cada ação da NF-e no fisco (D-NE302). O que este teste fixa:
// (1) o aviso fala SÓ com o setes-api, em `POST /api/billing/:id/fiscal-number`,
//     com o corpo `{}` e o envelope `{ ok: true, data: {…} }`;
// (2) número e situação nulos (o fisco ainda não registrou) chegam nulos;
// (3) resposta fora do envelope é falha técnica; a recusa do servidor chega
//     inteira (status e `code`) — o datasource LANÇA;
// (4) o aviso das peças (`notifyErpFiscalNumber`) engole a falha, não espera
//     além do tempo-limite e, sem datasource, não faz nada;
// (5) a rota existe no setes-api (cerca; pula sem a pasta).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

http.Response _json(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

/// Datasource sobre um MockClient que grava método, caminho e corpo.
({FiscalNumberDatasource ds, List<String> calls}) _ds(http.Response Function(http.Request) answer) {
  final calls = <String>[];
  final mock = MockClient((req) async {
    calls.add('${req.method} ${req.url.path}${req.body.isEmpty ? '' : ' ${jsonDecode(req.body)}'}');
    return answer(req);
  });
  final client = ApiClient(client: mock, baseUrl: 'http://erp.local', session: ProductToken()..value = 'T');
  return (ds: FiscalNumberDatasourceImpl(client: client), calls: calls);
}

Future<Failure> _failureOf(Future<Object?> call) async {
  try {
    await call;
  } on Failure catch (failure) {
    return failure;
  }
  fail('a chamada devia lançar Failure');
}

/// Falso do datasource para o aviso das peças.
class _Fake implements FiscalNumberDatasource {
  _Fake(this.answer);
  final Future<FiscalNumberResult> Function() answer;
  final calls = <int>[];

  @override
  Future<FiscalNumberResult> copy(int orderId) {
    calls.add(orderId);
    return answer();
  }
}

void main() {
  group('o aviso (POST /api/billing/:orderId/fiscal-number)', () {
    test('(a)(b) chama a rota com o corpo {} e lê a cópia do envelope', () async {
      final t = _ds((_) => _json(200, {
            'ok': true,
            'data': {'orderId': 7, 'invoiceNumber': '123', 'situation': 'authorized', 'billsRenumbered': 2},
          }));
      final result = await t.ds.copy(7);
      expect(t.calls, ['POST /api/billing/7/fiscal-number {}']);
      expect(result,
          const FiscalNumberResult(orderId: 7, invoiceNumber: '123', situation: 'authorized', billsRenumbered: 2));
    });

    test('(c) o fisco ainda não registrou: número e situação nulos', () async {
      final t = _ds((_) => _json(200, {
            'ok': true,
            'data': {'orderId': 7, 'invoiceNumber': null, 'situation': null, 'billsRenumbered': 0},
          }));
      final result = await t.ds.copy(7);
      expect(result.invoiceNumber, isNull);
      expect(result.situation, isNull);
      expect(result.billsRenumbered, 0);
    });

    test('(d) resposta fora do envelope é falha técnica', () async {
      final semOk = _ds((_) => _json(200, {
            'data': {'orderId': 7},
          }));
      expect((await _failureOf(semOk.ds.copy(7))).code, ClientFailureCodes.invalidResponse);
      final semData = _ds((_) => _json(200, {'ok': true}));
      expect((await _failureOf(semData.ds.copy(7))).code, ClientFailureCodes.invalidResponse);
    });

    test('(e) a recusa do servidor chega como veio (409 e 503)', () async {
      final conflict =
          _ds((_) => _json(409, {'error': 'número em conflito', 'code': 'INVOICE_NUMBER_CONFLICT'}));
      final f409 = await _failureOf(conflict.ds.copy(7));
      expect(f409.statusCode, 409);
      expect(f409.code, 'INVOICE_NUMBER_CONFLICT');
      final voice = _ds((_) => _json(503, {'error': 'voz ilegível', 'code': 'FISCAL_VOICE_UNAVAILABLE'}));
      final f503 = await _failureOf(voice.ds.copy(7));
      expect(f503.statusCode, 503);
      expect(f503.code, 'FISCAL_VOICE_UNAVAILABLE');
    });
  });

  group('o aviso das peças (notifyErpFiscalNumber)', () {
    test('chama a cópia da nota', () async {
      final fake = _Fake(() async => const FiscalNumberResult(orderId: 7));
      await notifyErpFiscalNumber(fake, 7);
      expect(fake.calls, [7]);
    });

    test('engole a falha da cópia', () async {
      final fake = _Fake(() async => throw const Failure(message: 'x', statusCode: 409, code: 'INVOICE_NUMBER_CONFLICT'));
      await notifyErpFiscalNumber(fake, 7);
      expect(fake.calls, [7]);
    });

    test('sem datasource não faz nada', () async {
      await notifyErpFiscalNumber(null, 7);
    });

    test('não espera além do tempo-limite', () {
      fakeAsync((async) {
        final never = Completer<FiscalNumberResult>();
        final fake = _Fake(() => never.future);
        var done = false;
        notifyErpFiscalNumber(fake, 7).then((_) => done = true);
        async.elapse(fiscalNumberNoticeTimeout - const Duration(seconds: 1));
        expect(done, isFalse);
        async.elapse(const Duration(seconds: 2));
        expect(done, isTrue);
      });
    });
  });

  // (f) Cerca da rota: o caminho que o app chama existe no setes-api.
  group('cerca: a rota do aviso existe no setes-api', () {
    final setesApiDir = Directory(Platform.environment['SETES_API_DIR'] ?? '../../../setes-api');
    test('billing.routes.ts tem o POST /:orderId/fiscal-number', () {
      final routes = File('${setesApiDir.path}/src/modules/billing/billing.routes.ts').readAsStringSync();
      expect(routes, contains("router.post('/:orderId/fiscal-number'"));
    }, skip: setesApiDir.existsSync() ? false : 'setes-api ausente (defina SETES_API_DIR)');
  });
}
