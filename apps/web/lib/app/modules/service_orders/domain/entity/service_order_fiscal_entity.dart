import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

import '../../../../shared/fiscal/invoice_cancel_plan.dart';
import '../../../../shared/fiscal/nfse_fiscal_entity.dart';

// as constantes de estado e de kind moraram aqui até a NFE.E1.P1, e o plano de
// cancelamento (barreira, bloqueio, códigos) até a NFE.E1.P2: quem importa a
// entidade segue enxergando (peça comum em shared/fiscal)
export '../../../../shared/fiscal/fiscal_state.dart';
export '../../../../shared/fiscal/invoice_cancel_plan.dart';
export '../../../../shared/fiscal/nfse_fiscal_entity.dart';

/// Entidades FISCAIS do módulo service_orders — F2b (o app é cliente DIRETO
/// da nfse-api — D-F4; `prompt_apis_fiscais_isoladas.md` §22.14/§22.16).
///
/// DUAS fontes, DUAS falhas (D-F139, parecer do guardião): a VOZ do fisco vem
/// da nfse-api (`GET /v1/nfse/invoices/{id}` → [ServiceOrderFiscalView]); o
/// EFEITO dela na nota e o PLANO de cancelamento vêm do ERP (setes-api —
/// `GET /api/billing/:orderId/fiscal-effect` → [ServiceOrderFiscalEffect],
/// `GET /api/billing/:orderId/cancel-plan` → [ServiceOrderCancelPlan]).
///
/// O app NUNCA decide fato fiscal (D-F142): nada aqui deriva "autorizada",
/// "viva", "registro fiscal" ou "pode cancelar" de colunas — o estado vem do
/// servidor (`state`, `currentAttempt`, `effect`, a barreira do plano); o kind
/// é só RÓTULO na linha do tempo.
///
/// Identidade: 1 pedido = 1 nota com o MESMO id (notas-mercadoria-servico,
/// D1) — o `invoiceId` da nfse-api é o `orderId` da OS.

// NFE.E1.P1 (mudança 4b): a voz da NFS-e (view, tentativa, fala, substituição
// e os resultados de transmitir e consultar) mora em shared/fiscal — o pedido
// com serviço lê a mesma voz. Os nomes da OS seguem como apelidos.
typedef ServiceOrderFiscalTransmission = NfseTransmission;
typedef ServiceOrderFiscalEvent = NfseEvent;
typedef ServiceOrderFiscalSubstitution = NfseSubstitution;
typedef ServiceOrderFiscalView = NfseFiscalView;
typedef ServiceOrderTransmitResult = NfseTransmitResult;
typedef ServiceOrderFiscalRefreshResult = NfseRefreshResult;

T? _optionalBlock<T>(
        Object? raw, T Function(Map<String, dynamic> json) fromJson) =>
    raw is Map<String, dynamic> ? fromJson(raw) : null;

/// D-F114: o EFEITO da voz do fisco na nota — classificação do ERP.
enum FiscalEffect {
  /// Nada a fazer.
  none,

  /// O fisco cancelou — falta aplicar o cancelamento na nota (D-F140: o humano
  /// confirma pelo plano; o app nunca aplica sozinho).
  apply,

  /// NFS-e SUBSTITUÍDA no fisco (produção) — o humano decide: manter × cancelar.
  decide,

  /// O fisco cancelou (de ofício, ou substituição em homologação) — cancele a nota.
  cancel,

  /// Valor que este build não conhece (API mais nova) — neutro, sem ação.
  unknown;

  static FiscalEffect parse(Object? raw) => switch (raw) {
        'none' => FiscalEffect.none,
        'apply' => FiscalEffect.apply,
        'decide' => FiscalEffect.decide,
        'cancel' => FiscalEffect.cancel,
        _ => FiscalEffect.unknown,
      };
}

/// D-F67/D-F81: a decisão humana de MANTER a nota (quem, quando e por quê).
class ServiceOrderFiscalCancelWaiver extends Equatable {
  const ServiceOrderFiscalCancelWaiver({
    required this.accessKey,
    required this.reason,
    this.userId,
    this.createdAt,
  });

  final String accessKey;
  final String reason;
  final int? userId;
  final String? createdAt;

  factory ServiceOrderFiscalCancelWaiver.fromJson(Map<String, dynamic> json) =>
      ServiceOrderFiscalCancelWaiver(
        accessKey: json['accessKey']?.toString() ?? '',
        reason:    json['reason']?.toString() ?? '',
        userId:    jsonInt(json['userId']),
        createdAt: json['createdAt']?.toString(),
      );

  @override
  List<Object?> get props => [accessKey, reason, userId, createdAt];
}

