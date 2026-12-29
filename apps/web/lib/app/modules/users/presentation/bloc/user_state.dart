part of 'user_bloc.dart';

sealed class UserState extends Equatable {
  const UserState();

  @override
  List<Object?> get props => [];
}

/// Modo pesquisa (buildável). Paginação D3: além dos itens da página, o
/// estado carrega filtro aplicado + metadados — a página monta a barra da
/// fábrica e reenvia [filter] ao navegar.
class UserListState extends UserState {
  const UserListState({
    this.items = const [],
    this.loading = false,
    this.filter = '',
    this.page = 1,
    this.pageSize,
    this.total,
    this.criteria = SearchCriteriaValues.empty,
  });

  final List<UserListItem> items;

  /// Critérios APLICADOS da pesquisa avançada (chips + recarga).
  final SearchCriteriaValues criteria;
  final bool loading;

  /// Filtro APLICADO (o mesmo usado na recarga pós-salvar/excluir).
  final String filter;
  final int page;

  /// null até a primeira resposta da API (barra só aparece com metadados).
  final int? pageSize;
  final int? total;

  @override
  List<Object?> get props =>
      [items, loading, filter, page, pageSize, total, criteria];
}

/// setes-app:CONV.E1.P1 (D-UC24): as etapas da inclusão. [email] = só o e-mail e o "Continuar"; [newCredential] = o e-mail era novo
/// (nada gravado) e o formulário abre nome, apelido e senha. O ramo convidado não é etapa: é a edição de um usuário com convite
/// pendente ([UserEntity.invitePending]), aberta pelo "Continuar" ou pela lista.
enum UserFormStep { email, newCredential }

/// Modo formulário (buildável). [editing] null = inclusão.
/// [pendingActorId] (só na inclusão, AUTH.E3.P3, P-AUTH-11): a pessoa já foi criada no setes-api e o acesso não foi gravado — o
/// próximo salvar faz só a 2ª chamada da auth-api, e nome, apelido e e-mail ficam travados (a pessoa já está gravada).
/// [step] (CONV.E1.P1) só vale na inclusão; o padrão é [UserFormStep.newCredential] — o salvar de hoje não muda de etapa, e só o
/// "Novo" abre a etapa [UserFormStep.email]. [email] = o e-mail digitado no "Continuar", que a etapa [UserFormStep.newCredential] mostra
/// travado (o salvar não o preenche: a fábrica guarda o que foi digitado).
class UserFormState extends UserState {
  const UserFormState(
      {this.editing, this.saving = false, this.pendingActorId, this.step = UserFormStep.newCredential, this.email, this.inviteKind});
  final UserEntity? editing;
  final bool saving;
  final int? pendingActorId;
  final UserFormStep step;
  final String? email;

  /// Gate S1 do CONV.E1.P4: o perfil do vínculo do convite pendente que o ramo convidado mostra; nulo = não se afirma perfil.
  final String? inviteKind;

  @override
  List<Object?> get props => [editing, saving, pendingActorId, step, email, inviteKind];
}

/// Efeito one-shot de sucesso (listener-only) — a página entrega à ponte
/// (showSuccessFeedback → SnackBar, R1).
class UserActionSuccess extends UserState {
  const UserActionSuccess(this.messageKey);
  final String messageKey;

  @override
  List<Object?> get props => [messageKey];
}

/// Efeito one-shot de falha (listener-only). Carrega o [Failure] INTEIRO:
/// a ponte deriva a natureza (validation × erro técnico com supportRef —
/// R7) e o fields[] ancora no campo do formulário.
class UserActionFailure extends UserState {
  const UserActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}
