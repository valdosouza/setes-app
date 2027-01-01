part of 'user_bloc.dart';

sealed class UserEvent extends Equatable {
  const UserEvent();

  @override
  List<Object?> get props => [];
}

/// Carrega/filtra a lista (também usado na abertura da página).
/// Paginação D3: [page] navega (filtro novo SEMPRE volta à página 1 na
/// tela); [pageSize] null mantém o tamanho corrente (1º load = config
/// page_size resolvida pela API — D4).
class UserListRequested extends UserEvent {
  const UserListRequested(this.filter,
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
class UserSortRequested extends UserEvent {
  const UserSortRequested(this.sort);
  final ListSort? sort;

  @override
  List<Object?> get props => [sort];
}

class UserNewPressed extends UserEvent {
  const UserNewPressed();
}

/// setes-app:CONV.E1.P1 (D-UC24): o "Continuar" da 1ª etapa da inclusão, com o e-mail de login digitado.
class UserEmailContinued extends UserEvent {
  const UserEmailContinued(this.email);
  final String email;

  @override
  List<Object?> get props => [email];
}

/// Edição busca o registro completo por id (a lista é resumida).
class UserEditPressed extends UserEvent {
  const UserEditPressed(this.id, {this.kind});
  final int id;

  /// Gate S1 do CONV.E1.P4: o perfil do vínculo em foco, como a linha da lista o traz (o GET do usuário não o manda).
  final String? kind;

  @override
  List<Object?> get props => [id, kind];
}

/// Volta do formulário para a pesquisa SEM salvar.
class UserBackToListPressed extends UserEvent {
  const UserBackToListPressed();
}

class UserSaveRequested extends UserEvent {
  const UserSaveRequested({required this.user, required this.creating, this.actorId});
  final UserEntity user;
  final bool creating;

  /// A pessoa já criada numa tentativa anterior (AUTH.E3.P3, P-AUTH-11) — o [UserFormState.pendingActorId].
  final int? actorId;

  @override
  List<Object?> get props => [user, creating, actorId];
}

