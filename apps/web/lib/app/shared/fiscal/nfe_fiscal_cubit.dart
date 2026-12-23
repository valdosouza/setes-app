import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

import 'fiscal_number_datasource.dart';
import 'invoice_cancel_plan.dart' show FiscalCodes;
import 'nfe_datasource.dart';
import 'nfe_fiscal_entity.dart';

// O "No fisco" da NF-e (NFE.E1.P1, mudanças 4 e 5): o estado e os atos da
// seção, comuns ao pedido (`orders`) e à devolução (`order-returns`). A peça
// NÃO decide privilégio — quem mostra o botão é a página do módulo, pelo
// `CurrentInterface.can` do ramo (cerca D-PV51); a nfe-api confere de novo
// (403 `PRIVILEGE_REQUIRED`). O app NUNCA decide fato fiscal (D-F142): depois
// de cada ato a voz é RELIDA do servidor.

/// Desfecho DESCONHECIDO de um ATO na nfe-api (D-F139: nunca "não aconteceu"):
/// a mesma régua da NFS-e (`isUnknownAuthorityOutcome` da OS) — rede caída,
/// resposta ambígua ou fisco fora (`FISCAL_AUTHORITY_UNKNOWN_RESPONSE` /
/// `FISCAL_AUTHORITY_UNAVAILABLE`), resposta ilegível, 409 `RESOURCE_BUSY`
/// (a gravação da voz esbarrou numa trava depois do fisco), 500 sem código da
/// casa e 408/502/503/504 do gateway. A tentativa pode estar em voo: a tela
/// relê e oferece "Consultar". Só os ATOS usam esta régua.
///
/// NFE.E1.P2 (D-F238): também o 409 `FISCAL_OUTCOME_NOT_RECORDED` da nfse-api
/// — o fisco respondeu e a resposta não foi gravada: resultado incerto. Vale
/// para a NFS-e do pedido (transmitir, consultar e o cancelar da saga), que usa
/// esta régua; a da OS (`isUnknownAuthorityOutcome`) não muda neste passo.
bool isUnknownNfeOutcome(Failure failure) {
  if (failure is NetworkFailure) return true;
  final code = failure.code ?? '';
  if (code == FiscalCodes.authorityUnknown || code == FiscalCodes.authorityUnavailable) return true;
  if (code == ClientFailureCodes.invalidResponse) return true;
  if (code == FiscalCodes.resourceBusy) return true;
  if (code == FiscalCodes.outcomeNotRecorded) return true;
  if (failure.statusCode == 500 && (code.isEmpty || code == 'INTERNAL')) return true;
  return code.isEmpty && const {408, 502, 503, 504}.contains(failure.statusCode);
}

/// D-NE279 (Valdo 2026-11-24, "30 dias, aviso aos 7"): a nota faturada há MAIS
/// de 7 dias sai "fora de prazo" (cStat 150, RF-NFE-54). [dtEmission] é a data
/// do faturamento que o setes-api devolve no detalhe (`invoiceDtEmission`,
/// `AAAA-MM-DD`, Q-NFE-P1-6); nula ou ilegível = sem aviso. [today] é a data
/// local de hoje (o teste fixa a data).
bool nfeLateTransmit(String? dtEmission, DateTime today) {
  if (dtEmission == null) return false;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(dtEmission);
  if (m == null) return false;
  final emitted = DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  final day = DateTime(today.year, today.month, today.day);
  return day.difference(emitted).inDays > 7;
}

/// O estado da seção: a voz do fisco ([view]) ou a falha da leitura
/// ([failure] — "indisponível", nunca "nunca transmitida"); [busy] = um ato em
/// voo (os botões travam); [reconfirmOffered] = a última consulta voltou 217
/// com a nossa chave e só o "Reconferir" grava o fato (D-NE235).
class NfeFiscalState extends Equatable {
  const NfeFiscalState({
    this.view,
    this.failure,
    this.loading = false,
    this.busy = false,
    this.reconfirmOffered = false,
  });

  final NfeFiscalView? view;
  final Failure? failure;
  final bool loading;
  final bool busy;
  final bool reconfirmOffered;

  NfeFiscalState copyWith({
    NfeFiscalView? view,
    Failure? failure,
    bool clearFailure = false,
    bool? loading,
    bool? busy,
    bool? reconfirmOffered,
  }) =>
      NfeFiscalState(
        view: view ?? this.view,
        failure: clearFailure ? null : (failure ?? this.failure),
        loading: loading ?? this.loading,
        busy: busy ?? this.busy,
        reconfirmOffered: reconfirmOffered ?? this.reconfirmOffered,
      );

