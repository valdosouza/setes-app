// NFE.E1.P2 mudança 3 (T1): a SAGA comum do cancelamento da nota
// (`shared/fiscal`; D-NE22, D-F139). Uma venda com mercadoria e serviço emite
// DUAS notas (NF-e e NFS-e — SETES-APP#42). O que este teste fixa:
// (1) a ORDEM é do app (D-F28): cada fisco fala ANTES da nota no ERP; recusa ou
//     desfecho desconhecido num fisco NUNCA chega ao ERP;
// (2) a cadeia do "Cancelar nota" vai à NF-e antes da NFS-e, pela ordem
//     NOMEADA — nunca pela ordem do array do plano (o servidor manda o serviço
//     primeiro);
// (3) D-F149: o plano é RELIDO antes de CADA fisco; se ele não é o que a tela
//     viu (menos o que esta execução já cancelou), a saga para sem ir ao fisco;
// (4) a falha diz o estágio, o ramo e o que esta execução JÁ cancelou no fisco
//     (o parcial) — nada fica guardado no cliente;
// (5) o botão de um documento (`atAuthority`) relê o plano, vai só ao fisco do
//     ramo e nunca cancela a nota; a ordem entre os botões é livre (Q-NFE-P2-5);
// (6) quem converte a falha é a saga: `Failure` passa intacta; o resto vira
//     falha técnica com o serviço da chamada;
// (7) mudança 4: a 1ª leitura do plano, a da tela (`plan`), só lê — devolve o
//     plano do documento pedido ou a falha convertida.
// (8) NFE.E1.P7 mudança 3 (D-NE302): depois de a NF-e ser cancelada no fisco
//     a saga AVISA o ERP (`fiscal-number`); a NFS-e não avisa; a falha do
//     aviso não muda o desfecho; fisco que recusa não avisa.

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

const _orderId = 7374;
const _reason = 'Cancelamento de teste em homologacao';
const _local = InvoiceCancelResult(orderId: _orderId, invoiceNumber: '704', event: 3);

const _service = InvoiceBranch.service;
const _merchandise = InvoiceBranch.merchandise;

const _nfseBlock = CancelPlanBlock(
    field: 'fiscal', message: 'NFS-e autorizada', barrier: FiscalBarrier(kind: FiscalBarrierKind.authorized));
const _nfeBlock = CancelPlanBlock(
    field: 'fiscal',
    message: 'NF-e autorizada',
    barrier: FiscalBarrier(kind: FiscalBarrierKind.authorized, branch: InvoiceBranch.merchandise));
const _titleBlock = CancelPlanBlock(field: 'title', message: 'Título 7650/1 tem baixa', ref: '7650/1');

CancelPlanBlock _fiscal(FiscalBarrierKind kind, [InvoiceBranch branch = InvoiceBranch.service]) =>
    CancelPlanBlock(field: 'fiscal', message: 'frase do servidor', barrier: FiscalBarrier(kind: kind, branch: branch));

InvoiceCancelPlan _plan(List<CancelPlanBlock> blocks, {bool cancellable = false, bool? cashierOpen, int orderId = _orderId}) =>
    InvoiceCancelPlan(orderId: orderId, cancellable: cancellable, blocks: blocks, cashierOpen: cashierOpen);

/// As duas notas autorizadas — o bloco do SERVIÇO primeiro, como o setes-api manda.
final _both = _plan(const [_nfseBlock, _nfeBlock]);
final _onlyService = _plan(const [_nfseBlock]);
final _onlyMerchandise = _plan(const [_nfeBlock]);

/// Nenhuma nota autorizada vira barreira (homologação — Q-CA5b): só o cancelamento local.
final _free = _plan(const [], cancellable: true);

const _changed = Failure(message: 'forms.serviceOrder.fiscalSituationChanged', code: FiscalCodes.cancelPlanChanged);
const _refused = Failure(message: 'O fisco recusou o cancelamento', statusCode: 409, code: 'FISCAL_CANCEL_REFUSED');
const _blocked = Failure(message: 'Título baixado', statusCode: 409, code: FiscalCodes.invoiceCancelBlocked);

const _nfeDone = InvoiceAuthorityCancelled(branch: InvoiceBranch.merchandise);
const _nfseDone = InvoiceAuthorityCancelled(branch: InvoiceBranch.service);

