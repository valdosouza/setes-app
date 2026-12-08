// NFE.E1.P2 mudança 4 (T1): o "Cancelar nota" do pedido pela SAGA comum do
// cancelamento (`shared/fiscal`; D-NE22, D-F139). Uma venda com mercadoria e
// serviço emite DUAS notas (NF-e e NFS-e — SETES-APP#42). O que este teste fixa,
// com o bloc do pedido sobre uma saga FALSA (cada caso diz os estados emitidos):
// (1) todo cancelamento começa pelo PLANO (D-F140): o bloc lê e entrega no
//     one-shot; nada é cancelado ao pedir o plano;
// (2) com o motivo, o bloc roda a saga com o `standing` que a tela viu;
// (3) depois do sucesso o destino vem do pedido RELIDO: voltou a aberto → aba
//     Abertos e o texto de sempre; ficou cancelado → detalhe relido e o texto novo;
// (4) onde a saga parou, a tela diz a coisa certa: plano mudou; fisco recusou;
//     fisco sem resposta conclusiva ("consulte"); nota recusada (a lista);
// (5) o cancelamento pela metade tem DOIS avisos: a NFS-e "continua autorizada"
//     só com resposta conclusiva; sem ela, manda consultar;
// (6) 409 INVOICE_NOT_CANCELLABLE da nota = "a situação mudou", nunca "o fisco
//     já cancelou";
// (7) duplo clique = uma saga só; depois de cada execução os painéis do "No
//     fisco" releem (sinal de recarga).
// Mudança 5 — os botões por documento ("Cancelar NF-e no fisco" e "Cancelar
// NFS-e no fisco"; Q-NFE-P2-1, P2-2, P2-5):
// (8) o clique do botão também começa pelo PLANO (D-F29); com o motivo, o bloc
//     vai SÓ ao fisco daquele documento (`atAuthority`), nunca à cadeia nem à
//     nota; o sucesso diz "falta cancelar a nota"; o desfecho desconhecido
//     manda consultar; a ordem entre os dois botões é livre;
// (9) a página passa os callbacks só com CANCELAR e as peças do "No fisco" não
//     têm caminho direto para cancelar (fonte).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:core/core.dart';
import 'package:dartz/dartz.dart';
// Carga direta das traduções no teste (sem o widget EasyLocalization) —
// mesmo recurso do nfse_order_fiscal_test.
// ignore: implementation_imports
import 'package:easy_localization/src/localization.dart';
// ignore: implementation_imports
import 'package:easy_localization/src/translations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:setes_web/app/modules/orders/domain/entity/order_entity.dart';
import 'package:setes_web/app/modules/orders/presentation/bloc/order_bloc.dart';
import 'package:setes_web/app/shared/fiscal/fiscal.dart';
import 'package:setes_web/app/shared/search/search_criterion.dart';

import 'support/order_bloc_factory.dart';

const _id = 7;
const _reason = 'Cancelamento de teste em homologacao';

const _merchandise = InvoiceBranch.merchandise;
const _service = InvoiceBranch.service;

const _items = [
  OrderItem(id: 1, kind: 'Sale', productId: 10),
  OrderItem(id: 2, kind: 'Service', productId: 20, productKind: 'S'),
];

/// O pedido com mercadoria e serviço: faturado, de volta a aberto, cancelado.
const _invoiced = OrderFull(id: _id, number: 1901, customerId: 98, salesmanId: 1, status: 'F', items: _items);
const _reopened = OrderFull(id: _id, number: 1901, customerId: 98, salesmanId: 1, items: _items);
const _cancelled = OrderFull(id: _id, number: 1901, customerId: 98, salesmanId: 1, status: 'C', items: _items);

const _negotiation = OrderNegotiation(orderId: _id, status: 'F');

const _nfseBlock = CancelPlanBlock(
    field: 'fiscal', message: 'A NFS-e está autorizada', barrier: FiscalBarrier(kind: FiscalBarrierKind.authorized));
const _nfeBlock = CancelPlanBlock(
    field: 'fiscal',
    message: 'A NF-e está autorizada',
    barrier: FiscalBarrier(kind: FiscalBarrierKind.authorized, branch: InvoiceBranch.merchandise));

/// As duas notas autorizadas — o bloco do SERVIÇO primeiro, como o setes-api manda.
const _both = InvoiceCancelPlan(orderId: _id, invoiceNumber: '704', blocks: [_nfseBlock, _nfeBlock]);

const _result = InvoiceCancelResult(orderId: _id, invoiceNumber: '704', event: 3);
const _nfeDone = InvoiceAuthorityCancelled(branch: InvoiceBranch.merchandise);
const _nfseDone = InvoiceAuthorityCancelled(branch: InvoiceBranch.service);

const _changed = Failure(message: 'forms.serviceOrder.fiscalSituationChanged', code: FiscalCodes.cancelPlanChanged);
const _refused = Failure(message: 'O fisco recusou o cancelamento', statusCode: 409, code: 'FISCAL_CANCEL_REFUSED');
const _network = NetworkFailure(detail: 'NETWORK · nfse-api');
const _notRecorded =
    Failure(message: 'O fisco respondeu e a resposta não foi gravada', statusCode: 409, code: FiscalCodes.outcomeNotRecorded);
const _blocked = Failure(
    message: 'A nota não pode ser cancelada',
    statusCode: 409,
    code: FiscalCodes.invoiceCancelBlocked,
    fields: [FailureField(field: 'title', message: 'Título 7650/1 tem baixa')]);