  @override
  List<Object?> get props => [view, failure, loading, busy, reconfirmOffered];
}

/// Desfecho one-shot de um ato (a seção entrega à ponte de feedback).
sealed class NfeFiscalOutcome extends Equatable {
  const NfeFiscalOutcome();

  @override
  List<Object?> get props => [];
}

/// Deu certo: [messageKey] (i18n) com [args].
class NfeFiscalSucceeded extends NfeFiscalOutcome {
  const NfeFiscalSucceeded(this.messageKey, {this.args = const []});
  final String messageKey;
  final List<String> args;

  @override
  List<Object?> get props => [messageKey, args];
}

/// Aviso (deu certo com ressalva, ou desfecho desconhecido): dialog informativo.
class NfeFiscalNotice extends NfeFiscalOutcome {
  const NfeFiscalNotice(this.messageKey, {this.args = const [], this.detail});
  final String messageKey;
  final List<String> args;

  /// Texto cru do servidor (motivo, incidente) — vai depois da frase.
  final String? detail;

  @override
  List<Object?> get props => [messageKey, args, detail];
}

/// Recusa (409/422/403…): a falha INTEIRA vai à ponte.
class NfeFiscalFailed extends NfeFiscalOutcome {
  const NfeFiscalFailed(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

class NfeFiscalXmlReady extends NfeFiscalOutcome {
  const NfeFiscalXmlReady(this.xml);
  final NfeXml xml;

  @override
  List<Object?> get props => [xml];
}

class NfeFiscalDanfeReady extends NfeFiscalOutcome {
  const NfeFiscalDanfeReady(this.pdfBase64);
  final String pdfBase64;

  @override
  List<Object?> get props => [pdfBase64];
}

/// Os atos do "No fisco" da NF-e de UMA nota ([invoiceId] = id do pedido ou
/// da devolução). Cada ato: trava ([busy]), chama a nfe-api, entrega o
/// desfecho em [outcomes] e RELÊ a voz (a tentativa R/F, a voz nova ou o C
/// entram na linha do tempo). Um ato por vez: o 2º clique é ignorado.
///
/// O CANCELAR no fisco NÃO mora aqui (NFE.E1.P2; D-F29, Q-NFE-P2-2): nenhuma
/// tela vai ao fisco sem o plano do cancelamento da nota — é da saga comum
/// (`invoice_cancel_saga.dart`), pelo bloc do documento.
///
/// NFE.E1.P7 (D-NE302): depois de TRANSMITIR e de CONSULTAR o cubit avisa o
/// ERP ([fiscalNumber] — `POST /api/billing/{id}/fiscal-number`), que leva o
/// número do fisco à nota. O aviso roda ANTES de o desfecho sair e mesmo com o
/// cubit já fechado (quem volta à lista já a relê com o número); a falha dele
/// é calada e nunca muda o desfecho do ato. [fiscalNumber] nulo = não avisa.
class NfeFiscalCubit extends Cubit<NfeFiscalState> {
  NfeFiscalCubit({required this.datasource, required this.invoiceId, this.fiscalNumber})
      : super(const NfeFiscalState(loading: true));

  final NfeDatasource datasource;
  final int invoiceId;

  /// O aviso ao ERP (setes-api); nulo = sem aviso.
  final FiscalNumberDatasource? fiscalNumber;

  final _outcomes = StreamController<NfeFiscalOutcome>.broadcast();

  /// Desfechos one-shot (listener da seção).
  Stream<NfeFiscalOutcome> get outcomes => _outcomes.stream;

  void _out(NfeFiscalOutcome outcome) {
    if (!_outcomes.isClosed) _outcomes.add(outcome);
  }

  /// Mesma régua do repositório da OS: [Failure] passa; o resto (tipo trocado)
  /// vira falha técnica do catálogo.
  Failure _asFailure(Object err) => switch (err) {
        Failure() => err,
        _ => invalidResponseFailure(err, service: 'nfe-api'),
      };

  /// Lê a voz do fisco. Falha = "indisponível" na seção (nunca "sem NF-e").
  Future<void> load() async {
    if (isClosed) return;
    emit(state.copyWith(loading: true));
    try {
      final view = await datasource.getView(invoiceId);
      if (isClosed) return;
      emit(NfeFiscalState(view: view, reconfirmOffered: state.reconfirmOffered, busy: state.busy));
    } catch (err) {
      if (isClosed) return;
      emit(NfeFiscalState(failure: _asFailure(err), reconfirmOffered: state.reconfirmOffered, busy: state.busy));
    }
  }

  /// Um ato: trava, roda, entrega o desfecho e relê. [onUnknown] = o ato pode
  /// ter chegado ao fisco (desfecho desconhecido avisa e manda consultar).
  /// [notifyErp] = ato que pode mudar o que o fisco registrou (transmitir,
  /// consultar): o ERP é avisado depois do ato, qualquer que seja o desfecho,
  /// e só então o desfecho sai (NFE.E1.P7).
  Future<void> _act<T>(Future<T> Function() run, NfeFiscalOutcome Function(T result) onSuccess,
      {bool unknownMeansInFlight = true, bool notifyErp = false}) async {
    if (state.busy || isClosed) return;
    emit(state.copyWith(busy: true));
    NfeFiscalOutcome outcome;
    try {
      outcome = onSuccess(await run());
    } catch (err) {
      final failure = _asFailure(err);
      outcome = unknownMeansInFlight && isUnknownNfeOutcome(failure)
          ? NfeFiscalNotice('forms.fiscal.nfeOutcomeUnknown', detail: failure.message)
          : NfeFiscalFailed(failure);
    }
    // antes do `isClosed`: o aviso sai mesmo se a tela foi deixada durante o ato
    if (notifyErp) await notifyErpFiscalNumber(fiscalNumber, invoiceId);
    _out(outcome);
    if (isClosed) return;
    emit(state.copyWith(busy: false));
    await load();
  }

  /// Transmitir (TRANSMITIR): 201 autorizada (150 = fora de prazo), 202 em
  /// processamento; `incident` = pendência crítica que pede a mão de alguém.
  Future<void> transmit() => _act(() => datasource.transmit(invoiceId), (NfeTransmitResult r) {
        final number = r.number ?? '';
        if (r.incident != null && r.incident!.isNotEmpty) {
          return NfeFiscalNotice('forms.fiscal.nfeIncident', detail: r.incident);
        }
        if (r.kind == 'P') return const NfeFiscalNotice('forms.fiscal.nfeTransmitProcessing');
        if (r.authorizedLate) return NfeFiscalNotice('forms.fiscal.nfeAuthorizedLate', args: [number]);
        return NfeFiscalSucceeded('forms.fiscal.nfeAuthorized', args: [number]);
      }, notifyErp: true);

  /// Consultar (CONSULTAR — D-PV40). 217 com a nossa chave não grava: oferece
  /// o "Reconferir" (D-NE235).
  Future<void> refresh() async {
    var notRegistered = false;
    await _act(() => datasource.refresh(invoiceId), (NfeRefreshResult r) {
      notRegistered = r.notRegistered;
      if (r.notRegistered) return const NfeFiscalNotice('forms.fiscal.nfeNotRegistered');
      if (r.incident != null && r.incident!.isNotEmpty) {
        return NfeFiscalNotice('forms.fiscal.nfeIncident', detail: r.incident);
      }
      if (!r.changed) {
        // o motivo (ambíguo, 106…) é texto do servidor: vai cru depois da frase
        return r.reason == null || r.reason!.isEmpty
            ? const NfeFiscalSucceeded('forms.serviceOrder.fiscalRefreshUnchanged')
            : NfeFiscalNotice('forms.serviceOrder.fiscalRefreshUnchanged', detail: r.reason);
      }
      return const NfeFiscalSucceeded('forms.serviceOrder.fiscalRefreshChanged');
    }, notifyErp: true);
    if (!isClosed) emit(state.copyWith(reconfirmOffered: notRegistered));
  }

  /// Reconferir (TRANSMITIR — D-NE235): grava o fato "o fisco não registrou";
  /// a tentativa fecha e a nota pode ser transmitida de novo.
  Future<void> reconfirm() async {
    await _act(
        () => datasource.reconfirm(invoiceId),
        (NfeReconfirmResult r) => r.recorded
            ? const NfeFiscalSucceeded('forms.fiscal.nfeReconfirmRecorded')
            : NfeFiscalNotice('forms.fiscal.nfeReconfirmNotRecorded', detail: r.detail ?? r.reason));
    if (!isClosed) emit(state.copyWith(reconfirmOffered: false));
  }

  /// Leituras: falha comum (indisponível), nunca "desfecho desconhecido".
  Future<void> xml() => _act(() => datasource.xml(invoiceId), (NfeXml x) => NfeFiscalXmlReady(x),
      unknownMeansInFlight: false);

  Future<void> danfe() => _act(() => datasource.danfe(invoiceId), (String b64) => NfeFiscalDanfeReady(b64),
      unknownMeansInFlight: false);

  @override
  Future<void> close() async {
    await _outcomes.close();
    return super.close();
  }
}
