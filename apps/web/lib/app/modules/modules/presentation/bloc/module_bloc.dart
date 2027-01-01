import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/module_entity.dart';
import '../../domain/usecase/module_delete.dart';
import '../../domain/usecase/module_getlist.dart';
import '../../domain/usecase/module_interface_options.dart';
import '../../domain/usecase/module_post.dart';
import '../../domain/usecase/module_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'module_event.dart';
part 'module_state.dart';

/// Orquestra o CRUD dos Módulos de Menu do cliente (interface 'modules',
/// camada 2 do menu — prompt_modulo_menus.md D1–D4): alterna pesquisa ↔
/// formulário via usecases (ARQUITETURA_MODULOS.md — a fábrica Register* é
/// apresentação pura; sucesso/erro viram estados one-shot que a página
/// entrega à PONTE de feedback). Ao abrir o form o bloc carrega as
/// interfaces ELEGÍVEIS (picker + rótulos da seção "Telas do módulo").
class ModuleBloc extends Bloc<ModuleEvent, ModuleState> {
  ModuleBloc({
    required this.getlist,
    required this.interfaceOptions,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const ModuleListState(loading: true)) {
    on<ModuleListRequested>(_onListRequested);
    on<ModuleSortRequested>(_onSortRequested);
    on<ModuleNewPressed>((event, emit) => _openForm(emit, null));
    on<ModuleEditPressed>((event, emit) => _openForm(emit, event.module));
    on<ModuleBackToListPressed>((event, emit) => _reload(emit));
    on<ModuleSaveRequested>(_onSaveRequested);
    on<ModuleDeleteRequested>(_onDeleteRequested);
  }

  final ModuleGetlist getlist;
  final ModuleInterfaceOptions interfaceOptions;
  final ModulePost post;
  final ModulePut put;
  final ModuleDelete delete;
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
      .sortOf(ListSortKeys.modules)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  ModuleListState _listState({
    List<ModuleEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      ModuleListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Cache das elegíveis DENTRO da sessão do bloc (o contrato muda pouco);
  /// falha na carga vira one-shot e o form abre com picker vazio.
  List<ModuleInterfaceOption>? _options;

  Future<void> _onListRequested(
      ModuleListRequested event, Emitter<ModuleState> emit) async {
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
      ModuleSortRequested event, Emitter<ModuleState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.modules, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<ModuleState> emit) async {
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
          emit(ModuleActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(ModuleActionFailure(failure));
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

  /// Abre o formulário carregando as interfaces elegíveis (uma vez por
  /// sessão do bloc). Falha na carga = one-shot + form com picker vazio.
  Future<void> _openForm(
      Emitter<ModuleState> emit, ModuleEntity? editing) async {
    _turn++; // a carga em voo cai já no toque, e não quando o formulário abre
    if (_options == null) {
      final result = await interfaceOptions();
      result.fold(
        (failure) => emit(ModuleActionFailure(failure)),
        (options) => _options = options,
      );
    }
    emit(ModuleFormState(editing: editing, options: _options ?? const []));
  }

  Future<void> _onSaveRequested(
      ModuleSaveRequested event, Emitter<ModuleState> emit) async {
    final options = _options ?? const <ModuleInterfaceOption>[];
    emit(ModuleFormState(
        editing: event.creating ? null : event.module,
        saving: true,
        options: options));
    final result = event.creating
        ? await post(event.module)
        : await put(event.module);
    await result.fold(
      (failure) async {
        emit(ModuleActionFailure(failure));
        emit(ModuleFormState(
            editing: event.creating ? null : event.module,
            options: options));
      },
      (_) async {
        emit(const ModuleActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      ModuleDeleteRequested event, Emitter<ModuleState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(ModuleActionFailure(failure)),
      (_) async {
        emit(const ModuleActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}
