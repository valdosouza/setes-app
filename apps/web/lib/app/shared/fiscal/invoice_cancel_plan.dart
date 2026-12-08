import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

/// O PLANO de cancelamento da nota (ERP — setes-api,
/// `GET /api/billing/:orderId/cancel-plan`) — peça comum de `shared/fiscal`
/// (NFE.E1.P2; D-F139: sobe no 2º consumidor — a OS foi o 1º, o pedido é o
/// 2º). Morou em `service_orders/domain/entity/service_order_fiscal_entity.dart`
/// até a NFE.E1.P2, onde os nomes antigos seguem como `typedef` e reexport.
///
/// O app NUNCA decide fato fiscal (D-F142, D-F150): quem diz se algo segura a
/// nota é o servidor, pela BARREIRA de cada bloco `fiscal`. Uma venda com
/// mercadoria e serviço emite DUAS notas (NF-e e NFS-e — `SETES-APP#42`): o
/// plano traz uma barreira por RAMO da nota, e a tela e a saga leem todas.

T? _optionalBlock<T>(
        Object? raw, T Function(Map<String, dynamic> json) fromJson) =>
    raw is Map<String, dynamic> ? fromJson(raw) : null;

/// O RAMO da nota que um documento fiscal cobre (`barrier.branch` do plano).
enum InvoiceBranch {
  /// Serviço — a NFS-e (nfse-api). O servidor manda este ramo SEM `branch`.
  service,

  /// Mercadoria — a NF-e (nfe-api): `branch: 'merchandise'`.
  merchandise,

  /// Valor que este build não conhece (API mais nova) — nunca libera ato no
  /// fisco: a tela mostra a mensagem do servidor.
  unknown;

  static InvoiceBranch parse(Object? raw) => switch (raw) {
        null || 'service' => InvoiceBranch.service,
        'merchandise' => InvoiceBranch.merchandise,
        _ => InvoiceBranch.unknown,
      };
}

/// D-F141: a barreira fiscal TIPADA do plano — a AÇÃO que a tela oferece.
enum FiscalBarrierKind {
  /// Documento autorizado no fisco (produção) — cancele-o no fisco primeiro.
  authorized,

  /// Transmissão em andamento — aguarde a voz do fisco.
  inFlight,

  /// Pedido de cancelamento sem resposta — consulte o documento no fisco.
  cancelInFlight,

  /// Envio interrompido sem prova de que a NFS-e não existe — reconfira.
  reconfirm,

  /// A NF-e sem resposta conclusiva do fisco (D-NE270) — consulte antes; o
  /// cancelamento da nota fica barrado.
  unanswered,

  /// Valor que este build não conhece — mostra a mensagem, sem ação.
  unknown;

  static FiscalBarrierKind parse(Object? raw) => switch (raw) {
        'authorized' => FiscalBarrierKind.authorized,
        'in-flight' => FiscalBarrierKind.inFlight,
        'cancel-in-flight' => FiscalBarrierKind.cancelInFlight,
        'reconfirm' => FiscalBarrierKind.reconfirm,
        'unanswered' => FiscalBarrierKind.unanswered,
        _ => FiscalBarrierKind.unknown,
      };
}

class FiscalBarrier extends Equatable {
  const FiscalBarrier({
    required this.kind,
    this.reason,
    this.attempt,
    this.branch = InvoiceBranch.service,
  });

  final FiscalBarrierKind kind;

  /// Motivo do veredito da reconferência (só em [FiscalBarrierKind.reconfirm]).
  final String? reason;
  final int? attempt;

  /// De qual documento é a barreira (ausente no plano = serviço).
  final InvoiceBranch branch;

  /// Só esta barreira deixa a tela oferecer o cancelamento no fisco: o
  /// documento está autorizado E o ramo é um que este build sabe cancelar.
  bool get releasesAuthorityCancel =>
      kind == FiscalBarrierKind.authorized && branch != InvoiceBranch.unknown;

