part of 'terminal_bloc.dart';

sealed class TerminalEvent extends Equatable {
  const TerminalEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página). Paginação
/// D3: [page] navega; [pageSize] null mantém o tamanho corrente.
class TerminalListRequested extends TerminalEvent {
  const TerminalListRequested(this.filter,
      {this.page = 1, this.pageSize, this.criteria});
  final String filter;
  final int page;
  final int? pageSize;

  /// Pesquisa avançada (D-BA6/D-BA8): null MANTÉM os critérios correntes.
  final SearchCriteriaValues? criteria;

  @override
  List<Object?> get props => [filter, page, pageSize, criteria];
}

class TerminalNewPressed extends TerminalEvent {
  const TerminalNewPressed();
}

class TerminalEditPressed extends TerminalEvent {
  const TerminalEditPressed(this.terminal);
  final TerminalEntity terminal;

  @override
  List<Object?> get props => [terminal];
}

/// Volta do formulário para a pesquisa SEM salvar.
class TerminalBackToListPressed extends TerminalEvent {
  const TerminalBackToListPressed();
}

class TerminalSaveRequested extends TerminalEvent {
  const TerminalSaveRequested({required this.terminal, required this.creating});
  final TerminalEntity terminal;
  final bool creating;

  @override
  List<Object?> get props => [terminal, creating];
}

class TerminalDeleteRequested extends TerminalEvent {
  const TerminalDeleteRequested(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}