const _notCancellable =
    Failure(message: 'A nota já está cancelada', statusCode: 409, code: FiscalCodes.invoiceNotCancellable);

const _halfwayStands = OrderFiscalNotice('forms.order.cancelHalfwayNfseStands');
const _halfwayUnknown = OrderFiscalNotice('forms.order.cancelHalfwayNfseUnknown');
const _authorityDone = OrderFiscalNotice('forms.order.cancelAuthorityDoneInvoiceStands');

/// O detalhe com os botões travados (um ato em voo).
const _saving = OrderDetailState(order: _invoiced, negotiation: _negotiation, saving: true);

/// O detalhe RELIDO depois de uma execução da saga (o sinal de recarga andou).
OrderDetailState _reread([OrderFull order = _invoiced]) =>
    OrderDetailState(order: order, negotiation: _negotiation, fiscalEpoch: 1);

typedef _SagaAnswer = Either<InvoiceCancelFailure, InvoiceCancelOutcome>;

/// A resposta do passo no fisco de UM documento (`atAuthority`).
typedef _AuthorityAnswer = Either<InvoiceCancelFailure, InvoiceAuthorityCancelled>;

_SagaAnswer _stopped(InvoiceCancelStage stage, Failure failure,
        {InvoiceBranch? branch, List<InvoiceAuthorityCancelled> authority = const []}) =>
    Left(InvoiceCancelFailure(stage: stage, branch: branch, failure: failure, authority: authority));

class _NfeMock extends Mock implements NfeDatasource {}

class _NfseMock extends Mock implements NfseDatasource {}

Map<String, dynamic> _load(String lang) =>
    jsonDecode(File('assets/translations/$lang.json').readAsStringSync()) as Map<String, dynamic>;