  factory FiscalBarrier.fromJson(Map<String, dynamic> json) => FiscalBarrier(
        kind:    FiscalBarrierKind.parse(json['kind']),
        reason:  json['reason']?.toString(),
        attempt: jsonInt(json['attempt']),
        branch:  InvoiceBranch.parse(json['branch']),
      );

  @override
  List<Object?> get props => [kind, reason, attempt, branch];
}

/// Um bloqueio do plano (título baixado, boleto, cheque, devolução, OS do
/// cliente aberta, fisco) — a mensagem é a do servidor.
class CancelPlanBlock extends Equatable {
  const CancelPlanBlock({
    required this.field,
    required this.message,
    this.ref = '',
    this.barrier,
  });

  final String field;
  final String message;
  final String ref;

  /// Só no bloco `fiscal` (D-F141).
  final FiscalBarrier? barrier;

  factory CancelPlanBlock.fromJson(Map<String, dynamic> json) =>
      CancelPlanBlock(
        field:   json['field']?.toString() ?? '',
        message: json['message']?.toString() ?? '',
        ref:     json['ref']?.toString() ?? '',
        barrier: _optionalBlock(json['barrier'], FiscalBarrier.fromJson),
      );

  @override
  List<Object?> get props => [field, message, ref, barrier];
}

/// O próximo passo da TELA no "Cancelar nota" (e no "Aplicar o cancelamento na
/// nota" — D-F140), lido SÓ do plano ([InvoiceCancelPlan.cancelStep]).
enum InvoiceCancelStep {
  /// Há bloqueio local (título, boleto, cheque…) ou o caixa está fechado:
  /// listar o que resolver. Nada vai ao fisco.
  listBlocks,

  /// O fisco barra e não há ato a oferecer aqui (em andamento, cancelamento em
  /// andamento, reconferir, sem resposta, barreira ou ramo que este build não
  /// conhece): mostrar a frase do servidor.
  authorityMessage,

  /// Sem bloqueio e sem barreira, mas o servidor disse que não cabe cancelar:
  /// dizer isso, sem pedir o motivo.
  notCancellable,

  /// Só documentos autorizados seguram a nota: perguntar, pedir o motivo e
  /// cancelar no fisco cada ramo de [InvoiceCancelPlan.standing]; depois a nota.
  askAuthority,

  /// Nada no fisco segura a nota: pedir o motivo e cancelar a nota.
  localOnly,
}

/// O próximo passo da TELA no botão de UM documento ("Cancelar … no fisco"),
/// lido SÓ do plano ([InvoiceCancelPlan.authorityStep]). D-F29: o plano vem
/// antes do fisco — com algo impedindo o cancelamento da nota, o fisco
/// cancelaria e a nota ficaria.
enum AuthorityCancelStep {
  /// Há bloqueio local ou o caixa está fechado: listar o que resolver.
  listBlocks,

  /// Outra barreira do fisco impede (ver [InvoiceCancelStep.authorityMessage]).
  authorityMessage,

  /// Sem bloqueio e sem barreira, mas o servidor disse que não cabe cancelar.
  notCancellable,

  /// Nada impede o cancelamento da nota depois: pedir o motivo e ir ao fisco
  /// do documento, com o [InvoiceCancelPlan.standing] que a tela viu.
  proceed,
}

/// O PLANO de cancelamento: o MESMO cálculo do POST (D-F128). A tela decide o
/// próximo passo só por ele ([cancelStep], [authorityStep]) e a saga o relê
/// imediatamente antes de cada fisco (D-F149, [clearToCancel]).
class InvoiceCancelPlan extends Equatable {
  const InvoiceCancelPlan({
    required this.orderId,
    this.invoiceNumber,
    this.cancellable = false,
    this.blocks = const [],
    this.fiscalRecord = false,
    this.touchesCash = false,
    this.cashierOpen,
  });

  final int orderId;
  final String? invoiceNumber;
  final bool cancellable;
  final List<CancelPlanBlock> blocks;

