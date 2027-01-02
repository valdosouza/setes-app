import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/object_provider.dart';
import '../../domain/usecase/provider_delete.dart';
import '../../domain/usecase/provider_get.dart';
import '../../domain/usecase/provider_getlist.dart';
import '../../domain/usecase/provider_post.dart';
import '../../domain/usecase/provider_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'provider_event.dart';
part 'provider_state.dart';

/// Orquestra o CRUD de Fornecedor: alterna pesquisa ↔ formulário e guarda
/// o DRAFT do ObjectProvider inteiro (skill cadastro-entidade-fiscal.md) —
/// as abas editam fatias via onChanged (ProviderDraftChanged) e salvar é
/// 1 evento com o objeto completo.
///
/// Mesmo desenho do CarrierBloc (Onda 3, espelho da Onda 2): POST com
/// reused=true vira SnackBar informativo; 409 de papel duplicado
/// (code DUP_ROLE) vira o one-shot ProviderDuplicateRole — a página
/// oferece abrir em edição.
class ProviderBloc extends Bloc<ProviderEvent, ProviderBlocState> {
  ProviderBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const ProviderListState(loading: true)) {
    on<ProviderListRequested>(_onListRequested);
    on<ProviderSortRequested>(_onSortRequested);
    on<ProviderNewPressed>((event, emit) {
      _turn++;
      emit(const ProviderFormState(draft: ObjectProvider(), creating: true));
    });
    on<ProviderEditPressed>(_onEditPressed);
    on<ProviderDraftChanged>(_onDraftChanged);
    on<ProviderBackToListPressed>((event, emit) => _reload(emit));
    on<ProviderSaveRequested>(_onSaveRequested);
    on<ProviderDeleteRequested>(_onDeleteRequested);
  }

  final ProviderGetlist getlist;
  final ProviderGet get;
  final ProviderPost post;
  final ProviderPut put;
  final ProviderDelete delete;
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
      .sortOf(ListSortKeys.providers)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  ProviderListState _listState({
    List<ProviderListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      ProviderListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      ProviderListRequested event, Emitter<ProviderBlocState> emit) async {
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
      ProviderSortRequested event, Emitter<ProviderBlocState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.providers, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<ProviderBlocState> emit) async {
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
          emit(ProviderActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(ProviderActionFailure(failure));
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

  /// Edição: busca o objeto COMPLETO (GET :id) antes de abrir o form.
  Future<void> _onEditPressed(
      ProviderEditPressed event, Emitter<ProviderBlocState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is ProviderListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(ProviderActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is ProviderListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (provider) async =>
          emit(ProviderFormState(draft: provider, creating: false)),
    );
  }

  /// As abas editam fatias do draft — o bloc só reemite o form atualizado.
  void _onDraftChanged(
      ProviderDraftChanged event, Emitter<ProviderBlocState> emit) {
    final current = state;
    if (current is! ProviderFormState) return;
    emit(ProviderFormState(draft: event.draft, creating: current.creating));
  }

  /// 409 de papel duplicado: erro CONHECIDO do catálogo (code == 'DUP_ROLE',
  /// R8 do Framework de Mensagens) — o id do registro existente vem em
  /// fields[0].message (contrato dos módulos da cadeia fiscal na API).
  int? _duplicateRoleId(Failure failure) {
    if (failure.code != 'DUP_ROLE') return null;
    final idText = failure.fieldMessage('id');
    return idText != null ? int.tryParse(idText) : null;
  }

  Future<void> _onSaveRequested(
      ProviderSaveRequested event, Emitter<ProviderBlocState> emit) async {
    emit(ProviderFormState(
        draft: event.draft, creating: event.creating, saving: true));

    void onFailure(Failure failure) {
      final existingId = _duplicateRoleId(failure);
      if (existingId != null) {
        emit(ProviderDuplicateRole(existingId));
      } else {
        emit(ProviderActionFailure(failure));
      }
      emit(ProviderFormState(draft: event.draft, creating: event.creating));
    }

    if (event.creating) {
      final result = await post(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (postResult) async {
          // reused = a API reaproveitou entity existente (decisões 1 e 9).
          emit(ProviderActionSuccess(postResult.reused
              ? 'forms.provider.reusedEntity'
              : 'register.saved'));
          await _reload(emit);
        },
      );
    } else {
      final result = await put(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (_) async {
          emit(const ProviderActionSuccess('register.saved'));
          await _reload(emit);
        },
      );
    }
  }

  Future<void> _onDeleteRequested(
      ProviderDeleteRequested event, Emitter<ProviderBlocState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(ProviderActionFailure(failure)),
      (_) async {
        emit(const ProviderActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}
