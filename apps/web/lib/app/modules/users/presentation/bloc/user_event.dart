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
  const UserEditPressed(this.id);
  final int id;

  @override
  List<Object?> get props => [id];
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