class _InvoiceMock extends Mock implements InvoiceCancelDatasource {}

class _NfeMock extends Mock implements NfeDatasource {}

class _NfseMock extends Mock implements NfseDatasource {}

class _FiscalNumberMock extends Mock implements FiscalNumberDatasource {}

typedef _Stopped = Left<InvoiceCancelFailure, InvoiceCancelOutcome>;
typedef _StoppedAtAuthority = Left<InvoiceCancelFailure, InvoiceAuthorityCancelled>;

void main() {
  late _InvoiceMock invoice;
  late _NfeMock nfe;
  late _NfseMock nfse;
  late List<String> calls;

  InvoiceCancelSaga saga() => InvoiceCancelSaga(invoice: invoice, nfe: nfe, nfse: nfse);

  /// A saga COM a porta do aviso ao ERP (NFE.E1.P7): a cópia grava
  /// `fiscal-number <id>` em [calls]; [answer] = o que ela responde ou lança.
  InvoiceCancelSaga sagaWithNotice({Object answer = const FiscalNumberResult(orderId: _orderId)}) {
    final notice = _FiscalNumberMock();
    when(() => notice.copy(any())).thenAnswer((i) async {
      calls.add('fiscal-number ${i.positionalArguments.first}');
      if (answer is FiscalNumberResult) return answer;
      throw answer;
    });
    return InvoiceCancelSaga(invoice: invoice, nfe: nfe, nfse: nfse, fiscalNumber: notice);
  }

  /// O que o setes-api responde a cada releitura do plano, em sequência (o
  /// último se repete): um plano, ou o que a chamada lança.
  void plans(List<Object> answers) {
    var i = 0;
    when(() => invoice.cancelPlan(any())).thenAnswer((_) async {
      calls.add('plan');
      final answer = answers[i < answers.length ? i : answers.length - 1];
      i++;
      if (answer is InvoiceCancelPlan) return answer;
      throw answer;
    });
  }

  void nfeAnswers(Object answer) => when(() => nfe.cancel(any(), any())).thenAnswer((_) async {
        calls.add('nfe');
        if (answer is NfeCancelResult) return answer;
        throw answer;
      });

  void nfseAnswers(Object answer) => when(() => nfse.cancel(any(), any())).thenAnswer((_) async {
        calls.add('nfse');
        if (answer is NfseCancelResult) return answer;
        throw answer;
      });

  void postAnswers(Object answer) => when(() => invoice.cancel(any(), any())).thenAnswer((_) async {
        calls.add('post');
        if (answer is InvoiceCancelResult) return answer;
        throw answer;
      });

  setUp(() {
    invoice = _InvoiceMock();
    nfe = _NfeMock();
    nfse = _NfseMock();
    calls = [];
    nfeAnswers(const NfeCancelResult(invoiceId: _orderId));
    nfseAnswers(const NfseCancelResult(invoiceId: _orderId));
    postAnswers(_local);
  });

  test('a ordem nomeada da cadeia: a NF-e antes da NFS-e', () {
    expect(invoiceCancelAuthorityOrder, [_merchandise, _service]);
  });

  group('a venda inteira (call) — uma nota no fisco, as situações da OS', () {
    test('D-F149: o plano relido MUDOU (título baixado no meio) → nem o fisco nem o ERP', () async {
      plans([
        _plan(const [_nfseBlock, _titleBlock])
      ]);

      final r = await saga()(_orderId, _reason, standing: {_service});

      expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: _service, failure: _changed)));
      expect(calls, ['plan']);
    });

    test('D-F149: o plano relido não se lê (503) → nada é feito, a falha chega intacta', () async {
      const down = Failure(message: 'Situação no fisco indisponível', statusCode: 503, code: FiscalCodes.voiceUnavailable);
      plans([down]);

      final r = await saga()(_orderId, _reason, standing: {_service});

      expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: _service, failure: down)));
      expect(calls, ['plan']);
    });

    test('standing vazio ("Aplicar o cancelamento na nota", ou nota sem barreira): só o ERP, o plano NÃO é relido', () async {
      final r = await saga()(_orderId, _reason, standing: const {});

      expect(r, const Right<InvoiceCancelFailure, InvoiceCancelOutcome>(InvoiceCancelOutcome(result: _local)));
      expect(calls, ['post']);
      verify(() => invoice.cancel(_orderId, _reason)).called(1);
    });

    test('o fisco PRIMEIRO, depois a nota; os avisos do fisco no desfecho', () async {
      plans([_onlyService]);
      nfseAnswers(const NfseCancelResult(invoiceId: _orderId, warnings: ['Evento arquivado com atraso']));

      final r = await saga()(_orderId, _reason, standing: {_service});

      expect(calls, ['plan', 'nfse', 'post']);
      expect(
          r,
          const Right<InvoiceCancelFailure, InvoiceCancelOutcome>(InvoiceCancelOutcome(result: _local, authority: [
            InvoiceAuthorityCancelled(branch: _service, warnings: ['Evento arquivado com atraso']),
          ])));
      verify(() => invoice.cancelPlan(_orderId)).called(1);
      verify(() => nfse.cancel(_orderId, _reason)).called(1);
      verify(() => invoice.cancel(_orderId, _reason)).called(1);
      verifyNever(() => nfe.cancel(any(), any()));
    });

    test('recusa do fisco: a nota NUNCA é chamada (stage authority)', () async {
      plans([_onlyService]);
      nfseAnswers(_refused);

      final r = await saga()(_orderId, _reason, standing: {_service});

      expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.authority, branch: _service, failure: _refused)));
      expect(calls, ['plan', 'nfse']);
    });

    test('desfecho DESCONHECIDO no fisco (a rede caiu): também nunca chega ao ERP', () async {
      plans([_onlyService]);
      nfseAnswers(const NetworkFailure());

      final r = await saga()(_orderId, _reason, standing: {_service});

      expect(r.fold((f) => [f.stage, f.branch, f.failure is NetworkFailure, f.authority], (_) => null),
          [InvoiceCancelStage.authority, _service, true, isEmpty]);
      expect(calls, ['plan', 'nfse']);
    });

    test('o fisco cancelou e a nota não: falha da NOTA com o que já foi cancelado (retomada por derivação)', () async {
      const closed = Failure(message: 'Caixa fechado', statusCode: 409, code: 'CASHIER_CLOSED');
      plans([_onlyService]);
      postAnswers(closed);

      final r = await saga()(_orderId, _reason, standing: {_service});

      expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.invoice, failure: closed, authority: [_nfseDone])));
    });

    test('falha da nota sem o fisco: nada na lista do já cancelado', () async {
      postAnswers(_blocked);

      final r = await saga()(_orderId, _reason, standing: const {});

      expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.invoice, failure: _blocked)));
      expect(calls, ['post']);
    });

    test('pedido só de mercadoria: a NF-e no fisco e depois a nota; a nfse-api nunca é chamada', () async {
      plans([_onlyMerchandise]);

      final r = await saga()(_orderId, _reason, standing: {_merchandise});

      expect(calls, ['plan', 'nfe', 'post']);
      expect(r.fold((_) => null, (o) => o.authority), [_nfeDone]);
      verifyNever(() => nfse.cancel(any(), any()));
    });
  });

  group('a venda inteira (call) — as duas notas autorizadas', () {
    test('a NF-e, depois a NFS-e, depois a nota — com o plano relido antes de CADA fisco', () async {
      // o array do plano traz o serviço PRIMEIRO: a ordem é a nomeada, não a do array
      expect(_both.fiscalBarriers.map((b) => b.branch), [_service, _merchandise]);
      plans([_both, _onlyService]);

      final r = await saga()(_orderId, _reason, standing: {_service, _merchandise});

      expect(calls, ['plan', 'nfe', 'plan', 'nfse', 'post']);
      expect(
          r,
          const Right<InvoiceCancelFailure, InvoiceCancelOutcome>(
              InvoiceCancelOutcome(result: _local, authority: [_nfeDone, _nfseDone])));
      verify(() => nfe.cancel(_orderId, _reason)).called(1);
      verify(() => nfse.cancel(_orderId, _reason)).called(1);
      verify(() => invoice.cancel(_orderId, _reason)).called(1);
    });

    test('a nfe-api recusa: a nfse-api e a nota nunca são chamadas, nada foi cancelado', () async {
      plans([_both]);
      nfeAnswers(_refused);

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.authority, branch: _merchandise, failure: _refused)));
      expect(calls, ['plan', 'nfe']);
    });

    test('desfecho desconhecido na NF-e (a rede caiu): para ali, nada adiante', () async {
      plans([_both]);
      nfeAnswers(const NetworkFailure());

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r.fold((f) => [f.stage, f.branch, isUnknownNfeOutcome(f.failure), f.authority], (_) => null),
          [InvoiceCancelStage.authority, _merchandise, true, isEmpty]);
      expect(calls, ['plan', 'nfe']);
    });

    test('a NF-e cancela e a nfse-api recusa: a nota nunca é chamada; a falha traz a NF-e como já cancelada', () async {
      plans([_both, _onlyService]);
      nfseAnswers(_refused);

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(
          r,
          const _Stopped(InvoiceCancelFailure(
              stage: InvoiceCancelStage.authority, branch: _service, failure: _refused, authority: [_nfeDone])));
      expect(calls, ['plan', 'nfe', 'plan', 'nfse']);
    });

    test('a NF-e cancela e o cancelamento da NFS-e fica SEM resposta conclusiva: para no fisco do serviço, a falha intacta', () async {
      const notRecorded =
          Failure(message: 'Resposta do fisco não gravada', statusCode: 409, code: FiscalCodes.outcomeNotRecorded);
      for (final Failure unknown in const [notRecorded, NetworkFailure()]) {
        calls.clear();
        plans([_both, _onlyService]);
        nfseAnswers(unknown);

        final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

        final f = r.fold((f) => f, (_) => fail('esperava a falha'));
        expect([f.stage, f.branch, f.authority], [
          InvoiceCancelStage.authority,
          _service,
          [_nfeDone]
        ]);
        // a saga não escolhe o texto: entrega a falha; a tela lê a régua comum
        expect(identical(f.failure, unknown), isTrue);
        expect(isUnknownNfeOutcome(f.failure), isTrue);
        expect(calls, ['plan', 'nfe', 'plan', 'nfse']);
      }
    });

    test('a NF-e cancela e o plano relido antes da NFS-e traz um bloqueio local: para no plano, com a NF-e na lista', () async {
      plans([
        _both,
        _plan(const [_nfseBlock, _titleBlock])
      ]);

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(
          r,
          const _Stopped(
              InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: _service, failure: _changed, authority: [_nfeDone])));
      expect(calls, ['plan', 'nfe', 'plan']);
    });

    test('a NF-e cancela e o plano relido ainda a mostra autorizada: não é o esperado — para no plano', () async {
      plans([_both, _both]);

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r.fold((f) => [f.stage, f.branch, f.failure.code, f.authority], (_) => null), [
        InvoiceCancelStage.plan,
        _service,
        FiscalCodes.cancelPlanChanged,
        [_nfeDone]
      ]);
      expect(calls, ['plan', 'nfe', 'plan']);
    });

    test('as duas cancelam e a nota dá 409: falha da nota, com as duas na lista', () async {
      plans([_both, _onlyService]);
      postAnswers(_blocked);

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(
          r,
          const _Stopped(
              InvoiceCancelFailure(stage: InvoiceCancelStage.invoice, failure: _blocked, authority: [_nfeDone, _nfseDone])));
      expect(calls, ['plan', 'nfe', 'plan', 'nfse', 'post']);
    });

    test('retomada: só a NFS-e ainda segura a nota → a nfe-api não é chamada', () async {
      plans([_onlyService]);

      final r = await saga()(_orderId, _reason, standing: {_service});

      expect(r.isRight(), isTrue);
      expect(calls, ['plan', 'nfse', 'post']);
      verifyNever(() => nfe.cancel(any(), any()));
    });

    test('os avisos de prazo e o incident da nfe-api chegam no desfecho', () async {
      plans([_both, _onlyService]);
      nfeAnswers(const NfeCancelResult(invoiceId: _orderId, warnings: ['FISCAL_CANCEL_DEADLINE'], incident: 'file-conflict'));
      nfseAnswers(const NfseCancelResult(invoiceId: _orderId, warnings: ['Evento arquivado com atraso']));

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r.fold((_) => null, (o) => o.authority), const [
        InvoiceAuthorityCancelled(branch: _merchandise, warnings: ['FISCAL_CANCEL_DEADLINE'], incident: 'file-conflict'),
        InvoiceAuthorityCancelled(branch: _service, warnings: ['Evento arquivado com atraso']),
      ]);
    });
  });

  group('o plano relido nunca libera o que a tela não viu', () {
    test('barreira que não é "autorizada", ramo desconhecido, caixa fechado ou nota sem cancelar: nem fisco nem ERP', () async {
      final stops = <String, InvoiceCancelPlan>{
        'sem resposta (D-NE270)': _plan([_fiscal(FiscalBarrierKind.unanswered)]),
        'em voo': _plan([_fiscal(FiscalBarrierKind.inFlight)]),
        'cancelamento em voo': _plan([_fiscal(FiscalBarrierKind.cancelInFlight)]),
        'reconferir': _plan([_fiscal(FiscalBarrierKind.reconfirm)]),
        'kind desconhecido': _plan([_fiscal(FiscalBarrierKind.unknown)]),
        'autorizada de ramo desconhecido': _plan([_fiscal(FiscalBarrierKind.authorized, InvoiceBranch.unknown)]),
        'autorizada de ramo desconhecido ao lado da NFS-e': _plan([_nfseBlock, _fiscal(FiscalBarrierKind.authorized, InvoiceBranch.unknown)]),
        'bloco fiscal sem barreira tipada': _plan(const [CancelPlanBlock(field: 'fiscal', message: 'frase do servidor')]),
        'caixa fechado': _plan(const [_nfseBlock], cashierOpen: false),
        'sem barreira e sem poder cancelar': _plan(const []),
        'sem barreira (outra aba já cancelou no fisco)': _free,
        'a NF-e passou a segurar também': _both,
      };
      for (final entry in stops.entries) {
        calls.clear();
        plans([entry.value]);

        final r = await saga()(_orderId, _reason, standing: {_service});

        expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: _service, failure: _changed)),
            reason: entry.key);
        expect(calls, ['plan'], reason: entry.key);
      }
    });

    test('a NF-e sem resposta ao lado da NFS-e autorizada: a cadeia para antes do 1º fisco', () async {
      plans([
        _plan([_nfseBlock, _fiscal(FiscalBarrierKind.unanswered, _merchandise)])
      ]);

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: _merchandise, failure: _changed)));
      expect(calls, ['plan']);
    });

    test('plano de OUTRO documento é falha técnica: nunca autoriza ir ao fisco', () async {
      plans([
        _plan(const [_nfseBlock], orderId: 9999)
      ]);

      final r = await saga()(_orderId, _reason, standing: {_service});

      expect(r.fold((f) => [f.stage, f.branch, f.failure.code, f.failure.supportRef], (_) => null),
          [InvoiceCancelStage.plan, _service, ClientFailureCodes.invalidResponse, 'INVALID_RESPONSE · setes-api']);
      expect(calls, ['plan']);
    });

    test('standing com ramo desconhecido: nada é chamado', () async {
      plans([_onlyService]);

      final r = await saga()(_orderId, _reason, standing: {_service, InvoiceBranch.unknown});
      final only = await saga()(_orderId, _reason, standing: {InvoiceBranch.unknown});
      final button = await saga().atAuthority(_orderId, _reason, InvoiceBranch.unknown, standing: const {});

      expect(r, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, failure: _changed)));
      expect(only, const _Stopped(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, failure: _changed)));
      expect(
          button,
          const _StoppedAtAuthority(
              InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: InvoiceBranch.unknown, failure: _changed)));
      expect(calls, isEmpty);
    });
  });

  group('o botão de um documento (atAuthority)', () {
    test('standing vazio (homologação — Q-CA5b): relê o plano, chama só o fisco do ramo, nunca a nota', () async {
      plans([_free]);

      final nfeButton = await saga().atAuthority(_orderId, _reason, _merchandise, standing: const {});
      final nfseButton = await saga().atAuthority(_orderId, _reason, _service, standing: const {});

      expect(nfeButton, const Right<InvoiceCancelFailure, InvoiceAuthorityCancelled>(_nfeDone));
      expect(nfseButton, const Right<InvoiceCancelFailure, InvoiceAuthorityCancelled>(_nfseDone));
      expect(calls, ['plan', 'nfe', 'plan', 'nfse']);
      verify(() => nfe.cancel(_orderId, _reason)).called(1);
      verify(() => nfse.cancel(_orderId, _reason)).called(1);
      verifyNever(() => invoice.cancel(any(), any()));
    });

    test('bloqueio local, caixa fechado ou nota que não pode ser cancelada: para no plano, o fisco não é chamado', () async {
      final stops = <String, InvoiceCancelPlan>{
        'título baixado': _plan(const [_titleBlock], cancellable: true),
        'caixa fechado': _plan(const [], cancellable: true, cashierOpen: false),
        'sem bloqueio e sem barreira, mas cancellable: false': _plan(const []),
      };
      for (final entry in stops.entries) {
        calls.clear();
        plans([entry.value]);

        final r = await saga().atAuthority(_orderId, _reason, _merchandise, standing: const {});

        expect(r, const _StoppedAtAuthority(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: _merchandise, failure: _changed)),
            reason: entry.key);
        expect(calls, ['plan'], reason: entry.key);
      }
    });

    test('NF-e com as duas no standing: só a nfe-api — nunca a nfse-api nem a nota', () async {
      plans([_both]);

      final r = await saga().atAuthority(_orderId, _reason, _merchandise, standing: {_merchandise, _service});

      expect(r, const Right<InvoiceCancelFailure, InvoiceAuthorityCancelled>(_nfeDone));
      expect(calls, ['plan', 'nfe']);
      verifyNever(() => nfse.cancel(any(), any()));
      verifyNever(() => invoice.cancel(any(), any()));
    });

    test('NFS-e com as duas no standing: só a nfse-api — a ordem entre os botões é livre (Q-NFE-P2-5)', () async {
      plans([_both]);

      final r = await saga().atAuthority(_orderId, _reason, _service, standing: {_merchandise, _service});

      expect(r, const Right<InvoiceCancelFailure, InvoiceAuthorityCancelled>(_nfseDone));
      expect(calls, ['plan', 'nfse']);
      verifyNever(() => nfe.cancel(any(), any()));
      verifyNever(() => invoice.cancel(any(), any()));
    });

    test('o plano relido é diferente do que a tela viu: para no plano', () async {
      final cases = <(Set<InvoiceBranch>, InvoiceCancelPlan)>[
        ({_merchandise, _service}, _onlyService), // outra aba cancelou a NF-e
        ({_merchandise}, _both), // a NFS-e foi autorizada no meio
        (const {}, _onlyService), // passou a haver barreira
      ];
      for (final (standing, reread) in cases) {
        calls.clear();
        plans([reread]);

        final r = await saga().atAuthority(_orderId, _reason, _merchandise, standing: standing);

        expect(r, const _StoppedAtAuthority(InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: _merchandise, failure: _changed)),
            reason: '$standing');
        expect(calls, ['plan'], reason: '$standing');
      }
    });

    test('a recusa e o desfecho desconhecido do fisco param em authority, com a falha intacta', () async {
      plans([_free]);
      nfeAnswers(_refused);
      const notRecorded =
          Failure(message: 'Resposta do fisco não gravada', statusCode: 409, code: FiscalCodes.outcomeNotRecorded);
      nfseAnswers(notRecorded);

      final nfeButton = await saga().atAuthority(_orderId, _reason, _merchandise, standing: const {});
      final nfseButton = await saga().atAuthority(_orderId, _reason, _service, standing: const {});

      expect(nfeButton,
          const _StoppedAtAuthority(InvoiceCancelFailure(stage: InvoiceCancelStage.authority, branch: _merchandise, failure: _refused)));
      expect(nfseButton,
          const _StoppedAtAuthority(InvoiceCancelFailure(stage: InvoiceCancelStage.authority, branch: _service, failure: notRecorded)));
      verifyNever(() => invoice.cancel(any(), any()));
    });

    test('os avisos de prazo e o incident da nfe-api chegam no desfecho do botão', () async {
      plans([_free]);
      nfeAnswers(const NfeCancelResult(invoiceId: _orderId, warnings: ['FISCAL_CANCEL_DEADLINE'], incident: 'file-conflict'));

      final r = await saga().atAuthority(_orderId, _reason, _merchandise, standing: const {});

      expect(
          r,
          const Right<InvoiceCancelFailure, InvoiceAuthorityCancelled>(
              InvoiceAuthorityCancelled(branch: _merchandise, warnings: ['FISCAL_CANCEL_DEADLINE'], incident: 'file-conflict')));
    });
  });

  // NFE.E1.P2 mudança 4: a 1ª leitura do plano, a da tela (D-F140) — só lê.
  group('a leitura do plano pela tela (plan)', () {
    test('devolve o plano e não cancela nada', () async {
      plans([_both]);

      final r = await saga().plan(_orderId);

      expect(r, Right<Failure, InvoiceCancelPlan>(_both));
      expect(calls, ['plan']);
    });

    test('plano sem orderId leva o id pedido', () async {
      plans([_plan(const [_nfseBlock], orderId: 0)]);

      final r = await saga().plan(_orderId);

      expect(r, Right<Failure, InvoiceCancelPlan>(_onlyService));
    });

    test('plano de OUTRO documento é falha técnica do setes-api', () async {
      plans([_plan(const [_nfseBlock], orderId: 9999)]);

      final r = await saga().plan(_orderId);

      expect(r.fold((f) => [f.code, f.supportRef], (_) => null),
          [ClientFailureCodes.invalidResponse, 'INVALID_RESPONSE · setes-api']);
    });

    test('o setes-api recusa (403, 409, 503): a falha chega intacta', () async {
      const unavailable = Failure(message: 'A voz do fisco está indisponível', statusCode: 503, code: FiscalCodes.voiceUnavailable);
      plans([unavailable]);

      final r = await saga().plan(_orderId);

      expect(r, const Left<Failure, InvoiceCancelPlan>(unavailable));
      expect(calls, ['plan']);
    });

    test('o datasource lança o que não é Failure: falha técnica do setes-api', () async {
      plans([StateError('campo trocado')]);

      final r = await saga().plan(_orderId);

      expect(r.fold((f) => [f.code, f.supportRef], (_) => null),
          [ClientFailureCodes.invalidResponse, 'INVALID_RESPONSE · setes-api']);
    });
  });

  group('quem converte a falha é a saga', () {
    test('o plano lança o que não é Failure: falha técnica do setes-api, nada adiante', () async {
      plans([StateError('campo trocado')]);

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r.fold((f) => [f.stage, f.branch, f.failure.code, f.failure.supportRef, f.authority], (_) => null),
          [InvoiceCancelStage.plan, _merchandise, ClientFailureCodes.invalidResponse, 'INVALID_RESPONSE · setes-api', isEmpty]);
      expect(calls, ['plan']);
    });

    test('a nfe-api lança o que não é Failure (lançamento síncrono): falha técnica da nfe-api, nada adiante', () async {
      plans([_both]);
      when(() => nfe.cancel(any(), any())).thenThrow(const FormatException('campo trocado'));

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r.fold((f) => [f.stage, f.branch, f.failure.code, f.failure.supportRef, f.authority], (_) => null),
          [InvoiceCancelStage.authority, _merchandise, ClientFailureCodes.invalidResponse, 'INVALID_RESPONSE · nfe-api', isEmpty]);
      // resposta ilegível de um ATO é desfecho desconhecido (a régua comum)
      expect(r.fold((f) => isUnknownNfeOutcome(f.failure), (_) => false), isTrue);
      expect(calls, ['plan']);
      verifyNever(() => nfse.cancel(any(), any()));
      verifyNever(() => invoice.cancel(any(), any()));
    });

    test('a nfse-api lança o que não é Failure: falha técnica da nfse-api, com a NF-e na lista', () async {
      plans([_both, _onlyService]);
      nfseAnswers(StateError('campo trocado'));

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r.fold((f) => [f.stage, f.branch, f.failure.code, f.failure.supportRef, f.authority], (_) => null), [
        InvoiceCancelStage.authority,
        _service,
        ClientFailureCodes.invalidResponse,
        'INVALID_RESPONSE · nfse-api',
        [_nfeDone]
      ]);
      expect(calls, ['plan', 'nfe', 'plan', 'nfse']);
    });

    test('a nota lança o que não é Failure: falha técnica do setes-api no passo da nota, com as duas na lista', () async {
      plans([_both, _onlyService]);
      postAnswers(StateError('campo trocado'));

      final r = await saga()(_orderId, _reason, standing: {_merchandise, _service});

      expect(r.fold((f) => [f.stage, f.branch, f.failure.code, f.failure.supportRef, f.authority], (_) => null), [
        InvoiceCancelStage.invoice,
        null,
        ClientFailureCodes.invalidResponse,
        'INVALID_RESPONSE · setes-api',
        [_nfeDone, _nfseDone]
      ]);
    });
  });

  group('o aviso ao ERP depois de cancelar a NF-e no fisco (NFE.E1.P7, D-NE302)', () {
    test('(a) botão da NF-e: o fisco cancela e o ERP é avisado, uma vez, logo depois', () async {
      plans([_free]);

      final r = await sagaWithNotice().atAuthority(_orderId, _reason, _merchandise, standing: const {});

      expect(r, const Right<InvoiceCancelFailure, InvoiceAuthorityCancelled>(_nfeDone));
      expect(calls, ['plan', 'nfe', 'fiscal-number 7374']);
      verifyNever(() => invoice.cancel(any(), any()));
    });

    test('(b) botão da NFS-e: nenhum aviso', () async {
      plans([_free]);

      final r = await sagaWithNotice().atAuthority(_orderId, _reason, _service, standing: const {});

      expect(r, const Right<InvoiceCancelFailure, InvoiceAuthorityCancelled>(_nfseDone));
      expect(calls, ['plan', 'nfse']);
    });

    test('(c) a cadeia com as duas notas: o aviso vem depois da NF-e e antes da NFS-e; a nota é cancelada no fim', () async {
      plans([_both, _onlyService]);

      final r = await sagaWithNotice()(_orderId, _reason, standing: {_service, _merchandise});

      expect(calls, ['plan', 'nfe', 'fiscal-number 7374', 'plan', 'nfse', 'post']);
      expect(
          r,
          const Right<InvoiceCancelFailure, InvoiceCancelOutcome>(
              InvoiceCancelOutcome(result: _local, authority: [_nfeDone, _nfseDone])));
    });

    test('(d) a falha do aviso é calada: o botão e a cadeia terminam como sem ela', () async {
      for (final failure in <Object>[
        const Failure(message: 'conflito', statusCode: 409, code: 'INVOICE_NUMBER_CONFLICT'),
        const Failure(message: 'voz fora', statusCode: 503, code: 'FISCAL_VOICE_UNAVAILABLE'),
        const NetworkFailure(),
        StateError('resposta ilegível'),
      ]) {
        calls.clear();
        plans([_free]);
        final button =
            await sagaWithNotice(answer: failure).atAuthority(_orderId, _reason, _merchandise, standing: const {});
        expect(button, const Right<InvoiceCancelFailure, InvoiceAuthorityCancelled>(_nfeDone), reason: '$failure');
        expect(calls, ['plan', 'nfe', 'fiscal-number 7374']);

        calls.clear();
        plans([_both, _onlyService]);
        final chain = await sagaWithNotice(answer: failure)(_orderId, _reason, standing: {_service, _merchandise});
        expect(
            chain,
            const Right<InvoiceCancelFailure, InvoiceCancelOutcome>(
                InvoiceCancelOutcome(result: _local, authority: [_nfeDone, _nfseDone])),
            reason: '$failure');
        expect(calls, ['plan', 'nfe', 'fiscal-number 7374', 'plan', 'nfse', 'post']);
      }
    });

    test('(e) o fisco recusa (ou não responde) o cancelamento da NF-e: nenhum aviso', () async {
      for (final failure in <Failure>[_refused, const NetworkFailure()]) {
        calls.clear();
        plans([_free]);
        nfeAnswers(failure);

        final r = await sagaWithNotice().atAuthority(_orderId, _reason, _merchandise, standing: const {});

        expect(r.isLeft(), isTrue);
        expect(calls, ['plan', 'nfe']);
      }
    });

    test('(f) saga sem a porta: nada muda', () async {
      plans([_onlyMerchandise]);

      final r = await saga()(_orderId, _reason, standing: {_merchandise});

      expect(calls, ['plan', 'nfe', 'post']);
      expect(r.fold((_) => null, (o) => o.authority), [_nfeDone]);
    });
  });
}
