import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/field_config/entity/field_config_entity.dart';
import '../../../../shared/interface_vitrine/interface_vitrine_entity.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../domain/usecase/interface_fields_getfields.dart';
import '../../domain/usecase/interface_fields_getvitrine.dart';
import '../../domain/usecase/interface_fields_savefield.dart';

part 'interface_fields_event.dart';
part 'interface_fields_state.dart';

/// Orquestra o painel de campos configuráveis (decisão 6 da Fase 2):
/// vitrine de interfaces ↔ campos da interface aberta; salvar config de um
/// campo recarrega a lista (a API invalida o cache da config resolvida).
class InterfaceFieldsBloc
    extends Bloc<InterfaceFieldsEvent, InterfaceFieldsState> {
  InterfaceFieldsBloc({
    required this.getVitrine,
    required this.getFields,
    required this.saveField,
    required this.sortPreference,
  }) : super(const InterfaceFieldsVitrineState(loading: true)) {
    on<InterfaceFieldsVitrineRequested>(_onVitrineRequested);
    on<InterfaceFieldsSortRequested>(_onSortRequested);
    on<InterfaceFieldsInterfaceOpened>(_onInterfaceOpened);
    on<InterfaceFieldsBackToVitrine>((event, emit) => _reloadVitrine(emit));
    on<InterfaceFieldsFieldSaveRequested>(_onFieldSaveRequested);
  }

  final InterfaceFieldsGetvitrine getVitrine;
  final InterfaceFieldsGetfields getFields;
  final InterfaceFieldsSavefield saveField;
  final ListSortPreference sortPreference;

  /// O último pedido aplicado — recarga ao voltar da lista de campos devolve o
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
      .sortOf(ListSortKeys.interfaceFields)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  InterfaceFieldsVitrineState _listState({
    List<InterfaceVitrineEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      InterfaceFieldsVitrineState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onVitrineRequested(InterfaceFieldsVitrineRequested event,
      Emitter<InterfaceFieldsState> emit) async {
    _request = ListRequest(
      filter: event.filter,
      page: event.page,
      pageSize: event.pageSize ?? _request.pageSize,
      criteria: event.criteria ?? _request.criteria,
      sort: _request.sort,
    );
    await _reloadVitrine(emit);
  }

  /// Gravar não segura a tela, e a falha é silenciosa (a ordem segue valendo
  /// nesta visita).
  Future<void> _onSortRequested(
      InterfaceFieldsSortRequested event, Emitter<InterfaceFieldsState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.interfaceFields, event.sort));
    await _reloadVitrine(emit);
  }

  Future<void> _reloadVitrine(Emitter<InterfaceFieldsState> emit) async {
    final turn = ++_turn;
    // a tela já mostra o filtro pedido enquanto a ordem gravada chega
    emit(_listState(loading: true));
    await _openWithSavedSort();
    if (turn != _turn) return;
    final result = await getVitrine(_request);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado pela API é DESCARTADO, o usuário é
        // avisado e a lista recarrega com os demais — nunca fica travada.
        final pruned = _request.criteria.withoutRejected(failure);
        if (pruned != null) {
          _request = _request.withCriteria(pruned).withPage(_request.page);
          emit(InterfaceFieldsActionFailure(searchCriterionRemoved(failure)));
          return _reloadVitrine(emit);
        }
        emit(InterfaceFieldsActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        // Página esvaziou (filtro/clamp) → recua para a última página
        // existente em vez de mostrar lista vazia.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _request = _request.withPage(paged.pageCount);
          return _reloadVitrine(emit);
        }
        // A resposta é a fonte da verdade (clamp/config da API — D4/D5).
        _request = _request.withApplied(paged);
        _sortOptions = paged.sortOptions;
        emit(_listState(items: paged.items, total: paged.total));
      },
    );
  }

  Future<void> _onInterfaceOpened(InterfaceFieldsInterfaceOpened event,
      Emitter<InterfaceFieldsState> emit) async {
    _turn++;
    await _reloadFields(event.iface, emit);
  }

  Future<void> _reloadFields(InterfaceVitrineEntity iface,
      Emitter<InterfaceFieldsState> emit) async {
    emit(InterfaceFieldsFieldsState(iface: iface, loading: true));
    final result = await getFields(iface.id);
    result.fold(
      (failure) {
        emit(InterfaceFieldsActionFailure(failure));
        emit(_listState());
      },
      (fields) => emit(InterfaceFieldsFieldsState(iface: iface, fields: fields)),
    );
  }

  Future<void> _onFieldSaveRequested(InterfaceFieldsFieldSaveRequested event,
      Emitter<InterfaceFieldsState> emit) async {
    final current = state;
    if (current is! InterfaceFieldsFieldsState) return;

    emit(InterfaceFieldsFieldsState(
        iface: current.iface, fields: current.fields, saving: true));
    final result = await saveField(
      interfaceId: current.iface.id,
      fieldName: event.fieldName,
      caption: event.caption,
      required: event.required,
      mask: event.mask,
    );
    await result.fold(
      (failure) async {
        emit(InterfaceFieldsActionFailure(failure));
        emit(InterfaceFieldsFieldsState(
            iface: current.iface, fields: current.fields));
      },
      (_) async {
        emit(const InterfaceFieldsActionSuccess('forms.interfaceFields.saved'));
        await _reloadFields(current.iface, emit);
      },
    );
  }
}
