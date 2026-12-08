import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

import 'fiscal_state.dart';
import 'nfe_fiscal_cubit.dart' show isUnknownNfeOutcome;
import 'nfse_datasource.dart';
import 'nfse_fiscal_entity.dart';

// O "No fisco" da NFS-e do PEDIDO com serviço (NFE.E1.P1, mudança 4b; D-F235,
// Q-NFE-P1-5): ler a voz, transmitir, consultar, XML e DANFSe — sem o
// cancelar: o cancelamento no fisco é da saga do cancelamento da nota
// (NFE.E1.P2), pelo bloc do documento, que lê o plano antes. A peça NÃO
// decide privilégio: a página do módulo passa o `CurrentInterface.can` do ramo
// (cerca D-PV51); a nfse-api confere de novo. Depois de cada ato a voz é RELIDA
// do servidor (D-F142). As frases são as da OS (`forms.serviceOrder.fiscal*`).

/// O estado da seção: a voz ([view]) ou a falha da leitura ([failure] —
/// "indisponível", nunca "não transmitida"); [busy] = um ato em voo.
class NfseFiscalState extends Equatable {
  const NfseFiscalState({this.view, this.failure, this.loading = false, this.busy = false});

  final NfseFiscalView? view;
  final Failure? failure;
  final bool loading;
  final bool busy;

  @override
  List<Object?> get props => [view, failure, loading, busy];
}

/// Desfecho one-shot de um ato (a seção entrega à ponte de feedback).
sealed class NfseFiscalOutcome extends Equatable {
  const NfseFiscalOutcome();

  @override
  List<Object?> get props => [];
}

class NfseFiscalSucceeded extends NfseFiscalOutcome {
  const NfseFiscalSucceeded(this.messageKey, {this.args = const []});
  final String messageKey;
  final List<String> args;

  @override
  List<Object?> get props => [messageKey, args];
}

/// Desfecho desconhecido (D-F139): aviso "consulte antes de tentar de novo".
class NfseFiscalNotice extends NfseFiscalOutcome {
  const NfseFiscalNotice(this.messageKey, {this.detail});
  final String messageKey;
  final String? detail;

  @override
  List<Object?> get props => [messageKey, detail];
}

class NfseFiscalFailed extends NfseFiscalOutcome {
  const NfseFiscalFailed(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

class NfseFiscalXmlReady extends NfseFiscalOutcome {
  const NfseFiscalXmlReady(this.xml);
  final String xml;

  @override
  List<Object?> get props => [xml];
}

class NfseFiscalDanfseReady extends NfseFiscalOutcome {
  const NfseFiscalDanfseReady(this.pdfBase64);
  final String pdfBase64;

  @override
  List<Object?> get props => [pdfBase64];
}

/// Os atos do "No fisco" da NFS-e de UMA nota ([invoiceId] = id do pedido).
/// Um ato por vez: o 2º clique é ignorado.
class NfseFiscalCubit extends Cubit<NfseFiscalState> {
  NfseFiscalCubit({required this.datasource, required this.invoiceId})
      : super(const NfseFiscalState(loading: true));

  final NfseDatasource datasource;
  final int invoiceId;

  final _outcomes = StreamController<NfseFiscalOutcome>.broadcast();

  Stream<NfseFiscalOutcome> get outcomes => _outcomes.stream;

  void _out(NfseFiscalOutcome outcome) {
    if (!_outcomes.isClosed) _outcomes.add(outcome);
  }

  Failure _asFailure(Object err) => switch (err) {
        Failure() => err,
        _ => invalidResponseFailure(err, service: 'nfse-api'),
      };

  /// Lê a voz do fisco. Falha = "indisponível" na seção.
  Future<void> load() async {
    if (isClosed) return;
    emit(NfseFiscalState(view: state.view, failure: state.failure, loading: true, busy: state.busy));
    try {
      final view = await datasource.getView(invoiceId);
      if (isClosed) return;
      emit(NfseFiscalState(view: view, busy: state.busy));
    } catch (err) {
      if (isClosed) return;
      emit(NfseFiscalState(failure: _asFailure(err), busy: state.busy));
    }
  }

  /// Um ato: trava, roda, entrega o desfecho e relê. A régua do desfecho
  /// desconhecido é a mesma da OS e da NF-e (`isUnknownNfeOutcome` =
  /// `isUnknownAuthorityOutcome`).
  Future<void> _act<T>(Future<T> Function() run, NfseFiscalOutcome Function(T result) onSuccess,
      {bool unknownMeansInFlight = true}) async {
    if (state.busy || isClosed) return;
    emit(NfseFiscalState(view: state.view, failure: state.failure, busy: true));
    try {
      _out(onSuccess(await run()));
    } catch (err) {
      final failure = _asFailure(err);
      _out(unknownMeansInFlight && isUnknownNfeOutcome(failure)
          ? NfseFiscalNotice('forms.serviceOrder.fiscalOutcomeUnknown', detail: failure.message)
          : NfseFiscalFailed(failure));
    }
    if (isClosed) return;
    emit(NfseFiscalState(view: state.view, failure: state.failure));
    await load();
  }

  /// Transmitir (TRANSMITIR): 201 = autorizada com a chave.
  Future<void> transmit() => _act(() => datasource.transmit(invoiceId),
      (NfseTransmitResult r) => NfseFiscalSucceeded('forms.serviceOrder.fiscalAuthorized', args: [r.accessKey ?? '']));

  /// Consultar (CONSULTAR — D-PV40): as mesmas frases da OS.
  Future<void> refresh() => _act(() => datasource.refresh(invoiceId), (NfseRefreshResult r) {
        if (!r.changed) return const NfseFiscalSucceeded('forms.serviceOrder.fiscalRefreshUnchanged');
        if (r.kind == FiscalTransmissionKind.authorized || r.kind == FiscalTransmissionKind.notCancelled) {
          return NfseFiscalSucceeded('forms.serviceOrder.fiscalAuthorized', args: [r.accessKey ?? '']);
        }
        return const NfseFiscalSucceeded('forms.serviceOrder.fiscalRefreshChanged');
      });

  /// Leituras: falha comum (indisponível), nunca "desfecho desconhecido".
  Future<void> xml() =>
      _act(() => datasource.xml(invoiceId), (String x) => NfseFiscalXmlReady(x), unknownMeansInFlight: false);

  Future<void> danfse() => _act(() => datasource.danfse(invoiceId), (String b64) => NfseFiscalDanfseReady(b64),
      unknownMeansInFlight: false);

  @override
  Future<void> close() async {
    await _outcomes.close();
    return super.close();
  }
}

