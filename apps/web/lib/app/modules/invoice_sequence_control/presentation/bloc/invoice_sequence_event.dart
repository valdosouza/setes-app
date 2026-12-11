part of 'invoice_sequence_bloc.dart';

sealed class InvoiceSequenceEvent extends Equatable {
  const InvoiceSequenceEvent();

  @override
  List<Object?> get props => [];
}

/// Abertura da tela: lê o emitente (admin e ambiente do 55).
class InvoiceSequenceStarted extends InvoiceSequenceEvent {
  const InvoiceSequenceStarted();
}

/// "Consultar": confere o filtro (espelho do DTO) e lê a sequência.
class InvoiceSequenceQueried extends InvoiceSequenceEvent {
  const InvoiceSequenceQueried(this.query);

  final InvoiceSequenceQuery query;

  @override
  List<Object?> get props => [query];
}

/// "Inutilizar faixa" (ou "Reenviar", com o pedido da régua).
class InvoiceSequenceVoidRequested extends InvoiceSequenceEvent {
  const InvoiceSequenceVoidRequested(this.request);

  final NumberVoidRequest request;

  @override
  List<Object?> get props => [request];
}
