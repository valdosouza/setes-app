import 'package:flutter_test/flutter_test.dart';

import 'package:setes_web/app/modules/service_orders/domain/entity/service_order_fiscal_entity.dart'
    as via_os;
import 'package:setes_web/app/shared/fiscal/fiscal.dart';

/// NFE.E1.P2 mudança 1: o PLANO de cancelamento da nota mora em `shared/fiscal`
/// (D-F139: 2º consumidor) e lê UMA barreira por ramo da nota — a venda com
/// mercadoria e serviço emite duas notas (NF-e e NFS-e). O próximo passo da
/// tela sai SÓ do plano (D-F142, D-F150): nada aqui olha ambiente nem estado.
void main() {
  // o bloco `fiscal` como o setes-api manda (`invoice-cancel.ts:75-80`):
  // `branch` só vem no bloco da NF-e; ausente = serviço (NFS-e)
  Map<String, dynamic> fiscal(String kind, {Object? branch}) => {
        'field': 'fiscal',
        'message': 'frase do servidor',
        'ref': 'fiscal',
        'barrier': {
          'kind': kind,
          'attempt': 1,
          if (branch != null) 'branch': branch,
        },
      };

  const title = {'field': 'title', 'message': 'Título 7650/1 tem baixa — estorne antes', 'ref': '7650/1'};

  InvoiceCancelPlan plan({
    List<Map<String, dynamic>> blocks = const [],
    bool cancellable = false,
    Map<String, dynamic> effects = const {'touchesCash': false},
  }) =>
      InvoiceCancelPlan.fromJson({
        'orderId': 7, 'invoiceNumber': 704, 'cancellable': cancellable,
        'fiscalRecord': false, 'blocks': blocks, 'effects': effects,
      });

  group('leitura do plano', () {
    test('sem bloco fiscal: nenhuma barreira, nada segura no fisco', () {
      final p = plan(cancellable: true);
      expect(p.fiscalBarriers, isEmpty);
      expect(p.standing, isEmpty);
      expect(p.localBlocks, isEmpty);
    });

    test('um bloco sem `branch` = a NFS-e (serviço); `branch: service` explícito também', () {
      final p = plan(blocks: [fiscal('authorized')]);
      expect(p.fiscalBarriers.single.branch, InvoiceBranch.service);
      expect(p.fiscalBarriers.single.kind, FiscalBarrierKind.authorized);
      expect(p.standing, {InvoiceBranch.service});

      final explicit = plan(blocks: [fiscal('authorized', branch: 'service')]);
      expect(explicit.fiscalBarriers.single.branch, InvoiceBranch.service);
    });

    test('duas notas autorizadas: uma barreira por ramo, na ordem do servidor (o serviço PRIMEIRO)', () {
      final p = plan(blocks: [fiscal('authorized'), fiscal('authorized', branch: 'merchandise')]);
      expect(p.fiscalBarriers.map((b) => b.branch).toList(), [InvoiceBranch.service, InvoiceBranch.merchandise]);
      expect(p.standing, {InvoiceBranch.service, InvoiceBranch.merchandise});
    });

    test('`branch` que o build não conhece vira unknown — nunca serviço', () {
      final p = plan(blocks: [fiscal('authorized', branch: 'transporte')]);
      expect(p.fiscalBarriers.single.branch, InvoiceBranch.unknown);
      final wrongType = plan(blocks: [fiscal('authorized', branch: 3)]);
      expect(wrongType.fiscalBarriers.single.branch, InvoiceBranch.unknown);
    });

    test('os kinds do servidor, com o `unanswered` (D-NE270); valor novo vira unknown', () {
      for (final (raw, kind) in [
        ('authorized', FiscalBarrierKind.authorized),
        ('in-flight', FiscalBarrierKind.inFlight),
        ('cancel-in-flight', FiscalBarrierKind.cancelInFlight),
        ('reconfirm', FiscalBarrierKind.reconfirm),
        ('unanswered', FiscalBarrierKind.unanswered),
        ('novo', FiscalBarrierKind.unknown),
      ]) {
        final p = plan(blocks: [fiscal(raw, branch: 'merchandise')]);
        expect(p.fiscalBarriers.single.kind, kind, reason: raw);
        expect(p.fiscalBarriers.single.attempt, 1);
      }
    });

    test('bloco fiscal SEM barreira tipada = barreira desconhecida (nunca "o fisco não barra")', () {
      final p = plan(blocks: [
        {'field': 'fiscal', 'message': 'o fisco impede', 'ref': 'fiscal'},
      ]);
      expect(p.fiscalBarriers.single.kind, FiscalBarrierKind.unknown);
      expect(p.standing, isEmpty);
    });

    test('`standing` conta só o documento AUTORIZADO; o que está em andamento não entra', () {
      final p = plan(blocks: [fiscal('authorized'), fiscal('in-flight', branch: 'merchandise')]);
      expect(p.standing, {InvoiceBranch.service});
    });

    test('a barreira é igual por valor, ramo incluído (padrão = serviço)', () {
      expect(const FiscalBarrier(kind: FiscalBarrierKind.authorized),
          const FiscalBarrier(kind: FiscalBarrierKind.authorized, branch: InvoiceBranch.service));
      expect(const FiscalBarrier(kind: FiscalBarrierKind.authorized),
          isNot(const FiscalBarrier(kind: FiscalBarrierKind.authorized, branch: InvoiceBranch.merchandise)));
    });

    test('withOrderId troca só o id (resposta sem `orderId` leva o id que a tela pediu)', () {
      final p = InvoiceCancelPlan.fromJson({
        'cancellable': true, 'blocks': [fiscal('authorized')], 'effects': {'touchesCash': true, 'cashierOpen': true},
      });
      expect(p.orderId, 0);
      final fixed = p.withOrderId(7);
      expect(fixed.orderId, 7);
      expect(fixed.blocks, p.blocks);
      expect(fixed.cashierOpen, isTrue);
      expect(fixed.cancellable, isTrue);
    });
  });

  group('o próximo passo da tela, só pelo plano', () {
    // (nome, plano, ir ao fisco é seguro?, passo do "Cancelar nota", passo do botão de um documento)
    final cases = <(String, InvoiceCancelPlan, bool, InvoiceCancelStep, AuthorityCancelStep)>[
      (
        'sem bloco fiscal e cancelável (homologação, ou nota sem documento no fisco): só a nota; o botão segue',
        plan(cancellable: true),
        true, InvoiceCancelStep.localOnly, AuthorityCancelStep.proceed,
      ),
      (
        'só a NFS-e autorizada: pergunta e vai ao fisco',
        plan(blocks: [fiscal('authorized')]),
        true, InvoiceCancelStep.askAuthority, AuthorityCancelStep.proceed,
      ),
      (
        'só a NF-e autorizada: pergunta e vai ao fisco',
        plan(blocks: [fiscal('authorized', branch: 'merchandise')]),
        true, InvoiceCancelStep.askAuthority, AuthorityCancelStep.proceed,
      ),
      (
        'as duas autorizadas (produção), o serviço primeiro no array: pergunta e vai ao fisco',
        plan(blocks: [fiscal('authorized'), fiscal('authorized', branch: 'merchandise')]),
        true, InvoiceCancelStep.askAuthority, AuthorityCancelStep.proceed,
      ),
      (
        'autorizada em ramo DESCONHECIDO: não libera — mostra a frase do servidor',
        plan(blocks: [fiscal('authorized', branch: 'transporte')]),
        false, InvoiceCancelStep.authorityMessage, AuthorityCancelStep.authorityMessage,
      ),
      (
        'a NFS-e autorizada e a NF-e em ramo desconhecido autorizada: uma barreira que não libera segura tudo',
        plan(blocks: [fiscal('authorized'), fiscal('authorized', branch: 'transporte')]),
        false, InvoiceCancelStep.authorityMessage, AuthorityCancelStep.authorityMessage,
      ),
      (
        'NF-e sem resposta conclusiva (`unanswered`): mostra a frase do servidor',
        plan(blocks: [fiscal('unanswered', branch: 'merchandise')]),
        false, InvoiceCancelStep.authorityMessage, AuthorityCancelStep.authorityMessage,
      ),
      (
        'a NFS-e autorizada e a NF-e em andamento: nada vai ao fisco',
        plan(blocks: [fiscal('authorized'), fiscal('in-flight', branch: 'merchandise')]),
        false, InvoiceCancelStep.authorityMessage, AuthorityCancelStep.authorityMessage,
      ),
      (
        'bloco fiscal sem barreira tipada: mostra a frase do servidor',
        plan(blocks: [
          {'field': 'fiscal', 'message': 'o fisco impede', 'ref': 'fiscal'},
        ]),
        false, InvoiceCancelStep.authorityMessage, AuthorityCancelStep.authorityMessage,
      ),
      (
        'bloqueio LOCAL com as duas autorizadas: lista o que resolver (o local recusaria depois do fisco)',
        plan(blocks: [fiscal('authorized'), fiscal('authorized', branch: 'merchandise'), title]),
        false, InvoiceCancelStep.listBlocks, AuthorityCancelStep.listBlocks,
      ),
      (
        'bloqueio LOCAL sem barreira (homologação): lista o que resolver — o botão não vai ao fisco',
        plan(blocks: [title]),
        false, InvoiceCancelStep.listBlocks, AuthorityCancelStep.listBlocks,
      ),
      (
        'caixa FECHADO (o cancelamento toca o caixa) com a NF-e autorizada: lista o que resolver',
        plan(blocks: [fiscal('authorized', branch: 'merchandise')], effects: {'touchesCash': true, 'cashierOpen': false}),
        false, InvoiceCancelStep.listBlocks, AuthorityCancelStep.listBlocks,
      ),
      (
        'caixa FECHADO sem barreira: lista o que resolver',
        plan(cancellable: true, effects: {'touchesCash': true, 'cashierOpen': false}),
        false, InvoiceCancelStep.listBlocks, AuthorityCancelStep.listBlocks,
      ),
      (
        'caixa ABERTO com as duas autorizadas: segue',
        plan(blocks: [fiscal('authorized'), fiscal('authorized', branch: 'merchandise')],
            effects: {'touchesCash': true, 'cashierOpen': true}),
        true, InvoiceCancelStep.askAuthority, AuthorityCancelStep.proceed,
      ),
      (
        'sem bloqueio e sem barreira, mas `cancellable: false`: diz que não cabe e NÃO pede o motivo',
        plan(cancellable: false),
        false, InvoiceCancelStep.notCancellable, AuthorityCancelStep.notCancellable,
      ),
    ];

    for (final (name, p, clear, cancelStep, authorityStep) in cases) {
      test(name, () {
        expect(p.clearToCancel, clear, reason: 'clearToCancel');
        expect(p.cancelStep, cancelStep, reason: 'Cancelar nota');
        expect(p.authorityStep, authorityStep, reason: 'botão de um documento');
      });
    }

    test('nenhuma barreira que não seja "autorizada" libera o fisco, em nenhum ramo', () {
      for (final kind in ['in-flight', 'cancel-in-flight', 'reconfirm', 'unanswered', 'novo']) {
        for (final branch in [null, 'merchandise']) {
          final p = plan(blocks: [fiscal(kind, branch: branch)]);
          expect(p.clearToCancel, isFalse, reason: '$kind/$branch');
          expect(p.cancelStep, InvoiceCancelStep.authorityMessage, reason: '$kind/$branch');
          expect(p.authorityStep, AuthorityCancelStep.authorityMessage, reason: '$kind/$branch');
        }
      }
    });
  });

  group('a OS segue lendo o plano comum pelos nomes dela', () {
    test('o plano, a barreira e os códigos da OS SÃO os da peça comum', () {
      final via_os.ServiceOrderCancelPlan p = plan(blocks: [fiscal('authorized')]);
      expect(p, isA<InvoiceCancelPlan>());
      expect(via_os.FiscalCodes.cancelPlanChanged, FiscalCodes.cancelPlanChanged);
      expect(via_os.FiscalBarrierKind.unanswered, FiscalBarrierKind.unanswered);
    });

    test('a OS olha UMA barreira (a do primeiro bloco fiscal) — o comportamento de antes', () {
      final none = via_os.ServiceOrderCancelPlan.fromJson({'orderId': 1, 'cancellable': true});
      expect(none.fiscalBarrier, isNull);
      expect(none.onlyAuthorityStands, isFalse);

      final one = plan(blocks: [fiscal('authorized')]);
      expect(one.fiscalBarrier!.kind, FiscalBarrierKind.authorized);
      expect(one.onlyAuthorityStands, isTrue);

      // com duas notas a OS só enxerga a primeira barreira — por isso a venda lê `fiscalBarriers`
      final two = plan(blocks: [fiscal('in-flight'), fiscal('authorized', branch: 'merchandise')]);
      expect(two.fiscalBarrier!.kind, FiscalBarrierKind.inFlight);
      expect(two.fiscalBarriers, hasLength(2));

      final untyped = plan(blocks: [
        {'field': 'fiscal', 'message': 'o fisco impede', 'ref': 'fiscal'},
      ]);
      expect(untyped.fiscalBarrier!.kind, FiscalBarrierKind.unknown);

      final blocked = plan(blocks: [fiscal('authorized'), title]);
      expect(blocked.onlyAuthorityStands, isFalse);
    });

    test('`unanswered` na OS nunca libera a saga dela (antes caía em unknown: mesmo efeito)', () {
      final p = plan(blocks: [fiscal('unanswered')]);
      expect(p.fiscalBarrier!.kind, FiscalBarrierKind.unanswered);
      expect(p.onlyAuthorityStands, isFalse);
    });
  });
}
