part of 'invoice_sequence_bloc.dart';

/// Onde o botão "Inutilizar faixa" está (Q-NFE-P3-1: só no ambiente da
/// habilitação do 55) e, quando some, a chave da mensagem que diz por quê.
enum VoidAvailability {
  /// Visível.
  available,

  /// Some sem mensagem: não é admin, ou o emitente ainda não foi lido.
  hidden,

  /// Some: o 55 não está habilitado.
  notEnabled,

  /// Some: não foi possível ler o emitente.
  emitterUnavailable,

  /// Some: o ambiente da tela não é o da habilitação.
  otherEnvironment,
}

/// Onde o botão está, para o ambiente escolhido no filtro.
VoidAvailability voidAvailabilityOf(NfeEmitterAccess emitter, String? environment) => switch (emitter.kind) {
      NfeEmitterAccessKind.unknown || NfeEmitterAccessKind.notAdmin => VoidAvailability.hidden,
      NfeEmitterAccessKind.unavailable => VoidAvailability.emitterUnavailable,
      NfeEmitterAccessKind.notEnabled => VoidAvailability.notEnabled,
      NfeEmitterAccessKind.enabled =>
        environment == emitter.environment ? VoidAvailability.available : VoidAvailability.otherEnvironment,
    };

class InvoiceSequenceState extends Equatable {
  const InvoiceSequenceState({
    this.query,
    this.items = const [],
    this.loading = false,
    this.loadFailure,
    this.invalidKey,
    this.emitter = const NfeEmitterAccess.unknown(),
    this.voiding = false,
    this.notice,
    this.noticeSeq = 0,
  });

  /// A última consulta aplicada (a que a lista mostra e a que se refaz
  /// depois de inutilizar).
  final InvoiceSequenceQuery? query;
  final List<InvoiceSequenceItem> items;
  final bool loading;

  /// A falha da última consulta (a tela mostra no lugar da lista).
  final Failure? loadFailure;

  /// A chave do erro do filtro (espelho do DTO), quando a consulta não foi.
  final String? invalidKey;

  final NfeEmitterAccess emitter;

  /// Uma inutilização em andamento (um ato por vez).
  final bool voiding;

  /// O resultado da última inutilização; [noticeSeq] muda a cada um (a tela
  /// mostra uma vez).
  final VoidNotice? notice;
  final int noticeSeq;

  InvoiceSequenceState copyWith({
    InvoiceSequenceQuery? Function()? query,
    List<InvoiceSequenceItem>? items,
    bool? loading,
    Failure? Function()? loadFailure,
    String? Function()? invalidKey,
    NfeEmitterAccess? emitter,
    bool? voiding,
    VoidNotice? Function()? notice,
    int? noticeSeq,
  }) =>
      InvoiceSequenceState(
        query: query != null ? query() : this.query,
        items: items ?? this.items,
        loading: loading ?? this.loading,
        loadFailure: loadFailure != null ? loadFailure() : this.loadFailure,
        invalidKey: invalidKey != null ? invalidKey() : this.invalidKey,
        emitter: emitter ?? this.emitter,
        voiding: voiding ?? this.voiding,
        notice: notice != null ? notice() : this.notice,
        noticeSeq: noticeSeq ?? this.noticeSeq,
      );

  @override
  List<Object?> get props =>
      [query, items, loading, loadFailure, invalidKey, emitter, voiding, notice, noticeSeq];
}
