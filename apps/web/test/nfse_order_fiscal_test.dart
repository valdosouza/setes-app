// NFE.E1.P1 mudança 4b (T3, a parte que se prova sem o fisco; D-F235,
// Q-NFE-P1-5): a NFS-e no pedido com serviço, pela peça comum de
// `shared/fiscal`. O que este teste fixa:
// (1) a voz da NFS-e mora em shared/fiscal e os nomes da OS são apelidos do
//     MESMO tipo (a OS lê a mesma voz que o pedido);
// (2) o datasource fala com a nfse-api (`/v1/nfse/invoices/{id do pedido}`),
//     com o envelope estrito;
// (3) cada ato trava, entrega o desfecho e relê; o desfecho desconhecido de um
//     ATO avisa e manda consultar; nas leituras a falha é comum;
// (4) a seção: botões pelo `state` do servidor e pelo privilégio que a página
//     passa; SEM os callbacks do cancelar não há cancelar nenhum, e o
//     cancelamento no fisco e a substituição são só DITOS (como nasceu na
//     NFE.E1.P1 — Valdo, 2026-12-05, "Sim, sem o cancelar");
// (5) o pedido misto mostra os dois documentos, "No fisco — NF-e" e "No fisco
//     — NFS-e", e a página só põe a NFS-e no pedido faturado com serviço;
// (6) NFE.E1.P2 mudança 5 (Q-NFE-P2-1, P2-2): COM os callbacks da página a
//     seção ganha "Cancelar NFS-e no fisco" (só na autorizada) e "Aplicar o
//     cancelamento na nota" (o fisco cancelou e a nota não); o painel entrega
//     o clique e NÃO vai ao fisco; no pedido misto a pendência aparece nas
//     duas views, cada uma com o botão do seu documento.

import 'dart:async';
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
import 'package:setes_web/app/modules/service_orders/domain/entity/service_order_fiscal_entity.dart' as os;
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

http.Response _json(int status, Map<String, dynamic> body) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'});

/// Datasource sobre um MockClient que grava (método e caminho).
({NfseDatasource ds, List<String> calls}) _ds(http.Response Function(http.Request) answer) {
  final calls = <String>[];
  final mock = MockClient((req) async {
    calls.add('${req.method} ${req.url.path}');
    return answer(req);
  });
  final client = NfseApiClient(client: mock, baseUrl: 'http://nfse.local', session: ProductToken()..value = 'T');
  return (ds: NfseDatasourceImpl(client: client), calls: calls);
}

const _authorized = NfseFiscalView(
  state: NfseState.authorized,
  currentAttempt: 1,
  transmissions: [
    NfseTransmission(
        attempt: 1,
        environment: 'P',
        lastKind: 'A',
        lastCode: '100',
        nfseNumber: '812',
        accessKey: '41069022212345678000199000000000081226120000000001'),
  ],
  events: [NfseEvent(attempt: 1, event: 1, kind: 'A', authorityCode: '100', source: 'P')],
  xmlAvailable: true,
  danfseAvailable: true,
);

/// Datasource falso: cada ato devolve o que o teste puser (valor ou Failure).
class _FakeNfse implements NfseDatasource {
  final calls = <String>[];
  Object view = const NfseFiscalView();
  Object? transmitAnswer;
  Object? refreshAnswer;
  Object? cancelAnswer;
  Object? xmlAnswer;
  Object? danfseAnswer;
  Completer<void>? gate;

  T _answer<T>(Object? a) {
    if (a is Failure) throw a;
    return a as T;
  }

  @override
  Future<NfseFiscalView> getView(int invoiceId) async {
    calls.add('view $invoiceId');
    return _answer(view);
  }

  @override
  Future<NfseTransmitResult> transmit(int invoiceId) async {
    calls.add('transmit $invoiceId');
    if (gate != null) await gate!.future;
    return _answer(transmitAnswer);
  }