  /// D3/D4: com registro fiscal a nota FICA (evento C) e o pedido vira 'C'.
  final bool fiscalRecord;
  final bool touchesCash;

  /// D16 do operador (F2A3-SOC-12): null quando o cancelamento não toca o caixa.
  final bool? cashierOpen;

  /// As barreiras fiscais do plano, UMA por bloco `fiscal` (uma por ramo da
  /// nota; vazio = o fisco não barra). Bloco `fiscal` SEM barreira tipada =
  /// barreira DESCONHECIDA (F2B-ADV-09 — nunca "o fisco não barra").
  List<FiscalBarrier> get fiscalBarriers => [
        for (final b in blocks)
          if (b.field == 'fiscal')
            b.barrier ?? const FiscalBarrier(kind: FiscalBarrierKind.unknown),
      ];

  /// Os ramos cujo documento está AUTORIZADO no fisco e por isso segura a nota
  /// — o que a tela mostra ao humano e a saga espera reencontrar.
  Set<InvoiceBranch> get standing => {
        for (final b in fiscalBarriers)
          if (b.kind == FiscalBarrierKind.authorized) b.branch,
      };

  /// Bloqueios que NÃO são do fisco (título, boleto, cheque…).
  List<CancelPlanBlock> get localBlocks =>
      blocks.where((b) => b.field != 'fiscal').toList();

  /// Ir ao fisco é seguro: nada local impede cancelar a nota depois, o caixa
  /// (se tocar) está aberto e TODA barreira fiscal é de documento autorizado
  /// em ramo conhecido (R-B4). Sem barreira nenhuma, só vale com o servidor
  /// dizendo que a nota é cancelável.
  bool get clearToCancel {
    if (localBlocks.isNotEmpty || cashierOpen == false) return false;
    final barriers = fiscalBarriers;
    if (barriers.isEmpty) return cancellable;
    return barriers.every((b) => b.releasesAuthorityCancel);
  }

  /// O próximo passo do "Cancelar nota" (e do "Aplicar o cancelamento na nota").
  InvoiceCancelStep get cancelStep {
    if (localBlocks.isNotEmpty || cashierOpen == false) return InvoiceCancelStep.listBlocks;
    final barriers = fiscalBarriers;
    if (barriers.isEmpty) {
      return cancellable ? InvoiceCancelStep.localOnly : InvoiceCancelStep.notCancellable;
    }
    return barriers.every((b) => b.releasesAuthorityCancel)
        ? InvoiceCancelStep.askAuthority
        : InvoiceCancelStep.authorityMessage;
  }

  /// O próximo passo do botão de UM documento ("Cancelar … no fisco").
  AuthorityCancelStep get authorityStep {
    if (localBlocks.isNotEmpty || cashierOpen == false) return AuthorityCancelStep.listBlocks;
    final barriers = fiscalBarriers;
    if (barriers.isEmpty) {
      return cancellable ? AuthorityCancelStep.proceed : AuthorityCancelStep.notCancellable;
    }
    return barriers.every((b) => b.releasesAuthorityCancel)
        ? AuthorityCancelStep.proceed
        : AuthorityCancelStep.authorityMessage;
  }

  /// O mesmo plano com o id que a TELA pediu (F2B-ADV-09: resposta sem
  /// `orderId` virava 0 e a saga iria para a nota 0).
  InvoiceCancelPlan withOrderId(int id) => InvoiceCancelPlan(
        orderId: id, invoiceNumber: invoiceNumber, cancellable: cancellable, blocks: blocks,
        fiscalRecord: fiscalRecord, touchesCash: touchesCash, cashierOpen: cashierOpen,
      );

