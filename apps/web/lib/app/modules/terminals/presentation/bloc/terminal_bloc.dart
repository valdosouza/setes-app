import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/terminal_entity.dart';
import '../../domain/usecase/terminal_delete.dart';
import '../../domain/usecase/terminal_getlist.dart';
import '../../domain/usecase/terminal_post.dart';
import '../../domain/usecase/terminal_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'terminal_event.dart';
part 'terminal_state.dart';

/// Orquestra o CRUD de Terminal: alterna pesquisa ↔ formulário e executa
/// as operações via usecases (ARQUITETURA_MODULOS.md — a fábrica Register*
/// é apresentação pura; sucesso/erro viram estados one-shot que a página
/// entrega à PONTE de feedback — Framework de Mensagens, Onda B).
class TerminalBloc extends Bloc<TerminalEvent, TerminalState> {
  TerminalBloc({
    required this.getlist,
    required this.post,
    required this.put,
    required this.delete,
  }) : super(const TerminalListState(loading: true)) {
    on<TerminalListRequested>(_onListRequested);
    on<TerminalNewPressed>((event, emit) => emit(const TerminalFormState()));
    on<TerminalEditPressed>(
        (event, emit) => emit(TerminalFormState(editing: event.terminal)));
    on<TerminalBackToListPressed>((event, emit) => _reload(emit));
    on<TerminalSaveRequested>(_onSaveRequested);
    on<TerminalDeleteRequested>(_onDeleteRequested);
  }

  final TerminalGetlist getlist;
  final TerminalPost post;
  final TerminalPut put;
  final TerminalDelete delete;

  /// Últimos filtro/página/tamanho aplicados — recarga após salvar/excluir/
  /// voltar devolve o usuário exatamente onde estava (paginação, critério 6).
  String _filter = '';
  int _page = 1;
  int? _pageSize;

  /// Pesquisa avançada corrente (D-BA8: sobrevive à volta do form).
  SearchCriteriaValues _criteria = SearchCriteriaValues.empty;

  Future<void> _onListRequested(
      TerminalListRequested event, Emitter<TerminalState> emit) async {
    _filter = event.filter;
    _page = event.page;
    _pageSize = event.pageSize ?? _pageSize;
    _criteria = event.criteria ?? _criteria;
    await _reload(emit);
  }

  Future<void> _reload(Emitter<TerminalState> emit) async {
    emit(TerminalListState(loading: true, filter: _filter, criteria: _criteria));
    final result = await getlist(_filter,
        page: _page, pageSize: _pageSize, criteria: _criteria);
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado pela API é DESCARTADO, o usuário é
        // avisado e a lista recarrega com os demais — nunca fica travada.
        final pruned = _criteria.withoutRejected(failure);
        if (pruned != null) {
          _criteria = pruned;
          emit(TerminalActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(TerminalActionFailure(failure));
        emit(TerminalListState(filter: _filter, criteria: _criteria));
      },
      (paged) async {
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _page = paged.pageCount;
          return _reload(emit);
        }
        _page = paged.page;
        _pageSize = paged.pageSize;
        emit(TerminalListState(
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

  Future<void> _onSaveRequested(
      TerminalSaveRequested event, Emitter<TerminalState> emit) async {
    emit(TerminalFormState(
        editing: event.creating ? null : event.terminal, saving: true));
    final result = event.creating
        ? await post(event.terminal)
        : await put(event.terminal);
    await result.fold(
      (failure) async {
        emit(TerminalActionFailure(failure));
        emit(TerminalFormState(
            editing: event.creating ? null : event.terminal));
      },
      (_) async {
        emit(const TerminalActionSuccess('register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      TerminalDeleteRequested event, Emitter<TerminalState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(TerminalActionFailure(failure)),
      (_) async {
        emit(const TerminalActionSuccess('register.deleted'));
        await _reload(emit);
      },
    );
  }
}
