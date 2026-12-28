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
  }) : super(const UserListState(loading: true)) {
    on<UserListRequested>(_onListRequested);
    // CONV.E1.P1 (D-UC24): a inclusão começa só pelo e-mail
    on<UserNewPressed>((event, emit) => emit(const UserFormState(step: UserFormStep.email)));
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

  /// Últimos filtro/página/tamanho aplicados — recarga após salvar/excluir/
  /// voltar devolve o usuário exatamente onde estava (paginação, critério 6).
  String _filter = '';
  int _page = 1;
  int? _pageSize;

  /// Pesquisa avançada corrente (D-BA8: sobrevive à volta do form; o bloc
  /// é singleton do módulo — sair da tela = módulo descartado = limpa).
  SearchCriteriaValues _criteria = SearchCriteriaValues.empty;

  Future<void> _onListRequested(
      UserListRequested event, Emitter<UserState> emit) async {
    _filter = event.filter;
    _page = event.page;
    _pageSize = event.pageSize ?? _pageSize;
    _criteria = event.criteria ?? _criteria;
    await _reload(emit);
  }

  Future<void> _reload(Emitter<UserState> emit) async {
    emit(UserListState(loading: true, filter: _filter, criteria: _criteria));
    final result = await getlist(_filter,
        page: _page, pageSize: _pageSize, criteria: _criteria);
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado pela API é DESCARTADO, o usuário é
        // avisado e a lista recarrega com os demais — nunca fica travada.
        final pruned = _criteria.withoutRejected(failure);
        if (pruned != null) {
          _criteria = pruned;
          emit(UserActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(UserActionFailure(failure));
        emit(UserListState(filter: _filter, criteria: _criteria));
      },
      (paged) async {
        // Página esvaziou (ex.: exclusão do último item) → recua para a
        // última página existente em vez de mostrar lista vazia.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _page = paged.pageCount;
          return _reload(emit);
        }
        // A resposta é a fonte da verdade (clamp/config da API — D4/D5).
        _page = paged.page;
        _pageSize = paged.pageSize;
        emit(UserListState(
          items: paged.items,
          filter: _filter,
          criteria: _criteria,
          page: paged.page,
          pageSize: paged.pageSize,
          total: paged.total,
        ));
      },
    );
  }

  Future<void> _onEditPressed(
      UserEditPressed event, Emitter<UserState> emit) async {
    emit(UserListState(loading: true, criteria: _criteria));
    final result = await get(event.id);
    result.fold(
      (failure) {
        emit(UserActionFailure(failure));
        emit(UserListState(criteria: _criteria));
      },
      (user) => emit(UserFormState(editing: user)),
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
          (owner) async => emit(UserFormState(editing: owner)),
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
