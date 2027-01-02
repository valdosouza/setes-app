import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/object_customer.dart';
import '../../domain/usecase/customer_delete.dart';
import '../../domain/usecase/customer_get.dart';
import '../../domain/usecase/customer_getlist.dart';
import '../../domain/usecase/customer_post.dart';
import '../../domain/usecase/customer_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'customer_event.dart';
part 'customer_state.dart';

/// Orquestra o CRUD de Cliente: alterna pesquisa ↔ formulário e guarda o
/// DRAFT do ObjectCustomer inteiro (skill cadastro-entidade-fiscal.md) —
/// as abas editam fatias via onChanged (CustomerDraftChanged) e salvar é
/// 1 evento com o objeto completo.
///
/// Fase 3 Entidade Única: POST com reused=true vira SnackBar informativo;
/// 409 de papel duplicado (fields[0].field == 'id') vira o one-shot
/// CustomerDuplicateRole — a página oferece abrir em edição (decisão 2).
class CustomerBloc extends Bloc<CustomerEvent, CustomerBlocState> {
  CustomerBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const CustomerListState(loading: true)) {
    on<CustomerListRequested>(_onListRequested);
    on<CustomerSortRequested>(_onSortRequested);
    on<CustomerNewPressed>(_onNewPressed);
    on<CustomerEditPressed>(_onEditPressed);
    on<CustomerDraftChanged>(_onDraftChanged);
    on<CustomerBackToListPressed>((event, emit) => _reload(emit));
    on<CustomerSaveRequested>(_onSaveRequested);
    on<CustomerDeleteRequested>(_onDeleteRequested);
  }

  final CustomerGetlist getlist;
  final CustomerGet get;
  final CustomerPost post;
  final CustomerPut put;
  final CustomerDelete delete;
  final ListSortPreference sortPreference;

  /// O último pedido aplicado — recarga após salvar/excluir/voltar devolve o
  /// usuário exatamente onde estava (paginação, critério 6), com os critérios
  /// (D-BA8) e a ordem. O bloc é singleton do módulo — sair da tela = módulo
  /// descartado = limpa.
  ListRequest _request = const ListRequest();
  List<ListSortOption> _sortOptions = const [];

  /// A leitura da ordem gravada, uma por visita: a primeira carga já sai com
  /// ela, e o que for pedido nesse intervalo espera a mesma leitura.
  Future<void>? _opening;

  /// Número da última carga: resposta de uma anterior é descartada (duas
  /// trocas rápidas de direção não podem terminar na antiga).
  int _turn = 0;

  Future<void> _openWithSavedSort() => _opening ??= sortPreference
      .sortOf(ListSortKeys.customers)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  CustomerListState _listState({
    List<CustomerListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      CustomerListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Cadastro novo com as pré-seleções do Framework de Configurações
  /// (piloto, decisões 10 e 14) aplicadas sobre o draft padrão.
  void _onNewPressed(CustomerNewPressed event, Emitter<CustomerBlocState> emit) {
    _turn++;
    var draft = const ObjectCustomer();
    if (event.personType != null) {
      draft = draft.copyWith(personType: event.personType);
    }
    if (event.consumer != null) {
      draft = draft.copyWith(tax: EntityTaxData(consumer: event.consumer!));
    }
    emit(CustomerFormState(draft: draft, creating: true));
  }

  Future<void> _onListRequested(
      CustomerListRequested event, Emitter<CustomerBlocState> emit) async {
    final turn = ++_turn;
    _request = ListRequest(
      filter: event.filter,
      page: event.page,
      pageSize: event.pageSize ?? _request.pageSize,
      criteria: event.criteria ?? _request.criteria,
      sort: _request.sort,
    );
    // a tela já mostra a aba e o filtro pedidos enquanto a preferência chega
    emit(_listState(loading: true));
    await _openWithSavedSort();
    if (turn != _turn) return;
    await _reload(emit);
  }

  /// Gravar não segura a tela, e a falha é silenciosa (a ordem segue valendo
  /// nesta visita).
  Future<void> _onSortRequested(
      CustomerSortRequested event, Emitter<CustomerBlocState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.customers, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<CustomerBlocState> emit) async {
    final turn = ++_turn;
    emit(_listState(loading: true));
    final result = await getlist(_request);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado pela API é DESCARTADO, o usuário é
        // avisado e a lista recarrega com os demais — nunca fica travada.
        final pruned = _request.criteria.withoutRejected(failure);
        if (pruned != null) {
          _request = _request.withCriteria(pruned).withPage(_request.page);
          emit(CustomerActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(CustomerActionFailure(failure));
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
      CustomerEditPressed event, Emitter<CustomerBlocState> emit) async {
    final shown = state;
    final turn = ++_turn;
    emit(shown is CustomerListState
        ? _listState(items: shown.items, total: shown.total, loading: true)
        : _listState(loading: true));
    final result = await get(event.id);
    await result.fold(
      (failure) async {
        final current = state;
        emit(CustomerActionFailure(failure));
        if (turn != _turn) {
          // algo mais novo aconteceu durante a leitura: só o aviso
          emit(current);
        } else if (shown is CustomerListState && !shown.loading) {
          emit(shown);
        } else {
          // como no pedido da lista: a ordem gravada pode não ter chegado
          emit(_listState(loading: true));
          await _openWithSavedSort();
          if (turn != _turn) return;
          await _reload(emit);
        }
      },
      (customer) async =>
          emit(CustomerFormState(draft: customer, creating: false)),
    );
  }

  /// As abas editam fatias do draft — o bloc só reemite o form atualizado.
  void _onDraftChanged(
      CustomerDraftChanged event, Emitter<CustomerBlocState> emit) {
    final current = state;
    if (current is! CustomerFormState) return;
    emit(CustomerFormState(draft: event.draft, creating: current.creating));
  }

  /// 409 de papel duplicado: erro CONHECIDO do catálogo (code == 'DUP_ROLE',
  /// R8 do Framework de Mensagens) — o id do registro existente vem em
  /// fields[0].message (contrato do módulo customers da API).
  int? _duplicateRoleId(Failure failure) {
    if (failure.code != 'DUP_ROLE') return null;
    final idText = failure.fieldMessage('id');
    return idText != null ? int.tryParse(idText) : null;
  }

  Future<void> _onSaveRequested(
      CustomerSaveRequested event, Emitter<CustomerBlocState> emit) async {
    emit(CustomerFormState(
        draft: event.draft, creating: event.creating, saving: true));

    void onFailure(Failure failure) {
      final existingId = _duplicateRoleId(failure);
      if (existingId != null) {
        emit(CustomerDuplicateRole(existingId));
      } else {
        emit(CustomerActionFailure(failure));
      }
      emit(CustomerFormState(draft: event.draft, creating: event.creating));
    }

    if (event.creating) {
      final result = await post(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (postResult) async {
          // reused = a API reaproveitou entity existente (decisões 1 e 9).
          emit(CustomerActionSuccess(postResult.reused
              ? 'forms.customer.reusedEntity'
              : 'register.saved'));
          await _reload(emit);
        },
      );
    } else {
      final result = await put(event.draft);
      await result.fold(
        (failure) async => onFailure(failure),
        (_) async {
          emit(const CustomerActionSuccess('register.saved'));
          await _reload(emit);
        },
      );
    }
  }

  Future<void> _onDeleteRequested(
      CustomerDeleteRequested event, Emitter<CustomerBlocState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(CustomerActionFailure(failure)),
      (_) async {
        emit(const CustomerActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}