  factory InvoiceCancelPlan.fromJson(Map<String, dynamic> json) {
    final effects = json['effects'] as Map<String, dynamic>? ?? const {};
    return InvoiceCancelPlan(
      orderId:       jsonInt(json['orderId']) ?? 0,
      invoiceNumber: json['invoiceNumber']?.toString(),
      cancellable:   json['cancellable'] == true,
      blocks: (json['blocks'] as List<dynamic>? ?? [])
          .map((e) => CancelPlanBlock.fromJson(e as Map<String, dynamic>))
          .toList(),
      fiscalRecord: json['fiscalRecord'] == true,
      touchesCash:  effects['touchesCash'] == true,
      cashierOpen:  effects['cashierOpen'] is bool ? effects['cashierOpen'] as bool : null,
    );
  }

  @override
  List<Object?> get props => [
        orderId, invoiceNumber, cancellable, blocks, fiscalRecord, touchesCash,
        cashierOpen,
      ];
}

/// Resultado do CANCELAMENTO da nota no ERP (setes-api,
/// `POST /api/billing/cancel`): o número da nota, o evento C e o que a API
/// desfez junto. Nasceu no pedido como `OrderBillingCancel`, que segue lá como
/// `typedef` (NFE.E1.P2). O DESTINO do documento (voltou a aberto, ou ficou
/// cancelado quando a nota tem registro fiscal) NUNCA sai daqui: a tela relê o
/// documento (D-F142).
class InvoiceCancelResult extends Equatable {
  const InvoiceCancelResult({
    required this.orderId,
    this.invoiceNumber = '',
    this.event = 0,
    this.checksReversed = 0,
    this.bankSlipsCancelled = 0,
    this.commissionsCompensated = 0,
  });

  final int    orderId;
  final String invoiceNumber;
  /// Nº do evento C na história da nota.
  final int    event;
  final int    checksReversed;
  final int    bankSlipsCancelled;
  final int    commissionsCompensated;

  factory InvoiceCancelResult.fromJson(Map<String, dynamic> json) =>
      InvoiceCancelResult(
        orderId:       jsonInt(json['orderId']) ?? 0,
        invoiceNumber: json['invoiceNumber']?.toString() ?? '',
        event:         jsonInt(json['event']) ?? 0,
        checksReversed:
            (json['checksReversed'] as List<dynamic>? ?? const []).length,
        bankSlipsCancelled:
            (json['bankSlipsCancelled'] as List<dynamic>? ?? const []).length,
        commissionsCompensated: jsonInt(json['commissionsCompensated']) ?? 0,
      );

  @override
  List<Object?> get props =>
      [orderId, invoiceNumber, event, checksReversed, bankSlipsCancelled, commissionsCompensated];
}

/// Códigos que MUDAM o comportamento da tela (D-F144); o resto passa a
/// mensagem da API pela ponte.
abstract final class FiscalCodes {
  static const cancelWaiverNotApplicable = 'INVOICE_CANCEL_WAIVER_NOT_APPLICABLE';
  static const invoiceCancelBlocked = 'INVOICE_CANCEL_BLOCKED';
  static const invoiceNotCancellable = 'INVOICE_NOT_CANCELLABLE';
  static const dpsRejected = 'FISCAL_DPS_REJECTED';
  static const authorityUnknown = 'FISCAL_AUTHORITY_UNKNOWN_RESPONSE';
  static const authorityUnavailable = 'FISCAL_AUTHORITY_UNAVAILABLE';
  static const resourceBusy = 'RESOURCE_BUSY';

  /// D-F238: o fisco respondeu e a resposta NÃO foi gravada (409 da nfse-api)
  /// — resultado INCERTO, nunca "não aconteceu".
  static const outcomeNotRecorded = 'FISCAL_OUTCOME_NOT_RECORDED';
  static const cutoverPending = 'FISCAL_CUTOVER_PENDING';
  static const voiceUnavailable = 'FISCAL_VOICE_UNAVAILABLE';

  /// Só do APP (D-F149): o plano relido antes do fisco mudou (na OS: não é
  /// mais "só a NFS-e autorizada impede") — a saga não vai ao fisco.
  static const cancelPlanChanged = 'CANCEL_PLAN_CHANGED';
}