  @override
  Future<NfseRefreshResult> refresh(int invoiceId) async {
    calls.add('refresh $invoiceId');
    return _answer(refreshAnswer);
  }

  @override
  Future<NfseCancelResult> cancel(int invoiceId, String reason) async {
    calls.add('cancel $invoiceId $reason');
    return _answer(cancelAnswer);
  }

  @override
  Future<String> xml(int invoiceId) async {
    calls.add('xml $invoiceId');
    return _answer(xmlAnswer);
  }

  @override
  Future<String> danfse(int invoiceId) async {
    calls.add('danfse $invoiceId');
    return _answer(danfseAnswer);
  }
}

({_FakeNfse ds, NfseFiscalCubit cubit, List<NfseFiscalOutcome> out}) _make() {
  final ds = _FakeNfse();
  final cubit = NfseFiscalCubit(datasource: ds, invoiceId: 77);
  final out = <NfseFiscalOutcome>[];
  cubit.outcomes.listen(out.add);
  return (ds: ds, cubit: cubit, out: out);
}

Future<List<String>> _pump(
  WidgetTester tester,
  NfseFiscalState state, {
  bool canTransmit = true,
  bool canConsult = true,
  bool documentCancelled = false,
  bool withCancel = false,
  bool withApply = false,
}) async {
  final calls = <String>[];
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: NfseFiscalSection(
          state: state,
          documentCancelled: documentCancelled,
          canTransmit: canTransmit,
          canConsult: canConsult,
          onTransmit: () => calls.add('transmit'),
          onRefresh: () => calls.add('refresh'),
          onXml: () => calls.add('xml'),
          onDanfse: () => calls.add('danfse'),
          onCancelAtAuthority: withCancel ? () => calls.add('cancel') : null,
          onApplyLocalCancel: withApply ? () => calls.add('apply') : null,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  setUpAll(() {
    Localization.load(const Locale('pt'), translations: Translations(_load('pt')));
  });

  group('a voz da NFS-e é peça comum', () {
    test('os nomes da OS são apelidos dos tipos de shared/fiscal', () {
      expect(os.ServiceOrderFiscalView, NfseFiscalView);
      expect(os.ServiceOrderFiscalTransmission, NfseTransmission);
      expect(os.ServiceOrderFiscalEvent, NfseEvent);
      expect(os.ServiceOrderFiscalSubstitution, NfseSubstitution);
      expect(os.ServiceOrderTransmitResult, NfseTransmitResult);
      expect(os.ServiceOrderFiscalRefreshResult, NfseRefreshResult);
      expect(const os.ServiceOrderFiscalView(state: NfseState.none), const NfseFiscalView());
    });

    test('a view lê a tentativa vigente pelo número do servidor', () {
      final v = NfseFiscalView.fromJson({
        'state': 'authorized',
        'currentAttempt': 1,
        'transmissions': [
          {'attempt': 1, 'nfseNumber': '812', 'lastKind': 'A'},
          {'attempt': 2, 'lastKind': 'R'},
        ],
        'events': [
          {'attempt': 1, 'event': 1, 'kind': 'A'}
        ],
        'danfseAvailable': true,
      });
      expect(v.current?.nfseNumber, '812');
      expect(v.events.single.kind, 'A');
      expect(v.danfseAvailable, isTrue);
      expect(v.canTransmitState, isFalse);
    });

    test('o selo da NFS-e mora em shared/fiscal (fiscalSealLabel)', () {
      expect(fiscalSealLabel(NfseState.authorized, nfseNumber: '812'), 'NFS-e 812');
      expect(fiscalSealLabel(NfseState.authorized, nfseNumber: '812', environment: 'H'), 'NFS-e 812 · Homologação');
    });
  });

  group('datasource (nfse-api, id do pedido)', () {
    test('lê, transmite, consulta, XML e DANFSe nas rotas da nota', () async {
      final t = _ds((req) => switch (req.url.path) {
            '/v1/nfse/invoices/77' => _json(200, {
                'ok': true,
                'data': {'state': 'none'}
              }),
            '/v1/nfse/invoices/77/transmit' => _json(201, {
                'ok': true,
                'data': {'invoiceId': 77, 'attempt': 1, 'accessKey': 'K'}
              }),
            '/v1/nfse/invoices/77/refresh' => _json(200, {
                'ok': true,
                'data': {'changed': true, 'kind': 'A', 'accessKey': 'K'}
              }),
            '/v1/nfse/invoices/77/xml' => _json(200, {
                'ok': true,
                'data': {'xml': '<NFSe/>'}
              }),
            _ => _json(200, {
                'ok': true,
                'data': {'pdfBase64': 'JVBERi0='}
              }),
          });
      expect((await t.ds.getView(77)).state, NfseState.none);
      expect((await t.ds.transmit(77)).accessKey, 'K');
      expect((await t.ds.refresh(77)).changed, isTrue);
      expect(await t.ds.xml(77), '<NFSe/>');
      expect(await t.ds.danfse(77), 'JVBERi0=');
      expect(t.calls, [
        'GET /v1/nfse/invoices/77',
        'POST /v1/nfse/invoices/77/transmit',
        'POST /v1/nfse/invoices/77/refresh',
        'GET /v1/nfse/invoices/77/xml',
        'GET /v1/nfse/invoices/77/danfse',
      ]);
    });

    test('resposta fora do envelope é falha técnica, nunca "não transmitida"', () async {
      final t = _ds((_) => _json(200, {'state': 'none'}));
      await expectLater(t.ds.getView(77), throwsA(isA<Failure>()));
    });

    // NFE.E1.P2 (mudança 2): o cancelar NO FISCO entra no datasource comum —
    // quem o chama é a saga do cancelamento da nota, nunca a seção
    test('cancelar no fisco: POST …/cancel com {reason}; lê o atAuthority e os avisos', () async {
      final bodies = <Object?>[];
      final t = _ds((req) {
        bodies.add(jsonDecode(req.body));
        return _json(200, {
          'ok': true,
          'data': {
            'invoiceId': 7,
            'attempt': 1,
            'atAuthority': true,
            'warnings': ['Cancelamento fora do prazo do município', ''],
            'nextStep': 'billing-cancel',
          }
        });
      });
      final r = await t.ds.cancel(7, 'Cancelamento de teste em homologacao');
      expect(t.calls, ['POST /v1/nfse/invoices/7/cancel']);
      expect(bodies, [
        {'reason': 'Cancelamento de teste em homologacao'}
      ]);
      expect(r, const NfseCancelResult(invoiceId: 7, warnings: ['Cancelamento fora do prazo do município']));

      final again = _ds((_) => _json(200, {
            'ok': true,
            'data': {'invoiceId': 7, 'atAuthority': false}
          }));
      expect((await again.ds.cancel(7, 'x')).atAuthority, isFalse, reason: 'a voz C já existia (idempotente)');
    });

    test('cancelar no fisco: a recusa chega com o code; resposta fora do envelope é falha técnica', () async {
      final refused = _ds((_) => _json(409, {'ok': false, 'error': 'O fisco recusou', 'code': 'FISCAL_CANCEL_REFUSED'}));
      await expectLater(
          refused.ds.cancel(7, 'motivo'),
          throwsA(isA<Failure>()
              .having((f) => f.statusCode, 'status', 409)
              .having((f) => f.code, 'code', 'FISCAL_CANCEL_REFUSED')
              .having(isUnknownNfeOutcome, 'desfecho desconhecido', isFalse)));

      // D-F238: o fisco respondeu e a resposta não foi gravada — resultado incerto
      final notRecorded = _ds((_) =>
          _json(409, {'ok': false, 'error': 'Resposta do fisco não gravada', 'code': 'FISCAL_OUTCOME_NOT_RECORDED'}));
      await expectLater(
          notRecorded.ds.cancel(7, 'motivo'),
          throwsA(isA<Failure>()
              .having((f) => f.code, 'code', FiscalCodes.outcomeNotRecorded)
              .having(isUnknownNfeOutcome, 'desfecho desconhecido', isTrue)));

      final torn = _ds((_) => _json(200, {'invoiceId': 7, 'atAuthority': true}));
      await expectLater(
          torn.ds.cancel(7, 'motivo'),
          throwsA(isA<Failure>().having((f) => f.code, 'code', ClientFailureCodes.invalidResponse)));
    });
  });

  group('cubit', () {
    test('lê a voz ao abrir; falha = indisponível', () async {
      final ok = _make()..ds.view = _authorized;
      await ok.cubit.load();
      expect(ok.cubit.state.view, _authorized);
      final ko = _make()..ds.view = const Failure(message: 'fora', statusCode: 503);
      await ko.cubit.load();
      expect(ko.cubit.state.view, isNull);
      expect(ko.cubit.state.failure?.statusCode, 503);
    });

    test('transmitir autorizada: frase com a chave e relê a voz', () async {
      final t = _make()..ds.transmitAnswer = const NfseTransmitResult(invoiceId: 77, attempt: 1, accessKey: 'K');
      await t.cubit.transmit();
      await Future<void>.delayed(Duration.zero);
      expect(t.ds.calls, ['transmit 77', 'view 77']);
      expect(t.out, [
        const NfseFiscalSucceeded('forms.serviceOrder.fiscalAuthorized', args: ['K'])
      ]);
      expect(t.cubit.state.busy, isFalse);
    });

    test('desfecho desconhecido de um ATO avisa e manda consultar; recusa vai inteira', () async {
      final unknown = _make()
        ..ds.transmitAnswer = const Failure(message: 'fisco fora', statusCode: 503, code: 'FISCAL_AUTHORITY_UNAVAILABLE');
      await unknown.cubit.transmit();
      await Future<void>.delayed(Duration.zero);
      expect(unknown.out.single, isA<NfseFiscalNotice>());
      expect((unknown.out.single as NfseFiscalNotice).messageKey, 'forms.serviceOrder.fiscalOutcomeUnknown');

      const refused = Failure(message: 'E0014', statusCode: 422, code: 'FISCAL_DPS_REJECTED');
      final rejected = _make()..ds.transmitAnswer = refused;
      await rejected.cubit.transmit();
      await Future<void>.delayed(Duration.zero);
      expect(rejected.out, [const NfseFiscalFailed(refused)]);
    });

    // NFE.E1.P2 (mudança 2; D-F238): o 409 FISCAL_OUTCOME_NOT_RECORDED é
    // resultado INCERTO — a régua comum o trata como o fisco fora do ar
    test('409 FISCAL_OUTCOME_NOT_RECORDED num ATO avisa e manda consultar, nunca falha comum', () async {
      const notRecorded =
          Failure(message: 'Resposta do fisco não gravada', statusCode: 409, code: FiscalCodes.outcomeNotRecorded);
      for (final act in ['transmit', 'refresh']) {
        final t = _make()
          ..ds.transmitAnswer = notRecorded
          ..ds.refreshAnswer = notRecorded;
        await (act == 'transmit' ? t.cubit.transmit() : t.cubit.refresh());
        await Future<void>.delayed(Duration.zero);
        expect(t.out.single, isA<NfseFiscalNotice>(), reason: act);
        expect((t.out.single as NfseFiscalNotice).messageKey, 'forms.serviceOrder.fiscalOutcomeUnknown', reason: act);
        expect((t.out.single as NfseFiscalNotice).detail, 'Resposta do fisco não gravada', reason: act);
        expect(t.ds.calls, ['$act 77', 'view 77'], reason: 'relê a voz depois do ato');
      }

      // nas LEITURAS a falha segue comum
      final read = _make()..ds.xmlAnswer = notRecorded;
      await read.cubit.xml();
      await Future<void>.delayed(Duration.zero);
      expect(read.out, [const NfseFiscalFailed(notRecorded)]);
    });

    test('consultar: sem novidade, autorizada ou novidade', () async {
      for (final (answer, key) in [
        (const NfseRefreshResult(), 'forms.serviceOrder.fiscalRefreshUnchanged'),
        (const NfseRefreshResult(changed: true, kind: 'A', accessKey: 'K'), 'forms.serviceOrder.fiscalAuthorized'),
        (const NfseRefreshResult(changed: true, kind: 'R'), 'forms.serviceOrder.fiscalRefreshChanged'),
      ]) {
        final t = _make()..ds.refreshAnswer = answer;
        await t.cubit.refresh();
        await Future<void>.delayed(Duration.zero);
        expect((t.out.single as NfseFiscalSucceeded).messageKey, key);
        expect(t.ds.calls, ['refresh 77', 'view 77']);
      }
    });

    test('XML e DANFSe abrem; a falha da leitura é comum (nunca "em voo")', () async {
      final t = _make()
        ..ds.xmlAnswer = '<NFSe/>'
        ..ds.danfseAnswer = const Failure(message: 'gateway', statusCode: 502);
      await t.cubit.xml();
      await t.cubit.danfse();
      await Future<void>.delayed(Duration.zero);
      expect(t.out.first, const NfseFiscalXmlReady('<NFSe/>'));
      expect(t.out.last, isA<NfseFiscalFailed>());
    });

    test('um ato por vez: o 2º clique é ignorado', () async {
      final t = _make()
        ..ds.gate = Completer<void>()
        ..ds.transmitAnswer = const NfseTransmitResult(invoiceId: 77);
      final first = t.cubit.transmit();
      await Future<void>.delayed(Duration.zero);
      await t.cubit.transmit();
      t.ds.gate!.complete();
      await first;
      expect(t.ds.calls.where((c) => c.startsWith('transmit')), hasLength(1));
    });
  });

  group('seção', () {
    testWidgets('nunca transmitida: "ainda não transmitida" e Transmitir; sem Consultar', (tester) async {
      final calls = await _pump(tester, const NfseFiscalState(view: NfseFiscalView()));
      expect(find.text('No fisco — NFS-e'), findsOneWidget);
      expect(find.text('NFS-e ainda não transmitida ao fisco'), findsOneWidget);
      expect(find.text('Consultar'), findsNothing);
      await tester.tap(find.text('Transmitir'));
      expect(calls, ['transmit']);
    });

    testWidgets('autorizada: situação, número, chave, Consultar, XML, DANFSe — e nenhum cancelar', (tester) async {
      final calls = await _pump(tester, const NfseFiscalState(view: _authorized));
      expect(find.text('Situação: Autorizada 100'), findsOneWidget);
      expect(find.text('Número da NFS-e'), findsOneWidget);
      expect(find.text('Chave de Acesso da NFS-e'), findsOneWidget);
      expect(find.text('Voz do fisco'), findsOneWidget);
      expect(find.text('Transmitir'), findsNothing);
      expect(find.textContaining('Cancelar'), findsNothing);
      await tester.tap(find.text('Consultar'));
      await tester.tap(find.text('XML'));
      await tester.tap(find.text('DANFSe'));
      expect(calls, ['refresh', 'xml', 'danfse']);
    });

    testWidgets('sem TRANSMITIR nem CONSULTAR na interface: sem os dois botões', (tester) async {
      await _pump(tester, const NfseFiscalState(view: NfseFiscalView()), canTransmit: false);
      expect(find.text('Transmitir'), findsNothing);
      await _pump(tester, const NfseFiscalState(view: _authorized), canConsult: false);
      expect(find.text('Consultar'), findsNothing);
      expect(find.text('DANFSe'), findsOneWidget);
    });

    testWidgets('pedido com a nota cancelada: não transmite', (tester) async {
      await _pump(tester, const NfseFiscalState(view: NfseFiscalView(state: NfseState.rejected)),
          documentCancelled: true);
      expect(find.text('Transmitir'), findsNothing);
    });

    testWidgets('cancelada no fisco sem a nota, e substituída: ditas, sem ação', (tester) async {
      await _pump(
          tester,
          const NfseFiscalState(
              view: NfseFiscalView(
                  state: NfseState.cancelled,
                  currentAttempt: 1,
                  transmissions: [NfseTransmission(attempt: 1)],
                  localCancelPending: true,
                  substitution: NfseSubstitution(substituteAccessKey: 'S'))));
      expect(find.text('A NFS-e foi cancelada no fisco, mas a nota ainda não foi cancelada no sistema.'), findsOneWidget);
      expect(find.text('NFS-e SUBSTITUÍDA no fisco (e105102).'), findsOneWidget);
      expect(find.textContaining('Aplicar'), findsNothing);
      expect(find.textContaining('Manter'), findsNothing);
    });

    testWidgets('voz indisponível é dita como tal, sem botões', (tester) async {
      await _pump(tester, const NfseFiscalState(failure: Failure(message: 'fora do ar', statusCode: 503)));
      expect(find.text('Situação fiscal indisponível: fora do ar'), findsOneWidget);
      expect(find.text('Transmitir'), findsNothing);
    });
  });

  // NFE.E1.P2 mudança 5 (Q-NFE-P2-1, P2-2): os botões do cancelar, por callback
  group('seção: os botões do cancelar (NFE.E1.P2)', () {
    const pending = NfseFiscalView(
        state: NfseState.cancelled,
        currentAttempt: 1,
        transmissions: [NfseTransmission(attempt: 1)],
        localCancelPending: true);

    testWidgets('autorizada, com o callback da página: "Cancelar NFS-e no fisco" entrega o clique', (tester) async {
      final calls = await _pump(tester, const NfseFiscalState(view: _authorized), withCancel: true, withApply: true);
      expect(find.text('Aplicar o cancelamento na nota'), findsNothing);
      await tester.tap(find.text('Cancelar NFS-e no fisco'));
      expect(calls, ['cancel']);
    });

    testWidgets('só na autorizada: nunca transmitida, rejeitada e cancelada não têm o botão', (tester) async {
      for (final view in const [
        NfseFiscalView(),
        NfseFiscalView(state: NfseState.rejected, currentAttempt: 1, transmissions: [NfseTransmission(attempt: 1)]),
        pending,
      ]) {
        await _pump(tester, NfseFiscalState(view: view), withCancel: true, withApply: true);
        expect(find.text('Cancelar NFS-e no fisco'), findsNothing, reason: view.state);
      }
    });

    testWidgets('o fisco cancelou e a nota não: a pendência diz o que fazer e "Aplicar o cancelamento na nota"',
        (tester) async {
      final calls = await _pump(tester, const NfseFiscalState(view: pending), withCancel: true, withApply: true);
      expect(
          find.text('A NFS-e foi cancelada no fisco, mas a nota ainda não foi cancelada no sistema. '
              'Use "Aplicar o cancelamento na nota".'),
          findsOneWidget);
      await tester.tap(find.text('Aplicar o cancelamento na nota'));
      expect(calls, ['apply']);
    });

    testWidgets('pedido com a nota já cancelada: nenhum dos dois botões', (tester) async {
      await _pump(tester, const NfseFiscalState(view: _authorized),
          withCancel: true, withApply: true, documentCancelled: true);
      expect(find.text('Cancelar NFS-e no fisco'), findsNothing);
      await _pump(tester, const NfseFiscalState(view: pending),
          withCancel: true, withApply: true, documentCancelled: true);
      expect(find.text('Aplicar o cancelamento na nota'), findsNothing);
      expect(find.textContaining('A NFS-e foi cancelada no fisco'), findsNothing);
    });

    testWidgets('o PAINEL entrega o clique à página e não vai ao fisco (o cancelar é da saga)', (tester) async {
      final ds = _FakeNfse()..view = _authorized;
      final clicks = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: NfseFiscalPanel(
              invoiceId: 77,
              datasource: ds,
              onCancelAtAuthority: () => clicks.add('cancel'),
              onApplyLocalCancel: () => clicks.add('apply'),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancelar NFS-e no fisco'));
      await tester.pumpAndSettle();

      expect(clicks, ['cancel']);
      expect(ds.calls, ['view 77'], reason: 'nenhum cancel na nfse-api: quem cancela é a saga, depois do plano');
    });

    testWidgets('o PAINEL sem os callbacks (interface sem CANCELAR): nenhum cancelar', (tester) async {
      final ds = _FakeNfse()..view = _authorized;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: NfseFiscalPanel(invoiceId: 77, datasource: ds))),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Cancelar'), findsNothing);
    });
  });

  group('pedido misto: os dois documentos', () {
    // NFE.E1.P2 mudança 5: a pendência nas DUAS views, cada painel com o botão
    // do seu documento (a ordem entre os botões é livre — Q-NFE-P2-5)
    const nfeNumber = [NfeTransmission(attempt: 1, environment: 'H', number: '5')];
    const nfeAuthorized = NfeFiscalView(state: FiscalState.authorized, currentAttempt: 1, transmissions: nfeNumber);
    const nfePending = NfeFiscalView(
        state: FiscalState.cancelled, currentAttempt: 1, transmissions: nfeNumber, localCancelPending: true);
    const nfsePending = NfseFiscalView(
        state: NfseState.cancelled,
        currentAttempt: 1,
        transmissions: [NfseTransmission(attempt: 1)],
        localCancelPending: true);
    const nfePendingText = 'A NF-e foi cancelada no fisco, mas a nota ainda não foi cancelada no sistema.';
    const nfsePendingText = 'A NFS-e foi cancelada no fisco, mas a nota ainda não foi cancelada no sistema.';
    const useApply = ' Use "Aplicar o cancelamento na nota".';

    /// As duas seções do pedido misto, com (ou sem) os callbacks do CANCELAR.
    Future<List<String>> pumpBoth(WidgetTester tester,
        {required NfeFiscalView nfe, required NfseFiscalView nfse, bool canCancel = true}) async {
      final calls = <String>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [
              NfeFiscalSection(
                titleKey: 'forms.fiscal.sectionNfe',
                today: DateTime(2026, 12, 8),
                state: NfeFiscalState(view: nfe),
                onCancelAtAuthority: canCancel ? () => calls.add('nfe:cancel') : null,
                onApplyLocalCancel: canCancel ? () => calls.add('nfe:apply') : null,
              ),
              NfseFiscalSection(
                state: NfseFiscalState(view: nfse),
                onCancelAtAuthority: canCancel ? () => calls.add('nfse:cancel') : null,
                onApplyLocalCancel: canCancel ? () => calls.add('nfse:apply') : null,
              ),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      return calls;
    }

    Future<void> tap(WidgetTester tester, String label) async {
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
    }

    testWidgets('NF-e cancelada no fisco e NFS-e autorizada: a NF-e diz a pendência e a NFS-e mostra o botão dela',
        (tester) async {
      final calls = await pumpBoth(tester, nfe: nfePending, nfse: _authorized);
      expect(find.text('$nfePendingText$useApply'), findsOneWidget);
      expect(find.text('Cancelar NF-e no fisco'), findsNothing);
      expect(find.text('Aplicar o cancelamento na nota'), findsOneWidget);
      await tap(tester, 'Cancelar NFS-e no fisco');
      await tap(tester, 'Aplicar o cancelamento na nota');
      expect(calls, ['nfse:cancel', 'nfe:apply']);
    });

    testWidgets('o inverso — NFS-e cancelada no fisco e NF-e autorizada: a NFS-e diz a pendência e a NF-e, o botão',
        (tester) async {
      final calls = await pumpBoth(tester, nfe: nfeAuthorized, nfse: nfsePending);
      expect(find.text('$nfsePendingText$useApply'), findsOneWidget);
      expect(find.text('Cancelar NFS-e no fisco'), findsNothing);
      expect(find.text('Aplicar o cancelamento na nota'), findsOneWidget);
      await tap(tester, 'Cancelar NF-e no fisco');
      await tap(tester, 'Aplicar o cancelamento na nota');
      expect(calls, ['nfe:cancel', 'nfse:apply']);
    });

    testWidgets('as duas canceladas no fisco e a nota de pé: a pendência nas DUAS views, cada uma com o "Aplicar"',
        (tester) async {
      await pumpBoth(tester, nfe: nfePending, nfse: nfsePending);
      expect(find.text('$nfePendingText$useApply'), findsOneWidget);
      expect(find.text('$nfsePendingText$useApply'), findsOneWidget);
      expect(find.text('Aplicar o cancelamento na nota'), findsNWidgets(2));
      expect(find.textContaining('Cancelar N'), findsNothing);
    });

    testWidgets('sem CANCELAR na interface: nenhum botão do cancelar; a pendência só é dita', (tester) async {
      await pumpBoth(tester, nfe: nfeAuthorized, nfse: _authorized, canCancel: false);
      expect(find.textContaining('Cancelar'), findsNothing);
      await pumpBoth(tester, nfe: nfePending, nfse: nfsePending, canCancel: false);
      expect(find.textContaining('Aplicar'), findsNothing);
      expect(find.text(nfePendingText), findsOneWidget);
      expect(find.text(nfsePendingText), findsOneWidget);
    });

    testWidgets('"No fisco — NF-e" e "No fisco — NFS-e", cada um com o seu selo', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Column(children: [
              NfeFiscalSection(
                titleKey: 'forms.fiscal.sectionNfe',
                today: DateTime(2026, 12, 5),
                state: const NfeFiscalState(
                    view: NfeFiscalView(
                        state: FiscalState.authorized,
                        currentAttempt: 1,
                        transmissions: [NfeTransmission(attempt: 1, environment: 'P', number: '3437')])),
              ),
              const NfseFiscalSection(state: NfseFiscalState(view: _authorized)),
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.text('No fisco — NF-e'), findsOneWidget);
      expect(find.text('No fisco — NFS-e'), findsOneWidget);
      expect(find.text('NF-e 3437'), findsOneWidget);
      expect(find.text('Situação: Autorizada 100'), findsOneWidget);
    });

    // NFE.E1.P2 mudança 5 (Q-NFE-P2-1, P2-2): até aqui a página não dava nenhum
    // cancelar à NFS-e; agora dá os dois botões, por callback e só com CANCELAR
    test('a página põe a NFS-e só no pedido faturado com serviço; os botões do cancelar, só com CANCELAR', () {
      final src = File('lib/app/modules/orders/presentation/page/order_page.dart').readAsStringSync();
      final start = src.indexOf('NfseFiscalPanel(');
      expect(start, greaterThan(0));
      expect(src.substring(start - 80, start), contains('if (!order.isOpen && order.hasService)'));
      final block = src.substring(start, src.indexOf(RegExp(r'\n {14}\),'), start));
      expect(block, contains("canTransmit: CurrentInterface.can('TRANSMITIR')"));
      expect(block, contains("canConsult: CurrentInterface.can('CONSULTAR')"));
      expect(
          block,
          contains(
              "CurrentInterface.can('CANCELAR') ? () => onCancelAtAuthority(InvoiceBranch.service) : null"));
      expect(block, contains("onApplyLocalCancel: CurrentInterface.can('CANCELAR') ? onCancelInvoice : null"));
      expect("CurrentInterface.can('CANCELAR')".allMatches(block), hasLength(2));
      expect(src, contains("titleKey: order.hasService ? 'forms.fiscal.sectionNfe'"));
    });
  });
}
