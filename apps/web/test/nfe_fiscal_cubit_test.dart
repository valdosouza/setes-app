// NFE.E1.P1 mudanças 4 e 5 (T2, a parte que se prova sem o fisco): os atos do
// "No fisco" da NF-e, comuns ao pedido e à devolução. O que este teste fixa:
// (1) cada ato trava (um por vez), entrega o desfecho e RELÊ a voz do servidor;
// (2) o desfecho desconhecido de um ATO (rede, 503 do fisco, RESOURCE_BUSY…)
//     nunca vira "não aconteceu": avisa e manda consultar; nas leituras (XML,
//     DANFE) a falha é comum;
// (3) 217 na consulta oferece o "Reconferir" (D-NE235), que some depois dele;
// (4) o aviso dos 7 dias (D-NE279) com data fixa: 8 dias avisa, 7 e 6 não;
// (5) o detalhe do pedido lê `invoiceDtEmission` (setes-api:NFE.E1.P10,
//     Q-NFE-P1-6); o da devolução, no order_return_nfe_test (mudança 5).

import 'dart:async';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:setes_web/app/modules/orders/domain/entity/order_entity.dart';
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

/// Datasource falso: cada ato devolve o que o teste puser (valor ou Failure a
/// lançar) e grava a ordem das chamadas.
class _FakeNfe implements NfeDatasource {
  final calls = <String>[];
  Object view = const NfeFiscalView();
  Object? transmitAnswer;
  Object? refreshAnswer;
  Object? reconfirmAnswer;
  Object? cancelAnswer;
  Object? xmlAnswer;
  Object? danfeAnswer;

  /// Segura o transmitir até o teste soltar (duplo clique).
  Completer<void>? gate;

  T _answer<T>(Object? a) {
    if (a is Failure) throw a;
    return a as T;
  }

  @override
  Future<NfeFiscalView> getView(int invoiceId) async {
    calls.add('view $invoiceId');
    return _answer(view);
  }

  @override
  Future<NfeTransmitResult> transmit(int invoiceId) async {
    calls.add('transmit $invoiceId');
    if (gate != null) await gate!.future;
    return _answer(transmitAnswer);
  }

  @override
  Future<NfeRefreshResult> refresh(int invoiceId, {bool all = false}) async {
    calls.add('refresh $invoiceId');
    return _answer(refreshAnswer);
  }

  @override
  Future<NfeReconfirmResult> reconfirm(int invoiceId) async {
    calls.add('reconfirm $invoiceId');
    return _answer(reconfirmAnswer);
  }

  @override
  Future<NfeCancelResult> cancel(int invoiceId, String reason) async {
    calls.add('cancel $invoiceId $reason');
    return _answer(cancelAnswer);
  }

  @override
  Future<NfeXml> xml(int invoiceId) async {
    calls.add('xml $invoiceId');
    return _answer(xmlAnswer);
  }

  @override
  Future<String> danfe(int invoiceId) async {
    calls.add('danfe $invoiceId');
    return _answer(danfeAnswer);
  }
}

const _authorized = NfeFiscalView(
  state: FiscalState.authorized,
  currentAttempt: 1,
  transmissions: [NfeTransmission(attempt: 1, environment: 'H', lastKind: 'A', lastCode: '100', number: '3437')],
  xmlAvailable: true,
  danfeAvailable: true,
);

/// Cubit da nota 3437 + a lista dos desfechos que ele entregou.
({NfeFiscalCubit cubit, _FakeNfe ds, List<NfeFiscalOutcome> out}) _make() {
  final ds = _FakeNfe();
  final cubit = NfeFiscalCubit(datasource: ds, invoiceId: 3437);
  final out = <NfeFiscalOutcome>[];
  cubit.outcomes.listen(out.add);
  return (cubit: cubit, ds: ds, out: out);
}

