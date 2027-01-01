import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/payment_type_entity.dart';
import '../../domain/usecase/payment_type_delete.dart';
import '../../domain/usecase/payment_type_getlist.dart';
import '../../domain/usecase/payment_type_post.dart';
import '../../domain/usecase/payment_type_put.dart';

import '../../../../shared/search/search_criterion.dart';

part 'payment_type_event.dart';
part 'payment_type_state.dart';

/// Orquestra as Formas de Pagamento (workflow do Valdo, 2026-07-18):
/// lista das formas VINCULADAS ↔ formulário. Criar = vincular do catálogo
/// central (lookup) OU criar/reusar pela descrição — reused=true vira
/// SnackBar informativo (a forma já existia e foi apenas vinculada);
/// editar = só o vínculo (PaymentTypeLinkAttrs); excluir = desvincular.
class PaymentTypeBloc extends Bloc<PaymentTypeEvent, PaymentTypeState> {
  PaymentTypeBloc({
    required this.getlist,
    required this.post,
    required this.put,
    required this.delete,
    required this.sortPreference,
  }) : super(const PaymentTypeListState(loading: true)) {
    on<PaymentTypeListRequested>(_onListRequested);
    on<PaymentTypeSortRequested>(_onSortRequested);
    on<PaymentTypeNewPressed>((event, emit) {
      _turn++;
      _editing = null;
      emit(const PaymentTypeFormState());
    });
    on<PaymentTypeEditPressed>((event, emit) {
      _turn++;
      _editing = event.paymentType;
      emit(PaymentTypeFormState(editing: event.paymentType));
    });
    on<PaymentTypeBackToListPressed>((event, emit) => _reload(emit));
    on<PaymentTypeSaveRequested>(_onSaveRequested);
    on<PaymentTypeDeleteRequested>(_onDeleteRequested);
  }

  final PaymentTypeGetlist getlist;
  final PaymentTypePost post;
  final PaymentTypePut put;
  final PaymentTypeDelete delete;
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
      .sortOf(ListSortKeys.paymentTypes)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  PaymentTypeListState _listState({
    List<LinkedPaymentType> items = const [],
    bool loading = false,
    int? total,
  }) =>
      PaymentTypeListState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Vínculo aberto no form (null = novo) — preserva o editing nos
  /// re-emits de saving/falha.
  LinkedPaymentType? _editing;

  Future<void> _onListRequested(
      PaymentTypeListRequested event, Emitter<PaymentTypeState> emit) async {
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
      PaymentTypeSortRequested event, Emitter<PaymentTypeState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.paymentTypes, event.sort));
    await _reload(emit);
  }

  Future<void> _reload(Emitter<PaymentTypeState> emit) async {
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
          emit(PaymentTypeActionFailure(searchCriterionRemoved(failure)));
          return _reload(emit);
        }
        emit(PaymentTypeActionFailure(failure));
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

  Future<void> _onSaveRequested(
      PaymentTypeSaveRequested event, Emitter<PaymentTypeState> emit) async {
    final editing = event.editingId != null;
    // O vínculo aberto fica em _editing (setado no EditPressed) — o cache
    // _all não existe mais (filtro remoto, D7).
    final current = editing
        ? (_editing ?? LinkedPaymentType(id: event.editingId!))
        : null;
    emit(PaymentTypeFormState(editing: current, saving: true));

    if (editing) {
      final result = await put(event.editingId!,
          attrs: event.attrs, idNfce: event.idNfce);
      await result.fold(
        (failure) async {
          emit(PaymentTypeActionFailure(failure));
          // Mesmo editing → o form continua montado: preserva o que o
          // usuário digitou e permite ancorar o fields[] no campo.
          emit(PaymentTypeFormState(editing: current));
        },
        (_) async {
          emit(const PaymentTypeActionSuccess('register.saved'));
          await _reload(emit);
        },
      );
      return;
    }

    final result = await post(
      catalogId: event.catalogId,
      description: event.description,
      idNfce: event.idNfce,
      attrs: event.attrs,
    );
    await result.fold(
      (failure) async {
        emit(PaymentTypeActionFailure(failure));
        emit(const PaymentTypeFormState());
      },
      (postResult) async {
        // reused = a forma já existia no catálogo (foi apenas vinculada)
        emit(PaymentTypeActionSuccess(postResult.reused
            ? 'forms.paymentType.reused'
            : 'register.saved'));
        await _reload(emit);
      },
    );
  }

  Future<void> _onDeleteRequested(
      PaymentTypeDeleteRequested event, Emitter<PaymentTypeState> emit) async {
    final result = await delete(event.id);
    await result.fold(
      (failure) async => emit(PaymentTypeActionFailure(failure)),
      (_) async {
        emit(const PaymentTypeActionSuccess('forms.paymentType.unlinked'));
        await _reload(emit);
      },
    );
  }
}