void main() {
  late OrderRepoMock repo;
  late InvoiceCancelSagaMock saga;
  late OrderBloc bloc;
  late List<OrderState> states;
  late StreamSubscription<OrderState> sub;

  /// O que o `GET /api/orders/7` responde a cada leitura, em sequência (o
  /// último se repete): o pedido, ou a falha.
  void orderReads(List<Object> answers) {
    var i = 0;
    when(() => repo.getById(any())).thenAnswer((_) async {
      final answer = answers[i < answers.length ? i : answers.length - 1];
      i++;
      return answer is OrderFull ? Right<Failure, OrderFull>(answer) : Left<Failure, OrderFull>(answer as Failure);
    });
  }

  void sagaAnswers(_SagaAnswer answer) =>
      when(() => saga.call(any(), any(), standing: any(named: 'standing'))).thenAnswer((_) async => answer);

  /// Abre o detalhe do pedido faturado (o estado de partida de todo caso).
  Future<void> openDetail() async {
    bloc.add(const OrderViewRequested(_id));
    await pumpEventQueue();
    expect(bloc.state, const OrderDetailState(order: _invoiced, negotiation: _negotiation));
    states.clear();
  }

  /// O humano confirmou, com o motivo e o `standing` que a tela viu.
  Future<void> confirm({Set<InvoiceBranch> standing = const {_merchandise, _service}}) async {
    bloc.add(OrderInvoiceCancelRequested(orderId: _id, reason: _reason, standing: standing));
    await pumpEventQueue();
  }

  void authorityAnswers(_AuthorityAnswer answer) =>
      when(() => saga.atAuthority(any(), any(), any(), standing: any(named: 'standing')))
          .thenAnswer((_) async => answer);

  /// O humano deu o motivo no botão de UM documento.
  Future<void> confirmAt(InvoiceBranch branch, {Set<InvoiceBranch> standing = const {_merchandise, _service}}) async {
    bloc.add(OrderAuthorityCancelRequested(orderId: _id, reason: _reason, branch: branch, standing: standing));
    await pumpEventQueue();
  }

  void neverAtAuthority() =>
      verifyNever(() => saga.atAuthority(any(), any(), any(), standing: any(named: 'standing')));
  void neverTheChain() => verifyNever(() => saga.call(any(), any(), standing: any(named: 'standing')));

  setUpAll(() {
    registerFallbackValue(SearchCriteriaValues.empty);
    registerFallbackValue(InvoiceBranch.service);
    Localization.load(const Locale('pt'), translations: Translations(_load('pt')));
  });

  setUp(() {
    repo = OrderRepoMock();
    saga = InvoiceCancelSagaMock();
    orderReads([_invoiced]);
    when(() => repo.getNegotiation(any())).thenAnswer((_) async => const Right(_negotiation));
    when(() => repo.getList(any(), any(),
            page: any(named: 'page'), pageSize: any(named: 'pageSize'), criteria: any(named: 'criteria')))
        .thenAnswer((_) async => const Right(PagedResult<OrderListItem>(items: [], page: 1, pageSize: 20, total: 0)));
    bloc = buildOrderBloc(repo: repo, cancelSaga: saga);
    states = [];
    sub = bloc.stream.listen(states.add);
  });

  tearDown(() async {
    await sub.cancel();
    await bloc.close();
  });

  group('1º passo: o plano (D-F140)', () {
    test('pedir o plano: o one-shot com o plano e o número do pedido; nada é cancelado', () async {
      when(() => saga.plan(_id)).thenAnswer((_) async => const Right(_both));
      await openDetail();

      bloc.add(const OrderInvoiceCancelPlanRequested(_id));
      await pumpEventQueue();

      expect(states, const [
        _saving,
        OrderInvoiceCancelPlanReady(_both, documentNumber: '1901'),
        OrderDetailState(order: _invoiced, negotiation: _negotiation),
      ]);
      verify(() => saga.plan(_id)).called(1);
      verifyNever(() => saga.call(any(), any(), standing: any(named: 'standing')));
    });

    test('plano indisponível (503 da voz do fisco): a falha vai à ponte; nada é cancelado', () async {
      const unavailable =
          Failure(message: 'A voz do fisco está indisponível', statusCode: 503, code: FiscalCodes.voiceUnavailable);
      when(() => saga.plan(_id)).thenAnswer((_) async => const Left(unavailable));
      await openDetail();

      bloc.add(const OrderInvoiceCancelPlanRequested(_id));
      await pumpEventQueue();

      expect(states, const [
        _saving,
        OrderActionFailure(unavailable),
        OrderDetailState(order: _invoiced, negotiation: _negotiation),
      ]);
      verifyNever(() => saga.call(any(), any(), standing: any(named: 'standing')));
    });

    test('duplo clique: um plano só', () async {
      final gate = Completer<Either<Failure, InvoiceCancelPlan>>();
      when(() => saga.plan(_id)).thenAnswer((_) => gate.future);
      await openDetail();

      bloc
        ..add(const OrderInvoiceCancelPlanRequested(_id))
        ..add(const OrderInvoiceCancelPlanRequested(_id));
      await pumpEventQueue();
      gate.complete(const Right(_both));
      await pumpEventQueue();

      verify(() => saga.plan(_id)).called(1);
      expect(states.whereType<OrderInvoiceCancelPlanReady>(), hasLength(1));
    });

    test('o plano só abre sobre o detalhe que o pediu: com a tela na lista, some sem aviso', () async {
      final gate = Completer<Either<Failure, InvoiceCancelPlan>>();
      when(() => saga.plan(_id)).thenAnswer((_) => gate.future);
      await openDetail();

      bloc.add(const OrderInvoiceCancelPlanRequested(_id));
      await pumpEventQueue();
      bloc.add(const OrderBackToListPressed());
      await pumpEventQueue();
      gate.complete(const Right(_both));
      await pumpEventQueue();

      expect(states.whereType<OrderInvoiceCancelPlanReady>(), isEmpty);
      expect(bloc.state, isA<OrderListState>());
    });

    test('plano de um pedido que não é o do detalhe: nem se lê', () async {
      await openDetail();

      bloc.add(const OrderInvoiceCancelPlanRequested(999));
      await pumpEventQueue();

      expect(states, isEmpty);
      verifyNever(() => saga.plan(any()));
    });
  });

  group('2º passo: a saga, com o motivo e o standing que a tela viu', () {
    test('a saga recebe o pedido, o motivo e o standing do evento', () async {
      orderReads([_invoiced, _reopened]);
      sagaAnswers(const Right(InvoiceCancelOutcome(result: _result, authority: [_nfeDone, _nfseDone])));
      await openDetail();

      await confirm();

      verify(() => saga.call(_id, _reason, standing: {_merchandise, _service})).called(1);
    });

    test('sucesso com o pedido de volta a aberto: o texto de sempre e a aba Abertos', () async {
      orderReads([_invoiced, _reopened]);
      sagaAnswers(const Right(InvoiceCancelOutcome(result: _result, authority: [_nfeDone, _nfseDone])));
      await openDetail();

      await confirm();

      expect(states.take(2), const [_saving, OrderInvoiceCancelled(_result, orderStatus: 'A')]);
      expect((states[1] as OrderInvoiceCancelled).messageKey, 'forms.order.invoiceCancelled');
      final list = states.last as OrderListState;
      expect([list.status, list.page, list.loading], ['A', 1, false]);
      verify(() => repo.getList('A', '', page: 1, pageSize: null, criteria: SearchCriteriaValues.empty)).called(1);
    });

    test('sucesso com o pedido cancelado (nota com registro fiscal): o texto novo e o detalhe relido', () async {
      orderReads([_invoiced, _cancelled]);
      sagaAnswers(const Right(InvoiceCancelOutcome(result: _result, authority: [_nfeDone, _nfseDone])));
      await openDetail();

      await confirm();

      expect(states, [_saving, const OrderInvoiceCancelled(_result, orderStatus: 'C'), _reread(_cancelled)]);
      expect((states[1] as OrderInvoiceCancelled).messageKey, 'forms.order.invoiceCancelledOrderCancelled');
      verifyNever(() => repo.getList(any(), any(),
          page: any(named: 'page'), pageSize: any(named: 'pageSize'), criteria: any(named: 'criteria')));
    });

    test('sucesso e a releitura do pedido falha: texto neutro e a lista da aba corrente', () async {
      orderReads([_invoiced, const Failure(message: 'fora do ar', statusCode: 503)]);
      sagaAnswers(const Right(InvoiceCancelOutcome(result: _result)));
      await openDetail();

      await confirm(standing: const {});

      expect(states[1], const OrderInvoiceCancelled(_result));
      expect((states[1] as OrderInvoiceCancelled).messageKey, 'forms.serviceOrder.invoiceCancelled');
      expect(states.last, isA<OrderListState>());
    });

    test('os avisos de prazo do fisco e a pendência da nfe-api vão no aviso, depois do sucesso', () async {
      orderReads([_invoiced, _reopened]);
      sagaAnswers(const Right(InvoiceCancelOutcome(result: _result, authority: [
        InvoiceAuthorityCancelled(
            branch: InvoiceBranch.merchandise,
            warnings: ['FISCAL_CANCEL_DEADLINE: passaram 30 horas da autorização'],
            incident: 'file-conflict'),
        InvoiceAuthorityCancelled(
            branch: InvoiceBranch.service, warnings: ['Prazo de cancelamento do município já passou']),
      ])));
      await openDetail();

      await confirm();

      expect(states.sublist(1, 4), const [
        OrderInvoiceCancelled(_result, orderStatus: 'A'),
        OrderFiscalNotice('forms.fiscal.nfeIncident', detail: 'file-conflict'),
        OrderFiscalWarnings(
            ['FISCAL_CANCEL_DEADLINE: passaram 30 horas da autorização', 'Prazo de cancelamento do município já passou']),
      ]);
    });
  });

  group('a saga parou no plano relido (D-F149)', () {
    test('plano mudou: o aviso "a situação mudou" e o detalhe relido', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.plan, _changed, branch: _merchandise));
      await openDetail();

      await confirm();

      expect(states, [_saving, const OrderFiscalNotice('forms.serviceOrder.fiscalSituationChanged'), _reread()]);
    });

    test('o plano relido não se lê (503): a falha vai à ponte e o detalhe é relido', () async {
      const unavailable = Failure(message: 'A voz do fisco está indisponível', statusCode: 503);
      sagaAnswers(_stopped(InvoiceCancelStage.plan, unavailable, branch: _merchandise));
      await openDetail();

      await confirm();

      expect(states, [_saving, const OrderActionFailure(unavailable), _reread()]);
    });

    test('a NF-e cancelada e o plano relido passou a impedir: "a situação mudou" e o aviso do parcial', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.plan, _changed, branch: _service, authority: const [_nfeDone]));
      await openDetail();

      await confirm();

      expect(states,
          [_saving, const OrderFiscalNotice('forms.serviceOrder.fiscalSituationChanged'), _halfwayStands, _reread()]);
    });
  });

  group('a saga parou num fisco', () {
    test('a NF-e recusada: a frase da API; nada foi cancelado, nenhum aviso de parcial', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.authority, _refused, branch: _merchandise));
      await openDetail();

      await confirm();

      expect(states, [_saving, const OrderActionFailure(_refused), _reread()]);
    });

    test('desfecho desconhecido na NF-e: o aviso "consulte", com a frase da API', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.authority, _network, branch: _merchandise));
      await openDetail();

      await confirm();

      expect(states,
          [_saving, const OrderFiscalNotice('forms.fiscal.nfeOutcomeUnknown', detail: 'core.errors.network'), _reread()]);
    });

    test('a NF-e cancelada e a NFS-e recusada: a frase da API e o parcial "continua autorizada"', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.authority, _refused, branch: _service, authority: const [_nfeDone]));
      await openDetail();

      await confirm();

      expect(states, [_saving, const OrderActionFailure(_refused), _halfwayStands, _reread()]);
    });

    for (final unknown in const [_network, _notRecorded]) {
      test(
          'a NF-e cancelada e a NFS-e sem resposta conclusiva (${unknown.code ?? 'rede'}): "consulte" e o OUTRO '
          'parcial, nunca "continua autorizada"', () async {
        sagaAnswers(_stopped(InvoiceCancelStage.authority, unknown, branch: _service, authority: const [_nfeDone]));
        await openDetail();

        await confirm();

        expect(states, [
          _saving,
          OrderFiscalNotice('forms.fiscal.nfeOutcomeUnknown', detail: unknown.message),
          _halfwayUnknown,
          _reread(),
        ]);
        expect(states, isNot(contains(_halfwayStands)));
      });
    }

    test('a pendência da nfe-api (incident) vai no aviso também quando a saga para depois dela', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.authority, _refused,
          branch: _service,
          authority: const [InvoiceAuthorityCancelled(branch: InvoiceBranch.merchandise, incident: 'file-conflict')]));
      await openDetail();

      await confirm();

      expect(states, [
        _saving,
        const OrderActionFailure(_refused),
        _halfwayStands,
        const OrderFiscalNotice('forms.fiscal.nfeIncident', detail: 'file-conflict'),
        _reread(),
      ]);
    });
  });

  group('a saga parou na nota', () {
    test('409 com a lista, nada cancelado no fisco nesta execução: só a lista', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.invoice, _blocked));
      await openDetail();

      await confirm(standing: const {});

      expect(states, [_saving, const OrderInvoiceCancelFailure(_blocked), _reread()]);
    });

    test('409 com a lista e o fisco já cancelado nesta execução: a lista e o aviso "o fisco já cancelou"', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.invoice, _blocked, authority: const [_nfeDone, _nfseDone]));
      await openDetail();

      await confirm();

      expect(states, [_saving, const OrderInvoiceCancelFailure(_blocked), _authorityDone, _reread()]);
    });

    test('409 INVOICE_NOT_CANCELLABLE: "a situação mudou" e o detalhe relido — nunca "o fisco já cancelou"', () async {
      sagaAnswers(_stopped(InvoiceCancelStage.invoice, _notCancellable, authority: const [_nfeDone, _nfseDone]));
      await openDetail();

      await confirm();

      expect(states, [
        _saving,
        const OrderFiscalNotice('forms.serviceOrder.fiscalSituationChanged', detail: 'A nota já está cancelada'),
        _reread(),
      ]);
    });

    test('a nota sem resposta (rede) com o fisco já cancelado: a falha; ninguém diz que a nota ficou', () async {
      const down = NetworkFailure(detail: 'NETWORK · setes-api');
      sagaAnswers(_stopped(InvoiceCancelStage.invoice, down, authority: const [_nfeDone, _nfseDone]));
      await openDetail();

      await confirm();

      expect(states, [_saving, const OrderInvoiceCancelFailure(down), _reread()]);
    });
  });

  group('trava e sinal de recarga', () {
    test('duplo clique: uma saga só', () async {
      final gate = Completer<_SagaAnswer>();
      when(() => saga.call(any(), any(), standing: any(named: 'standing'))).thenAnswer((_) => gate.future);
      orderReads([_invoiced, _reopened]);
      await openDetail();

      bloc
        ..add(const OrderInvoiceCancelRequested(orderId: _id, reason: _reason, standing: {_merchandise, _service}))
        ..add(const OrderInvoiceCancelRequested(orderId: _id, reason: _reason, standing: {_merchandise, _service}));
      await pumpEventQueue();
      gate.complete(const Right(InvoiceCancelOutcome(result: _result)));
      await pumpEventQueue();

      verify(() => saga.call(any(), any(), standing: any(named: 'standing'))).called(1);
      expect(states.whereType<OrderInvoiceCancelled>(), hasLength(1));
    });

    test('com a saga em voo, pedir o plano de novo não faz nada', () async {
      final gate = Completer<_SagaAnswer>();
      when(() => saga.call(any(), any(), standing: any(named: 'standing'))).thenAnswer((_) => gate.future);
      await openDetail();

      bloc.add(const OrderInvoiceCancelRequested(orderId: _id, reason: _reason, standing: {_service}));
      await pumpEventQueue();
      bloc.add(const OrderInvoiceCancelPlanRequested(_id));
      await pumpEventQueue();
      gate.complete(_stopped(InvoiceCancelStage.plan, _changed, branch: _service));
      await pumpEventQueue();

      verifyNever(() => saga.plan(any()));
    });

    test('o sinal de recarga anda a cada execução da saga, e só nelas', () async {
      when(() => saga.plan(_id)).thenAnswer((_) async => const Right(_both));
      sagaAnswers(_stopped(InvoiceCancelStage.plan, _changed, branch: _merchandise));
      await openDetail();

      bloc.add(const OrderInvoiceCancelPlanRequested(_id));
      await pumpEventQueue();
      expect((bloc.state as OrderDetailState).fiscalEpoch, 0);
      await confirm();
      expect((bloc.state as OrderDetailState).fiscalEpoch, 1);
      await confirm();
      expect((bloc.state as OrderDetailState).fiscalEpoch, 2);
    });

    testWidgets('o painel da NF-e relê a voz quando o sinal muda, e só então', (tester) async {
      final nfe = _NfeMock();
      when(() => nfe.getView(any())).thenAnswer((_) async => const NfeFiscalView());
      Widget panel(int token) => MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: NfeFiscalPanel(invoiceId: _id, datasource: nfe, reloadToken: token),
              ),
            ),
          );

      await tester.pumpWidget(panel(0));
      await tester.pumpAndSettle();
      await tester.pumpWidget(panel(0));
      await tester.pumpAndSettle();
      verify(() => nfe.getView(_id)).called(1);

      await tester.pumpWidget(panel(1));
      await tester.pumpAndSettle();
      verify(() => nfe.getView(_id)).called(1);
    });

    testWidgets('o painel da NFS-e relê a voz quando o sinal muda, e só então', (tester) async {
      final nfse = _NfseMock();
      when(() => nfse.getView(any())).thenAnswer((_) async => const NfseFiscalView());
      Widget panel(int token) => MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: NfseFiscalPanel(invoiceId: _id, datasource: nfse, reloadToken: token),
              ),
            ),
          );

      await tester.pumpWidget(panel(0));
      await tester.pumpAndSettle();
      await tester.pumpWidget(panel(0));
      await tester.pumpAndSettle();
      verify(() => nfse.getView(_id)).called(1);

      await tester.pumpWidget(panel(1));
      await tester.pumpAndSettle();
      verify(() => nfse.getView(_id)).called(1);
    });
  });

  group('o botão de UM documento ("Cancelar … no fisco" — Q-NFE-P2-2)', () {
    const blocked = InvoiceCancelPlan(orderId: _id, invoiceNumber: '704', blocks: [
      CancelPlanBlock(field: 'title', message: 'Título 7650/1 tem baixa'),
      _nfseBlock,
      _nfeBlock,
    ]);

    test('o clique lê o PLANO: o one-shot com o plano, o ramo do botão e o número; nada vai ao fisco', () async {
      when(() => saga.plan(_id)).thenAnswer((_) async => const Right(_both));
      await openDetail();

      bloc.add(const OrderAuthorityCancelPlanRequested(_id, _service));
      await pumpEventQueue();

      expect(states, const [
        _saving,
        OrderAuthorityCancelPlanReady(_both, branch: _service, documentNumber: '1901'),
        OrderDetailState(order: _invoiced, negotiation: _negotiation),
      ]);
      expect(_both.authorityStep, AuthorityCancelStep.proceed);
      verify(() => saga.plan(_id)).called(1);
      neverAtAuthority();
      neverTheChain();
    });

    test('com bloqueio local o plano entregue manda LISTAR o que resolver; o fisco não é chamado', () async {
      when(() => saga.plan(_id)).thenAnswer((_) async => const Right(blocked));
      await openDetail();

      bloc.add(const OrderAuthorityCancelPlanRequested(_id, _merchandise));
      await pumpEventQueue();

      final ready = states.whereType<OrderAuthorityCancelPlanReady>().single;
      expect(ready.branch, _merchandise);
      expect(ready.plan.authorityStep, AuthorityCancelStep.listBlocks);
      neverAtAuthority();
      neverTheChain();
    });

    test('plano indisponível: a falha vai à ponte; nada vai ao fisco', () async {
      const unavailable =
          Failure(message: 'A voz do fisco está indisponível', statusCode: 503, code: FiscalCodes.voiceUnavailable);
      when(() => saga.plan(_id)).thenAnswer((_) async => const Left(unavailable));
      await openDetail();

      bloc.add(const OrderAuthorityCancelPlanRequested(_id, _service));
      await pumpEventQueue();

      expect(states, const [
        _saving,
        OrderActionFailure(unavailable),
        OrderDetailState(order: _invoiced, negotiation: _negotiation),
      ]);
      neverAtAuthority();
    });

    test('liberado: o motivo vai SÓ ao fisco do ramo, com o standing que a tela viu — nunca a cadeia', () async {
      authorityAnswers(const Right(_nfseDone));
      await openDetail();

      await confirmAt(_service);

      verify(() => saga.atAuthority(_id, _reason, _service, standing: {_merchandise, _service})).called(1);
      neverTheChain();
    });

    test('nenhuma nota autorizada vira barreira (homologação): o standing vazio segue para a saga', () async {
      authorityAnswers(const Right(_nfeDone));
      await openDetail();

      await confirmAt(_merchandise, standing: const {});

      verify(() => saga.atAuthority(_id, _reason, _merchandise, standing: <InvoiceBranch>{})).called(1);
      neverTheChain();
    });

    for (final (branch, done, key) in const [
      (_merchandise, _nfeDone, 'forms.fiscal.nfeCancelledApplyLocal'),
      (_service, _nfseDone, 'forms.fiscal.nfseCancelledApplyLocal'),
    ]) {
      test('sucesso (${branch.name}): o aviso "falta cancelar a nota" e o detalhe relido; a nota não é tocada',
          () async {
        authorityAnswers(Right(done));
        await openDetail();

        await confirmAt(branch);

        expect(states, [_saving, OrderFiscalNotice(key), _reread()]);
        neverTheChain();
      });
    }

    test('sucesso com aviso de prazo do fisco: vai no mesmo aviso, numa linha abaixo', () async {
      const deadline = 'FISCAL_CANCEL_DEADLINE: passaram 30 horas da autorização';
      authorityAnswers(const Right(InvoiceAuthorityCancelled(branch: InvoiceBranch.merchandise, warnings: [deadline])));
      await openDetail();

      await confirmAt(_merchandise);

      expect(
          states, [_saving, const OrderFiscalNotice('forms.fiscal.nfeCancelledApplyLocal', detail: deadline), _reread()]);
    });

    test('a pendência da nfe-api (incident): o cancelamento vale e a pendência vai em aviso próprio', () async {
      authorityAnswers(
          const Right(InvoiceAuthorityCancelled(branch: InvoiceBranch.merchandise, incident: 'file-conflict')));
      await openDetail();

      await confirmAt(_merchandise);

      expect(states, [
        _saving,
        const OrderFiscalNotice('forms.fiscal.nfeCancelledApplyLocal'),
        const OrderFiscalNotice('forms.fiscal.nfeIncident', detail: 'file-conflict'),
        _reread(),
      ]);
    });

    for (final unknown in const [_network, _notRecorded]) {
      test('desfecho desconhecido (${unknown.code ?? 'rede'}): "consulte" — nunca "cancelada no fisco"', () async {
        authorityAnswers(
            Left(InvoiceCancelFailure(stage: InvoiceCancelStage.authority, branch: _service, failure: unknown)));
        await openDetail();

        await confirmAt(_service);

        expect(states,
            [_saving, OrderFiscalNotice('forms.fiscal.nfeOutcomeUnknown', detail: unknown.message), _reread()]);
        expect(states.whereType<OrderFiscalNotice>().map((n) => n.messageKey),
            isNot(contains('forms.fiscal.nfseCancelledApplyLocal')));
      });
    }

    test('o fisco recusou: a frase da API; nada foi cancelado', () async {
      authorityAnswers(const Left(
          InvoiceCancelFailure(stage: InvoiceCancelStage.authority, branch: InvoiceBranch.merchandise, failure: _refused)));
      await openDetail();

      await confirmAt(_merchandise);

      expect(states, [_saving, const OrderActionFailure(_refused), _reread()]);
    });

    test('o plano relido antes do fisco mudou (D-F149): "a situação mudou" e o detalhe relido', () async {
      authorityAnswers(const Left(
          InvoiceCancelFailure(stage: InvoiceCancelStage.plan, branch: InvoiceBranch.service, failure: _changed)));
      await openDetail();

      await confirmAt(_service);

      expect(states, [_saving, const OrderFiscalNotice('forms.serviceOrder.fiscalSituationChanged'), _reread()]);
    });

    test('duplo clique: um fisco só; com o botão em voo, nem o "Cancelar nota" nem outro plano rodam', () async {
      final gate = Completer<_AuthorityAnswer>();
      when(() => saga.atAuthority(any(), any(), any(), standing: any(named: 'standing')))
          .thenAnswer((_) => gate.future);
      await openDetail();

      bloc
        ..add(const OrderAuthorityCancelRequested(orderId: _id, reason: _reason, branch: _service, standing: {_service}))
        ..add(const OrderAuthorityCancelRequested(orderId: _id, reason: _reason, branch: _service, standing: {_service}))
        ..add(const OrderInvoiceCancelRequested(orderId: _id, reason: _reason, standing: {_service}))
        ..add(const OrderInvoiceCancelPlanRequested(_id))
        ..add(const OrderAuthorityCancelPlanRequested(_id, _merchandise));
      await pumpEventQueue();
      gate.complete(const Right(_nfseDone));
      await pumpEventQueue();

      verify(() => saga.atAuthority(any(), any(), any(), standing: any(named: 'standing'))).called(1);
      neverTheChain();
      verifyNever(() => saga.plan(any()));
    });

    test('a ordem é livre e o sinal de recarga anda a cada ida ao fisco: a NFS-e antes da NF-e', () async {
      await openDetail();

      authorityAnswers(const Right(_nfseDone));
      await confirmAt(_service);
      expect((bloc.state as OrderDetailState).fiscalEpoch, 1);
      authorityAnswers(const Right(_nfeDone));
      await confirmAt(_merchandise, standing: const {_merchandise});
      expect((bloc.state as OrderDetailState).fiscalEpoch, 2);

      verifyInOrder([
        () => saga.atAuthority(_id, _reason, _service, standing: {_merchandise, _service}),
        () => saga.atAuthority(_id, _reason, _merchandise, standing: {_merchandise}),
      ]);
      neverTheChain();
    });
  });

  group('os botões por documento: a página, as peças e os textos (fonte)', () {
    String read(String path) => File(path).readAsStringSync().replaceAll('\r\n', '\n');
    final page = read('lib/app/modules/orders/presentation/page/order_page.dart');

    test("a página passa os callbacks do cancelar só com CurrentInterface.can('CANCELAR'), cada painel com o seu ramo",
        () {
      for (final branch in const ['merchandise', 'service']) {
        expect(
            page,
            contains('onCancelAtAuthority:\n'
                "                    CurrentInterface.can('CANCELAR') ? () => onCancelAtAuthority(InvoiceBranch.$branch) : null,"),
            reason: branch);
      }
      // os dois painéis entregam o clique; nenhum outro lugar da página o faz
      expect('onCancelAtAuthority('.allMatches(page), hasLength(2));
      expect("onApplyLocalCancel: CurrentInterface.can('CANCELAR') ? onCancelInvoice : null".allMatches(page),
          hasLength(2));
      expect(page, isNot(contains('canCancelAtAuthority')));
    });

    test('o clique do botão pede o PLANO; o motivo e a ida ao fisco só no passo "seguir" do plano', () {
      expect(
          page,
          contains('onCancelAtAuthority: (branch) => _bloc\n'
              '          .add(OrderAuthorityCancelPlanRequested(state.order.id, branch))'));
      final start = page.indexOf('Future<void> _onAuthorityCancelPlan(');
      final end = page.indexOf('List<String> _fiscalMessages(', start);
      expect(start, greaterThan(0));
      expect(end, greaterThan(start));
      final flow = page.substring(start, end);
      expect(flow, contains('switch (plan.authorityStep)'));
      final proceed = flow.indexOf('case AuthorityCancelStep.proceed:');
      expect(proceed, greaterThan(0));
      // o diálogo do motivo e o evento que vai ao fisco: uma vez na página, depois do "seguir"
      expect('showAuthorityCancelDialog('.allMatches(page), hasLength(1));
      expect('OrderAuthorityCancelRequested('.allMatches(page), hasLength(1));
      expect(flow.indexOf('showAuthorityCancelDialog('), greaterThan(proceed));
      expect(flow.indexOf('OrderAuthorityCancelRequested('), greaterThan(proceed));
      expect(flow, contains('standing: plan.standing'));
    });

    test('nenhuma peça do "No fisco" vai ao fisco para cancelar: sem caminho direto no painel nem no cubit', () {
      for (final path in const [
        'lib/app/shared/fiscal/nfe_fiscal_section.dart',
        'lib/app/shared/fiscal/nfse_fiscal_section.dart',
      ]) {
        final src = read(path);
        expect(src, isNot(contains('canCancelAtAuthority')), reason: path);
        expect(src, isNot(contains('_askCancel')), reason: path);
        expect(src, isNot(contains('_cubit.cancel(')), reason: path);
        expect(src, isNot(contains('showCancelInvoiceDialog(')), reason: path);
      }
      for (final path in const [
        'lib/app/shared/fiscal/nfe_fiscal_cubit.dart',
        'lib/app/shared/fiscal/nfse_fiscal_cubit.dart',
      ]) {
        expect(read(path), isNot(contains('datasource.cancel(')), reason: path);
      }
    });

    test('os quatro textos novos existem em pt e en (forms.fiscal); só o título leva o número', () {
      const withNumber = {
        'nfseCancel': false,
        'nfseCancelTitle': true,
        'nfseCancelledApplyLocal': false,
        'nfseLocalCancelPending': false,
      };
      for (final lang in const ['pt', 'en']) {
        final fiscal = (_load(lang)['forms'] as Map<String, dynamic>)['fiscal'] as Map<String, dynamic>;
        for (final entry in withNumber.entries) {
          final text = fiscal[entry.key] as String?;
          expect(text, isNotNull, reason: '$lang ${entry.key}');
          expect(text!.contains('{}'), entry.value, reason: '$lang ${entry.key}');
          expect(text.toLowerCase(), isNot(contains('conjugad')), reason: '$lang ${entry.key}');
        }
      }
      final pt = (_load('pt')['forms'] as Map<String, dynamic>)['fiscal'] as Map<String, dynamic>;
      expect(pt['nfseCancel'], 'Cancelar NFS-e no fisco');
      expect(pt['nfseCancelTitle'], 'Cancelar no fisco a NFS-e do documento {}');
    });

    test('nenhum "conjugad" nas peças comuns do "No fisco" (SETES-APP#42)', () {
      final files = Directory('lib/app/shared/fiscal').listSync().whereType<File>().toList();
      expect(files, isNotEmpty);
      for (final file in files) {
        expect(file.readAsStringSync().toLowerCase(), isNot(contains('conjugad')), reason: file.path);
      }
    });
  });

  group('a página do pedido e os textos (fonte)', () {
    final page =
        File('lib/app/modules/orders/presentation/page/order_page.dart').readAsStringSync().replaceAll('\r\n', '\n');
    final planStart = page.indexOf('Future<void> _onCancelPlan(');
    final planEnd = page.indexOf('void _onInvoiceCancelFailure(', planStart);

    test('"Cancelar nota" e "Aplicar o cancelamento na nota" pedem o PLANO; o motivo só vem depois dele', () {
      expect(planStart, greaterThan(0));
      expect(planEnd, greaterThan(planStart));
      final flow = page.substring(planStart, planEnd);

      expect(page, contains('onCancelInvoice: () =>\n          _bloc.add(OrderInvoiceCancelPlanRequested(state.order.id))'));
      expect(flow, contains('switch (plan.cancelStep)'));
      // o motivo e a confirmação só existem dentro do fluxo do plano
      expect('showCancelInvoiceDialog('.allMatches(page), hasLength(2));
      expect('showCancelInvoiceDialog('.allMatches(flow), hasLength(2));
      expect('OrderInvoiceCancelRequested('.allMatches(page), hasLength(2));
      expect('OrderInvoiceCancelRequested('.allMatches(flow), hasLength(2));
      // com nota autorizada, a saga recebe o standing do plano; sem, vazio
      expect(flow, contains('standing: standing'));
      expect(flow, contains('standing: const {}'));
    });

    test('o mínimo de 15 do motivo só vale com a NF-e entre as notas que vão ao fisco (RF-NFE-80)', () {
      final flow = page.substring(planStart, planEnd);
      expect(flow, contains('final nfe = standing.contains(InvoiceBranch.merchandise);'));
      expect(flow, contains('minLength: nfe ? nfeCancelReasonMin : null'));
      expect(flow, contains("tooShortKey: nfe ? 'forms.fiscal.nfeCancelReasonTooShort' : null"));
    });

    test('os dois painéis recebem o sinal de recarga do detalhe', () {
      expect('reloadToken: state.fiscalEpoch'.allMatches(page), hasLength(2));
    });

    test('a cadeia antiga do cancelamento saiu do módulo do pedido', () {
      expect(File('lib/app/modules/orders/domain/usecase/order_billing_cancel.dart').existsSync(), isFalse);
      for (final path in const [
        'lib/app/modules/orders/orders_module.dart',
        'lib/app/modules/orders/domain/repository/order_repository.dart',
        'lib/app/modules/orders/data/repository/order_repository_impl.dart',
        'lib/app/modules/orders/data/datasource/order_datasource.dart',
        'lib/app/modules/orders/presentation/bloc/order_bloc.dart',
      ]) {
        expect(File(path).readAsStringSync(), isNot(contains('billingCancel')), reason: path);
      }
    });

    test('os textos novos existem em pt e en, com o número da nota onde há, e sem "conjugad"', () {
      const withNumber = {
        'invoiceCancelledOrderCancelled': true,
        'cancelAtAuthorityAskBoth': true,
        'cancelAtAuthorityAskNfe': true,
        'cancelHalfwayNfseStands': false,
        'cancelHalfwayNfseUnknown': false,
        'cancelAuthorityDoneInvoiceStands': false,
      };
      for (final lang in const ['pt', 'en']) {
        final order = (_load(lang)['forms'] as Map<String, dynamic>)['order'] as Map<String, dynamic>;
        for (final entry in withNumber.entries) {
          final text = order[entry.key] as String?;
          expect(text, isNotNull, reason: '$lang ${entry.key}');
          expect(text!.contains('{}'), entry.value, reason: '$lang ${entry.key}');
          expect(text.toLowerCase(), isNot(contains('conjugad')), reason: '$lang ${entry.key}');
        }
      }
      expect(page, isNot(contains('cancelamento conjugado')));
    });
  });
}