void main() {
  group('leitura da voz', () {
    test('lê a voz da nota pelo id do documento', () async {
      final t = _make()..ds.view = _authorized;
      await t.cubit.load();
      expect(t.cubit.state.view, _authorized);
      expect(t.cubit.state.failure, isNull);
      expect(t.cubit.state.loading, isFalse);
      expect(t.ds.calls, ['view 3437']);
    });

    test('falha da leitura fica na seção como "indisponível" (nunca "sem NF-e")', () async {
      final t = _make()..ds.view = const Failure(message: 'fora', statusCode: 503);
      await t.cubit.load();
      expect(t.cubit.state.view, isNull);
      expect(t.cubit.state.failure?.statusCode, 503);
    });
  });

  group('transmitir', () {
    test('201 autorizada: sucesso com o número e a voz relida', () async {
      final t = _make()
        ..ds.transmitAnswer = const NfeTransmitResult(invoiceId: 3437, kind: 'A', number: '3437', authorityCode: '100');
      await t.cubit.transmit();
      await Future<void>.delayed(Duration.zero);
      expect(t.out, [const NfeFiscalSucceeded('forms.fiscal.nfeAuthorized', args: ['3437'])]);
      expect(t.ds.calls, ['transmit 3437', 'view 3437']);
      expect(t.cubit.state.busy, isFalse);
    });

    test('150 = autorizada fora de prazo; 202 = em processamento; incidente pede atendimento', () async {
      final t = _make()
        ..ds.transmitAnswer = const NfeTransmitResult(invoiceId: 3437, kind: 'A', number: '7', authorityCode: '150');
      await t.cubit.transmit();
      t.ds.transmitAnswer = const NfeTransmitResult(invoiceId: 3437, kind: 'P', receipt: '123');
      await t.cubit.transmit();
      t.ds.transmitAnswer = const NfeTransmitResult(invoiceId: 3437, kind: 'A', incident: 'file-conflict');
      await t.cubit.transmit();
      await Future<void>.delayed(Duration.zero);
      expect(t.out, [
        const NfeFiscalNotice('forms.fiscal.nfeAuthorizedLate', args: ['7']),
        const NfeFiscalNotice('forms.fiscal.nfeTransmitProcessing'),
        const NfeFiscalNotice('forms.fiscal.nfeIncident', detail: 'file-conflict'),
      ]);
    });

    test('desfecho desconhecido (fisco fora, rede, RESOURCE_BUSY) avisa e relê — nunca "não aconteceu"', () async {
      for (final f in [
        const Failure(message: 'fisco fora', statusCode: 503, code: 'FISCAL_AUTHORITY_UNAVAILABLE'),
        const NetworkFailure(),
        const Failure(message: 'trava', statusCode: 409, code: 'RESOURCE_BUSY'),
        const Failure(message: 'gateway', statusCode: 502),
      ]) {
        final t = _make()..ds.transmitAnswer = f;
        await t.cubit.transmit();
        await Future<void>.delayed(Duration.zero);
        expect(t.out.single, isA<NfeFiscalNotice>().having((n) => n.messageKey, 'key', 'forms.fiscal.nfeOutcomeUnknown'),
            reason: '${f.code ?? f.statusCode}');
        expect(t.ds.calls.last, 'view 3437');
      }
    });

    test('recusa (422 com código) vai inteira à ponte e a voz é relida (a tentativa R entra na linha do tempo)', () async {
      const refusal = Failure(message: 'Rejeição 778', statusCode: 422, code: 'FISCAL_DOCUMENT_REJECTED');
      final t = _make()..ds.transmitAnswer = refusal;
      await t.cubit.transmit();
      await Future<void>.delayed(Duration.zero);
      expect(t.out, [const NfeFiscalFailed(refusal)]);
      expect(t.ds.calls, ['transmit 3437', 'view 3437']);
    });

    test('um ato por vez: o 2º clique durante o 1º é ignorado', () async {
      final t = _make()
        ..ds.gate = Completer<void>()
        ..ds.transmitAnswer = const NfeTransmitResult(invoiceId: 3437, kind: 'A', number: '1');
      final first = t.cubit.transmit();
      expect(t.cubit.state.busy, isTrue);
      await t.cubit.transmit();
      await t.cubit.refresh();
      t.ds.gate!.complete();
      await first;
      expect(t.ds.calls.where((c) => c.startsWith('transmit')), hasLength(1));
      expect(t.ds.calls.where((c) => c.startsWith('refresh')), isEmpty);
    });
  });

  group('consultar e reconferir', () {
    test('217 com a nossa chave oferece o Reconferir; reconferido, a oferta some', () async {
      final t = _make()..ds.refreshAnswer = const NfeRefreshResult(notRegistered: true);
      await t.cubit.refresh();
      expect(t.cubit.state.reconfirmOffered, isTrue);
      t.ds.reconfirmAnswer = const NfeReconfirmResult(recorded: true);
      await t.cubit.reconfirm();
      await Future<void>.delayed(Duration.zero);
      expect(t.cubit.state.reconfirmOffered, isFalse);
      expect(t.out, [
        const NfeFiscalNotice('forms.fiscal.nfeNotRegistered'),
        const NfeFiscalSucceeded('forms.fiscal.nfeReconfirmRecorded'),
      ]);
      expect(t.ds.calls, ['refresh 3437', 'view 3437', 'reconfirm 3437', 'view 3437']);
    });

    test('consulta sem novidade e com novidade; motivo cru vai como detalhe', () async {
      final t = _make()..ds.refreshAnswer = const NfeRefreshResult(changed: false);
      await t.cubit.refresh();
      t.ds.refreshAnswer = const NfeRefreshResult(changed: true, kind: 'A');
      await t.cubit.refresh();
      t.ds.refreshAnswer = const NfeRefreshResult(changed: false, reason: 'ambiguous');
      await t.cubit.refresh();
      await Future<void>.delayed(Duration.zero);
      expect(t.out, [
        const NfeFiscalSucceeded('forms.serviceOrder.fiscalRefreshUnchanged'),
        const NfeFiscalSucceeded('forms.serviceOrder.fiscalRefreshChanged'),
        const NfeFiscalNotice('forms.serviceOrder.fiscalRefreshUnchanged', detail: 'ambiguous'),
      ]);
      expect(t.cubit.state.reconfirmOffered, isFalse);
    });

    test('reconferência que não grava diz o motivo', () async {
      final t = _make()..ds.reconfirmAnswer = const NfeReconfirmResult(recorded: false, reason: 'not-217', detail: 'o fisco respondeu 100');
      await t.cubit.reconfirm();
      await Future<void>.delayed(Duration.zero);
      expect(t.out, [const NfeFiscalNotice('forms.fiscal.nfeReconfirmNotRecorded', detail: 'o fisco respondeu 100')]);
    });
  });

  group('cancelar no fisco', () {
    test('leva o motivo; o próximo passo é aplicar o cancelamento na nota', () async {
      final t = _make()
        ..ds.cancelAnswer = const NfeCancelResult(invoiceId: 3437, state: 'cancelled', applyLocalCancel: true);
      await t.cubit.cancel('Cliente desistiu da compra');
      await Future<void>.delayed(Duration.zero);
      expect(t.ds.calls, ['cancel 3437 Cliente desistiu da compra', 'view 3437']);
      expect(t.out, [const NfeFiscalNotice('forms.fiscal.nfeCancelledApplyLocal')]);
    });

    test('prazo da UF vencido só avisa (a recusa é da SEFAZ)', () async {
      const warning = 'FISCAL_CANCEL_DEADLINE: passaram 30 horas da autorização e o prazo de PR é de 24';
      final t = _make()
        ..ds.cancelAnswer = const NfeCancelResult(invoiceId: 3437, warnings: [warning], applyLocalCancel: true);
      await t.cubit.cancel('Cliente desistiu da compra');
      await Future<void>.delayed(Duration.zero);
      expect(t.out, [const NfeFiscalNotice('forms.fiscal.nfeCancelledApplyLocal', detail: warning)]);
    });
  });

  group('XML e DANFE', () {
    test('entregam o documento; falha de leitura é comum (não é "desfecho desconhecido")', () async {
      const xml = NfeXml(accessKey: 'K', procNfe: '<nfeProc/>');
      final t = _make()
        ..ds.xmlAnswer = xml
        ..ds.danfeAnswer = 'JVBERi0='; // %PDF-
      await t.cubit.xml();
      await t.cubit.danfe();
      t.ds.danfeAnswer = const Failure(message: 'fora', statusCode: 503, code: 'FISCAL_AUTHORITY_UNAVAILABLE');
      await t.cubit.danfe();
      await Future<void>.delayed(Duration.zero);
      expect(t.out[0], const NfeFiscalXmlReady(xml));
      expect(t.out[1], const NfeFiscalDanfeReady('JVBERi0='));
      expect(t.out[2], isA<NfeFiscalFailed>());
    });
  });

  group('aviso dos 7 dias (D-NE279) — data fixa', () {
    final today = DateTime(2026, 12, 5, 15, 30);
    test('8 dias avisa; 7 e 6 não', () {
      expect(nfeLateTransmit('2026-11-27', today), isTrue);
      expect(nfeLateTransmit('2026-11-28', today), isFalse);
      expect(nfeLateTransmit('2026-11-29', today), isFalse);
    });

    test('sem data ou data ilegível não avisa', () {
      expect(nfeLateTransmit(null, today), isFalse);
      expect(nfeLateTransmit('', today), isFalse);
      expect(nfeLateTransmit('27/11/2026', today), isFalse);
    });
  });

  group('o detalhe traz a data da nota (setes-api:NFE.E1.P10)', () {
    test('o pedido lê invoiceDtEmission; ausente = nulo', () {
      expect(OrderFull.fromJson({'id': 1, 'invoiceDtEmission': '2026-11-30'}).invoiceDtEmission, '2026-11-30');
      expect(OrderFull.fromJson({'id': 1}).invoiceDtEmission, isNull);
    });
  });
}