/// O EFEITO na nota (ERP — `GET /api/billing/:orderId/fiscal-effect`).
class ServiceOrderFiscalEffect extends Equatable {
  const ServiceOrderFiscalEffect({
    this.effect = FiscalEffect.none,
    this.invoiceCancelled = false,
    this.cancelWaiver,
  });

  final FiscalEffect effect;
  final bool invoiceCancelled;

  /// A decisão "manter a nota" VIGENTE — null = não há.
  final ServiceOrderFiscalCancelWaiver? cancelWaiver;

  factory ServiceOrderFiscalEffect.fromJson(Map<String, dynamic> json) =>
      ServiceOrderFiscalEffect(
        effect:           FiscalEffect.parse(json['effect']),
        invoiceCancelled: json['invoiceCancelled'] == true,
        cancelWaiver: _optionalBlock(
            json['cancelWaiver'], ServiceOrderFiscalCancelWaiver.fromJson),
      );

  @override
  List<Object?> get props => [effect, invoiceCancelled, cancelWaiver];
}

/// O PLANO de cancelamento (ERP — `GET /api/billing/:orderId/cancel-plan`) é
/// peça comum desde a NFE.E1.P2 ([InvoiceCancelPlan], em `shared/fiscal`, com
/// a barreira, o bloqueio e os códigos); o nome da OS segue como apelido. A
/// tela da OS decide o próximo passo por ele: cancelável → motivo → cancelar;
/// só a barreira `authorized` → cancelar a NFS-e no fisco e depois a nota;
/// `reconfirm` → reconferir; o resto → mostrar os bloqueios.
typedef ServiceOrderCancelPlan = InvoiceCancelPlan;

/// A leitura da OS sobre o plano comum: a OS tem UM documento fiscal (a
/// NFS-e), então olha UMA barreira. A venda com mercadoria e serviço lê todas
/// ([InvoiceCancelPlan.fiscalBarriers]).
extension ServiceOrderCancelPlanReading on InvoiceCancelPlan {
  /// A barreira fiscal do plano (null = o fisco não barra). Bloco `fiscal` SEM
  /// barreira tipada = barreira DESCONHECIDA (F2B-ADV-09 — nunca "o fisco não
  /// barra"): a tela mostra a mensagem e não oferece ação.
  FiscalBarrier? get fiscalBarrier => fiscalBarriers.firstOrNull;

  /// O único impedimento é a NFS-e autorizada no fisco (e o caixa, se tocar,
  /// está aberto): cancelar no fisco e depois a nota é seguro — o local não
  /// vai recusar por outro motivo (R-B4).
  bool get onlyAuthorityStands =>
      localBlocks.isEmpty &&
      fiscalBarrier?.kind == FiscalBarrierKind.authorized &&
      cashierOpen != false;
}

/// Resultado do "Manter a nota" (POST /api/billing/cancel-waiver — D-F67).
class ServiceOrderCancelWaiverResult extends Equatable {
  const ServiceOrderCancelWaiverResult({
    required this.orderId,
    this.accessKey,
    this.createdAt,
    this.alreadyWaived = false,
  });

  final int orderId;
  final String? accessKey;
  final String? createdAt;
  final bool alreadyWaived;

  factory ServiceOrderCancelWaiverResult.fromJson(Map<String, dynamic> json) =>
      ServiceOrderCancelWaiverResult(
        orderId:       jsonInt(json['orderId']) ?? 0,
        accessKey:     json['accessKey']?.toString(),
        createdAt:     json['createdAt']?.toString(),
        alreadyWaived: json['alreadyWaived'] == true,
      );

  @override
  List<Object?> get props => [orderId, accessKey, createdAt, alreadyWaived];
}

/// Desfecho DESCONHECIDO de um ato no fisco (D-F139: nunca "não aconteceu"):
/// resposta ambígua (502), fisco fora (503) ou a rede caiu no meio — a
/// tentativa pode estar em voo; a tela RELÊ e oferece "Consultar".
///
/// Gate adversarial da F2b (F2B-ADV-01/ADV-04/ADV-12): também o 408/502/503/504
/// SEM código da casa (o gateway — nginx/Plesk — desistiu antes da nfse-api, que
/// pode estar com a tentativa em voo) e a resposta 2xx que não é o envelope ou
/// não se lê (a resposta não diz o que aconteceu). D-F155 (= Q-F163 (a), Valdo
/// 2026-10-13): o 500 da nfse-api (`INTERNAL` ou sem código) também — ela pode
/// ter falhado DEPOIS de falar com o fisco. D-F163 (= Q-F171 (a), Valdo
/// 2026-10-13 — gate adversarial da Rodada 5): o 409 `RESOURCE_BUSY` também — a
/// nfse-api o devolve quando a gravação da voz DEPOIS do fisco esbarra numa
/// trava (a NFS-e pode ter sido autorizada/cancelada). Só os ATOS usam este
/// classificador; nas LEITURAS a falha segue comum ("indisponível").
bool isUnknownAuthorityOutcome(Failure failure) {
  if (failure is NetworkFailure) return true;
  final code = failure.code ?? '';
  if (code == FiscalCodes.authorityUnknown || code == FiscalCodes.authorityUnavailable) return true;
  if (code == ClientFailureCodes.invalidResponse) return true;
  if (code == FiscalCodes.resourceBusy) return true;
  if (failure.statusCode == 500 && (code.isEmpty || code == 'INTERNAL')) return true;
  return code.isEmpty && _gatewayStatuses.contains(failure.statusCode);
}

