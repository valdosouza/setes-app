part of 'merchandise_bloc.dart';

sealed class MerchandiseEvent extends Equatable {
  const MerchandiseEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página). Filtro
/// REMOTO (?filter= por descrição/identificador). Paginação: [page]
/// navega (filtro novo SEMPRE volta à página 1 na tela); [pageSize] null
/// mantém o tamanho corrente (1º load = config page_size da API).
class MerchandiseListRequested extends MerchandiseEvent {
  const MerchandiseListRequested(this.filter,
      {this.page = 1, this.pageSize, this.criteria});
  final String filter;
  final int page;
  final int? pageSize;

  /// Pesquisa avançada (D-BA6/D-BA8): null MANTÉM os critérios correntes
  /// (filtro rápido e paginação não os apagam); instância nova substitui.
  final SearchCriteriaValues? criteria;

  @override
  List<Object?> get props => [filter, page, pageSize, criteria];
}

/// O usuário escolheu a ordem da lista (PAG.E2; null = ordem padrão): volta à
/// página 1, mantém filtro e critérios, e fica gravada para ele.
class MerchandiseSortRequested extends MerchandiseEvent {
  const MerchandiseSortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

/// Novo produto — o bloc carrega as tabelas de preço vivas antes de emitir
/// o form (grade da aba Preços nasce com priceTag null — D4/D7).
class MerchandiseNewPressed extends MerchandiseEvent {
  const MerchandiseNewPressed();
}

/// Abre a edição — o bloc carrega a ficha COMPLETA (GET /:id, já com a
/// grade de preços) antes de emitir o form.
class MerchandiseEditPressed extends MerchandiseEvent {
  const MerchandiseEditPressed(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}

/// Volta do formulário para a lista SEM salvar.
class MerchandiseBackToListPressed extends MerchandiseEvent {
  const MerchandiseBackToListPressed();
}

/// Salvar: [editingId] null = POST; preenchido = PUT. [input] já validado
/// pela página (a API revalida via Zod — 400 {error, fields[]}).
class MerchandiseSaveRequested extends MerchandiseEvent {
  const MerchandiseSaveRequested({this.editingId, required this.input});

  final int? editingId;
  final MerchandiseInput input;

  @override
  List<Object?> get props => [editingId, input];
}

class MerchandiseDeleteRequested extends MerchandiseEvent {
  const MerchandiseDeleteRequested(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
}
