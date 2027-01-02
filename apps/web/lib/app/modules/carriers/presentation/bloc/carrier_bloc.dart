import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/object_carrier.dart';
import '../../domain/usecase/carrier_delete.dart';
import '../../domain/usecase/carrier_get.dart';
import '../../domain/usecase/carrier_getlist.dart';
import '../../domain/usecase/carrier_post.dart';
import '../../domain/usecase/carrier_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'carrier_event.dart';
part 'carrier_state.dart';

/// Orquestra o CRUD de Transportadora: alterna pesquisa ↔ formulário e
/// guarda o DRAFT do ObjectCarrier inteiro (skill
/// cadastro-entidade-fiscal.md) — as abas editam fatias via onChanged
/// (CarrierDraftChanged) e salvar é 1 evento com o objeto completo.
///
/// Mesmo desenho do CollaboratorBloc: POST com reused=true vira SnackBar
/// informativo; 409 de papel duplicado (code DUP_ROLE) vira o one-shot
/// CarrierDuplicateRole — a página oferece abrir em edição.
class CarrierBloc extends Bloc<CarrierEvent, CarrierBlocState> {
  CarrierBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const CarrierListState(loading: true)) {
    on<CarrierListRequested>(_onListRequested);
    on<CarrierSortRequested>(_onSortRequested);
    on<CarrierNewPressed>((event, emit) {
      _turn++;
      emit(const CarrierFormState(draft: ObjectCarrier(), creating: true));
    });
    on<CarrierEditPressed>(_onEditPressed);
    on<CarrierDraftChanged>(_onDraftChanged);
    on<CarrierBackToListPressed>((event, emit) => _reload(emit));
    on<CarrierSaveRequested>(_onSaveRequested);
    on<CarrierDeleteRequested>(_onDeleteRequested);
  }

  final CarrierGetlist getlist;
  final CarrierGet get;
  final CarrierPost post;
  final CarrierPut put;
  final CarrierDelete delete;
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
      .sortOf(ListSortKeys.carriers)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  CarrierListState _listState({
    List<CarrierListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      CarrierListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onListRequested(
      CarrierListRequested event, Emitter<CarrierBlocState> emit) async {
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
      CarrierSortRequested event, Emitter<CarrierBlocState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.carriers, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<CarrierBlocState> emit) async {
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
          emit(CarrierActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(CarrierActionFailure(failure));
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
      CarrierEditPressed event, Emitter<CarrierBlocState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is CarrierListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(CarrierActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is CarrierListState && !shown.loading) {
          emit(shown);
        } else {
          await _reload(emit);
        }
      },
      (carrier) async =>
          emit(CarrierFormState(draft: carrier, creating: false)),
    );
  }

  /// As abas editam fatias do draft — o bloc só reemite o form atualizado.
  void _onDraftChanged(
      CarrierDraftChanged event, Emitter<CarrierBlocState> emit) {
    final current = state;
    if (current is! CarrierFormState) return;
    emit(CarrierFormState(draft: event.draft, creating: current.creating));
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
      CarrierSaveRequested event, Emitter<CarrierBlocState> emit) async {
    emit(CarrierFormState(
        draft: event.draft, creating: event.creating, saving: true));

    void onFailure(Failure failure) {
      final existingId = _duplicateRoleId(failure);
      if (existingId != null) {
        emit(CarrierDuplicateRole(existingId));
      } else {
        emit(CarrierActionFailure(failure));
      }
      emit(CarrierFormState(draft: event.draft, creating: event.creating));
    }

    if (event.creating) {
      final result = await post(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (postResult) async {
          // reused = a API reaproveitou entity existente (decisões 1 e 9).
          emit(CarrierActionSuccess(postResult.reused
              ? 'forms.carrier.reusedEntity'
              : 'register.saved'));
          await _reload(emit);
        },
      );
    } else {
      final result = await put(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (_) async {
          emit(const CarrierActionSuccess('register.saved'));
          await _reload(emit);
        },
      );
    }
  }

  Future<void> _onDeleteRequested(
      CarrierDeleteRequested event, Emitter<CarrierBlocState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(CarrierActionFailure(failure)),
      (_) async {
        emit(const CarrierActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}