const _gatewayStatuses = {408, 502, 503, 504};

/// Teto do motivo do "Manter a nota" (DTO da API: 1–255).
const int fiscalCancelWaiverReasonMax = 255;

/// Resultado do Reconferir (nfse-api — `POST …/reconfirm`, D-F109). O
/// [verdict] só escolhe a FRASE (`nao-exigida` ≠ "pode cancelar") — quem
/// decide é o plano relido.
class ServiceOrderFiscalReconfirmResult extends Equatable {
  const ServiceOrderFiscalReconfirmResult({
    this.needed = false,
    this.found = false,
    this.verdict,
  });

  final bool needed;

  /// true = o fisco TEM a NFS-e — reconciliada como autorizada.
  final bool found;
  final String? verdict;

  factory ServiceOrderFiscalReconfirmResult.fromJson(Map<String, dynamic> json) =>
      ServiceOrderFiscalReconfirmResult(
        needed:  json['needed'] == true,
        found:   json['found'] == true,
        verdict: json['verdict']?.toString(),
      );

  @override
  List<Object?> get props => [needed, found, verdict];
}

/// Resultado do cancelamento NO FISCO (nfse-api — `POST …/cancel`). O efeito
/// na nota é o PRÓXIMO passo (`POST /api/billing/cancel` no ERP — D-F28).
class ServiceOrderFiscalCancelResult extends Equatable {
  const ServiceOrderFiscalCancelResult({
    required this.invoiceId,
    this.atAuthority = true,
    this.warnings = const [],
  });

  final int invoiceId;

  /// false = a voz C já existia (idempotente).
  final bool atAuthority;
  final List<String> warnings;

  factory ServiceOrderFiscalCancelResult.fromJson(Map<String, dynamic> json) =>
      ServiceOrderFiscalCancelResult(
        invoiceId:   jsonInt(json['invoiceId']) ?? 0,
        atAuthority: json['atAuthority'] != false,
        warnings: (json['warnings'] as List<dynamic>? ?? [])
            .map((w) => w.toString())
            .where((w) => w.isNotEmpty)
            .toList(),
      );

  @override
  List<Object?> get props => [invoiceId, atAuthority, warnings];
}

/// Nota da OS faturada SEM NFS-e (nfse-api — `GET /v1/nfse/invoices/pending`
/// com `interfaceKey=service-orders` — D-F145).
class ServiceOrderFiscalPending extends Equatable {
  const ServiceOrderFiscalPending({
    required this.invoiceId,
    this.number,
    this.dtEmission,
  });

  final int invoiceId;
  final String? number;
  final String? dtEmission;

  int get orderId => invoiceId;

  factory ServiceOrderFiscalPending.fromJson(Map<String, dynamic> json) =>
      ServiceOrderFiscalPending(
        invoiceId:  jsonInt(json['invoiceId']) ?? 0,
        number:     json['number']?.toString(),
        dtEmission: json['dtEmission']?.toString(),
      );

  @override
  List<Object?> get props => [invoiceId, number, dtEmission];
}

/// Teto da lista FOTOGRAFADA do lote (D-F145): o lote percorre as páginas
/// até este número de notas — o resto fica para o próximo lote.
const int fiscalBatchMaxNotes = 500;

/// Uma linha do relatório do lote (o lote roda NO APP — D-F145: 1 nota por vez).
class FiscalTransmitBatchRow extends Equatable {
  const FiscalTransmitBatchRow({
    required this.orderId,
    required this.ok,
    this.code = '',
    this.message = '',
    this.unknown = false,
    this.supportRef = '',
    this.httpStatus = 0,
    this.network = false,
  });

  /// Nota que NÃO foi tentada porque o lote PAROU (erro sistêmico antes dela).
  const FiscalTransmitBatchRow.aborted(
      {required this.orderId, required this.message})
      : ok = false,
        code = abortedCode,
        unknown = false,
        supportRef = '',
        httpStatus = 0,
        network = false;

