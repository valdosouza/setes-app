import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/users/entity/user_entity.dart';
import '../../../../shared/users/user_admission.dart';
import '../../domain/usecase/user_get.dart';
import '../../domain/usecase/user_getlist.dart';
import '../../domain/usecase/user_post.dart';
import '../../domain/usecase/user_probe.dart';
import '../../domain/usecase/user_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'user_event.dart';
part 'user_state.dart';

/// Orquestra o CRUD de Usuário: alterna pesquisa ↔ formulário e executa as
/// operações via usecases (ARQUITETURA_MODULOS.md). A edição busca o
/// registro COMPLETO por id (a lista não traz nameCompany — padrão do
/// cadastro de Estabelecimento). Vínculos com institutions são seção
/// autônoma na página (fora deste bloc).
class UserBloc extends Bloc<UserEvent, UserState> {
  UserBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.probe,
    required this.sortPreference,
  }) : super(const UserListState(loading: true)) {
    on<UserListRequested>(_onListRequested);
    on<UserSortRequested>(_onSortRequested);
    // CONV.E1.P1 (D-UC24): a inclusão começa só pelo e-mail
    on<UserNewPressed>((event, emit) {
      _turn++;
      emit(const UserFormState(step: UserFormStep.email));
    });
    on<UserEmailContinued>(_onEmailContinued);
    on<UserEditPressed>(_onEditPressed);
    on<UserBackToListPressed>((event, emit) => _reload(emit));
    on<UserSaveRequested>(_onSaveRequested);
    // D-PV19/D-UC1: a exclusão de usuário não existe — inativa-se o vínculo (checkbox "ativo").
  }

  final UserGetlist getlist;
  final UserGet get;
  final UserPost post;
  final UserPut put;

  /// CONV.E1.P1: o "Continuar" — só a 1ª chamada da admissão.
  final UserProbe probe;

  final ListSortPreference sortPreference;

  /// O último pedido aplicado — recarga após salvar/excluir/voltar devolve o
  /// usuário exatamente onde estava (paginação, critério 6), com os critérios
  /// (D-BA8) e a ordem. O bloc é singleton do módulo — sair da tela = módulo
  /// descartado = limpa.
  ListRequest _request = const ListRequest();
  List<ListSortOption> _sortOptions = const [];

  /// A leitura da ordem gravada, uma por visita: toda carga espera por ela.
  Future<void>? _opening;

  /// Número da última carga: resposta de uma anterior é descartada (duas
  /// trocas rápidas de direção não podem terminar na antiga).
  int _turn = 0;

  Future<void> _openWithSavedSort() => _opening ??= sortPreference
      .sortOf(ListSortKeys.users)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  UserListState _listState({
    List<UserListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      UserListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      UserListRequested event, Emitter<UserState> emit) async {
    _request = ListRequest(
      filter: event.filter,
      page: event.page,
      pageSize: event.pageSize ?? _request.pageSize,
      criteria: event.criteria ?? _request.criteria,
      sort: _request.sort,
    );
    await _reload(emit);
  }

  /// Gravar não segura a tela, e a falha é silenciosa (a ordem segue valendo
  /// nesta visita).
  Future<void> _onSortRequested(
      UserSortRequested event, Emitter<UserState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.users, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<UserState> emit) async {
    final turn = ++_turn;
    // a tela já mostra o filtro pedido enquanto a ordem gravada chega
    emit(_listState(loading: true));
    await _openWithSavedSort();
    if (turn != _turn) return;
    final result = await getlist(_request);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado pela API é DESCARTADO, o usuário é
        // avisado e a lista recarrega com os demais — nunca fica travada.
        final pruned = _request.criteria.withoutRejected(failure);
        if (pruned != null) {
          _request = _request.withCriteria(pruned).withPage(_request.page);
          emit(UserActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(UserActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        // Página esvaziou (ex.: exclusão do último item) → recua para a
        // última página existente em vez de mostrar lista vazia.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _request = _request.withPage(paged.pageCount);
          return _reload(emit);
        }
        // A resposta é a fonte da verdade (clamp/config da API — D4/D5).
        _request = _request.withApplied(paged);
        _sortOptions = paged.sortOptions;
        emit(_listState(items: paged.items, total: paged.total));
      },
    );
  }

  Future<void> _onEditPressed(
      UserEditPressed event, Emitter<UserState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is UserListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        emit(UserActionFailure(failure));
        // a lista já foi pedida de novo enquanto o usuário era lido
        if (turn != _turn) return;
        // as linhas que estavam à vista; se a lista ainda carregava, carrega de novo
        if (shown is UserListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (user) async =>
          emit(UserFormState(editing: user, inviteKind: event.kind)),
    );
  }

  /// CONV.E1.P1 (D-UC24): e-mail que já é login → o convite nasceu na auth-api; o bloc lê o usuário (nome nulo, `invite` pendente —
  /// A-UC4) e abre o formulário no ramo convidado. E-mail novo → a etapa de nome, apelido e senha, nada gravado. Falha → a etapa do
  /// e-mail de novo, com o que foi digitado.
  Future<void> _onEmailContinued(UserEmailContinued event, Emitter<UserState> emit) async {
    emit(UserFormState(step: UserFormStep.email, email: event.email, saving: true));
    final result = await probe(event.email);
    await result.fold(
      (failure) async {
        emit(UserActionFailure(failure));
        emit(UserFormState(step: UserFormStep.email, email: event.email));
      },
      (ownerId) async {
        if (ownerId == null) {
          emit(UserFormState(step: UserFormStep.newCredential, email: event.email));
          return;
        }
        emit(const UserActionSuccess('forms.user.inviteSaved'));
        final user = await get(ownerId);
        await user.fold(
          (failure) async {
            // o convite já está gravado: a falha da leitura vai à ponte e a lista mostra a linha "aguardando aceite"
            emit(UserActionFailure(failure));
            await _reload(emit);
          },
          // o convite do admin do cliente nasce sempre `user` (A-UC3; a auth-api recusa outro perfil)
          (owner) async => emit(UserFormState(editing: owner, inviteKind: 'user')),
        );
      },
    );
  }

  Future<void> _onSaveRequested(
      UserSaveRequested event, Emitter<UserState> emit) async {
    emit(UserFormState(
        editing: event.creating ? null : event.user, saving: true, pendingActorId: event.actorId));
    final result = event.creating
        ? await post(event.user, actorId: event.actorId)
        : await put(event.user);
    await result.fold(
      (failure) async {
        emit(UserActionFailure(failure));
        // AUTH.E3.P3, P-AUTH-11: parou depois de criada a pessoa — o formulário fica com o ator, e salvar de novo conclui
        final pending = failure is AdmissionFailure ? failure.actorId : event.actorId;
        emit(UserFormState(
            editing: event.creating ? null : event.user, pendingActorId: event.creating ? pending : null));
      },
      (_) async {
        emit(const UserActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

}