  static const abortedCode = 'BATCH_ABORTED';

  final int orderId;
  final bool ok;
  final String code;
  final String message;

  /// D-F168 (= Q-F176 (a), Valdo 2026-10-13 — R6-ADV-05): desfecho
  /// DESCONHECIDO do ato no fisco (D-F155/D-F163 — [isUnknownAuthorityOutcome]):
  /// a NFS-e PODE ter sido autorizada — "incerta, consulte", nunca "recusada".
  final bool unknown;

  /// O código de suporte da falha (`ref` do servidor) — a linha incerta o mostra (R7-SOC-02: perdia código e ref).
  final String supportRef;

  /// D-F176 (= Q-F184 (b), Valdo 2026-10-13 — R8-ADV-03): o status HTTP da falha (0 = sem) — a incerta SEM código da casa (o proxy na
  /// frente da nfse-api: 502/503/504 com página HTML; o 500 sem corpo) diz "HTTP 503" no lugar do código: o suporte sabe que foi o proxy.
  final int httpStatus;

  /// D-F176: a rede caiu (`NetworkFailure`) — a linha diz "sem resposta do serviço — rede, proxy ou tempo" (D-F181: no web a página de erro do proxy sem CORS também chega como `NetworkFailure`); o texto da exceção (o `supportRef` da rede) não vai à tela.
  final bool network;

  /// Nota NÃO tentada (o lote parou antes dela).
  bool get notTried => code == abortedCode;

  /// O complemento da linha INCERTA (D-F168): " (código · ref X)" SÓ quando existe — o gateway sem envelope (408/502/503/504) e o 500
  /// cru chegam sem nenhum dos dois (gate socrático da Rodada 8, R8-SOC-02: a frase saía com "()").
  /// D-F176: sem código, o status HTTP ("HTTP 503"); a rede caída não tem complemento aqui — a página diz "sem resposta do serviço" (D-F181) (localizado).
  String get uncertainDetail {
    if (network) return '';
    final first = code.isNotEmpty ? code : (httpStatus > 0 ? 'HTTP $httpStatus' : '');
    final detail = [first, if (supportRef.isNotEmpty) 'ref $supportRef'].where((s) => s.isNotEmpty).join(' · ');
    return detail.isEmpty ? '' : ' ($detail)';
  }

  @override
  List<Object?> get props => [orderId, ok, code, message, unknown, supportRef, httpStatus, network];
}

/// Relatório do lote — contadores SEMPRE recontados das linhas.
class FiscalTransmitBatchReport extends Equatable {
  const FiscalTransmitBatchReport({
    this.transmitted = 0,
    this.refused = 0,
    this.uncertain = 0,
    this.notTried = 0,
    this.rows = const [],
    this.stoppedBy,
  });

  final int transmitted;

  /// Recusadas — nem o desfecho desconhecido nem as não tentadas entram.
  final int refused;

  /// D-F171 (= Q-F179 (a), Valdo 2026-10-13 — R7-SOC-02): não tentadas (o lote parou antes delas) — contador próprio.
  final int notTried;

  /// D-F168: desfecho DESCONHECIDO — "incertas, consulte".
  final int uncertain;
  final List<FiscalTransmitBatchRow> rows;

  /// O erro SISTÊMICO que parou o lote (null = rodou até o fim).
  final Failure? stoppedBy;

  int get requested => rows.length;

  List<FiscalTransmitBatchRow> get refusedRows =>
      rows.where((r) => !r.ok && !r.unknown && !r.notTried).toList();

  /// D-F171: as notas que o lote NÃO tentou (parou antes delas).
  List<FiscalTransmitBatchRow> get notTriedRows =>
      rows.where((r) => r.notTried).toList();

  /// D-F168: as notas de desfecho DESCONHECIDO (consultar antes de repetir).
  List<FiscalTransmitBatchRow> get uncertainRows =>
      rows.where((r) => !r.ok && r.unknown).toList();

  factory FiscalTransmitBatchReport.fromEntries(
          List<FiscalTransmitBatchRow> rows, {Failure? stoppedBy}) =>
      FiscalTransmitBatchReport(
        transmitted: rows.where((r) => r.ok).length,
        refused:     rows.where((r) => !r.ok && !r.unknown && !r.notTried).length,
        uncertain:   rows.where((r) => !r.ok && r.unknown).length,
        notTried:    rows.where((r) => r.notTried).length,
        rows:        List.unmodifiable(rows),
        stoppedBy:   stoppedBy,
      );

  @override
  List<Object?> get props => [transmitted, refused, uncertain, notTried, rows, stoppedBy];
}
