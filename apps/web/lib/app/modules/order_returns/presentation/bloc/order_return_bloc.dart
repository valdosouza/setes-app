import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/order_return_entity.dart';
import '../../domain/usecase/order_return_billing_invoice.dart';
import '../../domain/usecase/order_return_billing_validate.dart';
import '../../domain/usecase/order_return_delete.dart';
import '../../domain/usecase/order_return_get.dart';
import '../../domain/usecase/order_return_getlist.dart';
import '../../domain/usecase/order_return_item_delete.dart';
import '../../domain/usecase/order_return_item_quantity_put.dart';
import '../../domain/usecase/order_return_post.dart';

part 'order_return_event.dart';
part 'order_return_state.dart';

/// Orquestra a Devolução de Mercadoria — TELA DE PROCESSO (molde orders):
/// lista em abas Abertas × Faturadas ↔ detalhe da devolução. A devolução
/// NASCE no módulo orders (ação "Devolver" no pedido faturado) com itens
/// pré-carregados pela API; aqui o usuário só edita quantidade (teto
/// maxQuantity), remove item, cancela ou fatura. Toda operação chama a API
/// e RECARREGA — total e status vivem no servidor. Faturamento é duas
/// chamadas (validate → invoice) ao módulo billing com adjustment =
/// { cfopId }, direto pela API (sem módulo billing próprio no app).
/// Falhas carregam o [Failure] INTEIRO no one-shot (Framework de
/// Mensagens): a página entrega à PONTE, que deriva o canal.
class OrderReturnBloc extends Bloc<OrderReturnEvent, OrderReturnState> {
  OrderReturnBloc({
    required this.getlist,
    required this.get,
    required this.post,
    required this.delete,
    required this.itemQuantityPut,
    required this.itemDelete,
    required this.billingValidate,
    required this.billingInvoice,
    required this.sortPreference,
  }) : super(const OrderReturnListState(loading: true)) {
    on<OrderReturnListRequested>(_onListRequested);
    on<OrderReturnSortRequested>(_onSortRequested);
    on<OrderReturnOpenRequested>(_onOpenRequested);
    on<OrderReturnViewRequested>(_onViewRequested);
    on<OrderReturnBackToListPressed>((event, emit) => _reloadList(emit));
    on<OrderReturnCancelRequested>(_onCancelRequested);
    on<OrderReturnItemQuantityRequested>(_onItemQuantityRequested);
    on<OrderReturnItemRemoveRequested>(_onItemRemoveRequested);
    on<OrderReturnBillingValidateRequested>(_onBillingValidateRequested);
    on<OrderReturnBillingInvoiceRequested>(_onBillingInvoiceRequested);
  }

  final OrderReturnGetlist getlist;
  final OrderReturnGet get;
  final OrderReturnPost post;
  final OrderReturnDelete delete;
  final OrderReturnItemQuantityPut itemQuantityPut;
  final OrderReturnItemDelete itemDelete;
  final OrderReturnBillingValidate billingValidate;
  final OrderReturnBillingInvoiceUsecase billingInvoice;
  final ListSortPreference sortPreference;

  /// Aba ativa ('A' abertas | 'F' faturadas).
  String _status = 'A';

  /// O último pedido aplicado (filtro, página, critérios e ordem) — vale em
  /// todas as abas, e a volta do detalhe devolve o usuário onde estava.
  ListRequest _request = const ListRequest();
  List<ListSortOption> _sortOptions = const [];

  /// Número da última tela pedida: a resposta de uma lista anterior é
  /// descartada (duas trocas de ordem não podem terminar na antiga, e a lista
  /// em voo não cobre o detalhe aberto depois dela).
  int _turn = 0;

  /// A leitura da ordem gravada, uma por visita: toda carga da lista espera
  /// por ela.
  Future<void>? _opening;

  Future<void> _openWithSavedSort() => _opening ??= sortPreference
      .sortOf(ListSortKeys.orderReturns)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  OrderReturnListState _listState({
    List<OrderReturnListItem> items = const [],
    bool loading = false,
    int? total,
  }) =>
      OrderReturnListState(
        items: items,
        loading: loading,
        status: _status,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  /// Devolução aberta no detalhe — preserva o conteúdo nos re-emits de
  /// saving/falha sem nova consulta.
  OrderReturnFull? _detail;

  Future<void> _reloadList(Emitter<OrderReturnState> emit) async {
    _detail = null;
    final turn = ++_turn;
    // a tela já mostra a aba e o filtro pedidos enquanto a ordem gravada chega
    emit(_listState(loading: true));
    await _openWithSavedSort();
    if (isClosed || turn != _turn) return;
    final result = await getlist(_status, _request);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado é descartado + aviso + recarga.
        final pruned = _request.criteria.withoutRejected(failure);
        if (pruned != null) {
          _request = _request.withCriteria(pruned).withPage(_request.page);
          emit(OrderReturnActionFailure(searchCriterionRemoved(failure)));
          return _reloadList(emit);
        }
        emit(OrderReturnActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        // Página esvaziou (ex.: o último item da página mudou de aba) →
        // recua para a última página existente em vez de lista vazia.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _request = _request.withPage(paged.pageCount);
          return _reloadList(emit);
        }
        // A resposta é a fonte da verdade (clamp/config da API — D4/D5).
        _request = _request.withApplied(paged);
        _sortOptions = paged.sortOptions;
        emit(_listState(items: paged.items, total: paged.total));
      },
    );
  }

  /// Recarrega o detalhe (o total é recalculado no servidor a cada
  /// operação de item).
  Future<void> _reloadDetail(int id, Emitter<OrderReturnState> emit) async {
    final result = await get(id);
    await result.fold(
      (failure) async {
        emit(OrderReturnActionFailure(failure));
        await _reloadList(emit);
      },
      (full) async {
        _detail = full;
        emit(OrderReturnDetailState(orderReturn: full));
      },
    );
  }

  Future<void> _onListRequested(
      OrderReturnListRequested event, Emitter<OrderReturnState> emit) async {
    _status = event.status ?? _status;
    // Filtro/aba/tamanho novos voltam à página 1 (default do evento); só
    // a navegação da barra manda outra página.
    _request = ListRequest(
      filter: event.filter ?? _request.filter,
      page: event.page,
      pageSize: event.pageSize ?? _request.pageSize,
      criteria: event.criteria ?? _request.criteria,
      sort: _request.sort,
    );
    await _reloadList(emit);
  }

  /// Gravar não segura a tela, e a falha é silenciosa (a ordem segue valendo
  /// nesta visita).
  Future<void> _onSortRequested(
      OrderReturnSortRequested event, Emitter<OrderReturnState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.orderReturns, event.sort));
    await _reloadList(emit);
  }

  Future<void> _onOpenRequested(
      OrderReturnOpenRequested event, Emitter<OrderReturnState> emit) async {
    _turn++;
    emit(_listState(loading: true));
    final result = await post(event.saleOrderId);
    await result.fold(
      (failure) async {
        emit(OrderReturnActionFailure(failure));
        await _reloadList(emit);
      },
      (id) async {
        emit(const OrderReturnActionSuccess('forms.orderReturn.opened'));
        await _reloadDetail(id, emit);
      },
    );
  }

  Future<void> _onViewRequested(
      OrderReturnViewRequested event, Emitter<OrderReturnState> emit) async {
    _turn++;
    emit(_listState(loading: true));
    await _reloadDetail(event.id, emit);
  }

  Future<void> _onCancelRequested(
      OrderReturnCancelRequested event, Emitter<OrderReturnState> emit) async {
    final detail = _detail;
    if (detail != null) {
      emit(OrderReturnDetailState(orderReturn: detail, saving: true));
    }
    final result = await delete(event.id);
    await result.fold(
      (failure) async {
        emit(OrderReturnActionFailure(failure));
        if (detail != null) emit(OrderReturnDetailState(orderReturn: detail));
      },
      (_) async {
        emit(const OrderReturnActionSuccess('forms.orderReturn.canceled'));
        await _reloadList(emit);
      },
    );
  }

  Future<void> _onItemQuantityRequested(OrderReturnItemQuantityRequested event,
      Emitter<OrderReturnState> emit) async {
    final detail = _detail;
    if (detail != null) {
      emit(OrderReturnDetailState(orderReturn: detail, saving: true));
    }
    final result =
        await itemQuantityPut(event.returnId, event.itemId, event.quantity);
    await result.fold(
      (failure) async {
        emit(OrderReturnActionFailure(failure));
        if (detail != null) emit(OrderReturnDetailState(orderReturn: detail));
      },
      (_) async {
        emit(const OrderReturnActionSuccess('register.saved'));
        await _reloadDetail(event.returnId, emit);
      },
    );
  }

  Future<void> _onItemRemoveRequested(OrderReturnItemRemoveRequested event,
      Emitter<OrderReturnState> emit) async {
    final detail = _detail;
    if (detail != null) {
      emit(OrderReturnDetailState(orderReturn: detail, saving: true));
    }
    final result = await itemDelete(event.returnId, event.itemId);
    await result.fold(
      (failure) async {
        emit(OrderReturnActionFailure(failure));
        if (detail != null) emit(OrderReturnDetailState(orderReturn: detail));
      },
      (_) async {
        emit(const OrderReturnActionSuccess('register.deleted'));
        await _reloadDetail(event.returnId, emit);
      },
    );
  }

  Future<void> _onBillingValidateRequested(
      OrderReturnBillingValidateRequested event,
      Emitter<OrderReturnState> emit) async {
    final detail = _detail;
    if (detail != null) {
      emit(OrderReturnDetailState(orderReturn: detail, saving: true));
    }
    final result = await billingValidate(event.returnId, event.cfopId);
    await result.fold(
      (failure) async {
        emit(OrderReturnActionFailure(failure));
        // R4 do gate socrático 2026-08-24: falha pode vir de corrida com
        // devolução irmã — o detalhe (maxQuantity) precisa vir FRESCO da
        // API, nunca do snapshot local.
        await _reloadDetail(event.returnId, emit);
      },
      (validation) async {
        emit(OrderReturnBillingValidated(validation, event.cfopId));
        if (detail != null) emit(OrderReturnDetailState(orderReturn: detail));
      },
    );
  }

  Future<void> _onBillingInvoiceRequested(
      OrderReturnBillingInvoiceRequested event,
      Emitter<OrderReturnState> emit) async {
    final detail = _detail;
    if (detail != null) {
      emit(OrderReturnDetailState(orderReturn: detail, saving: true));
    }
    final result = await billingInvoice(event.returnId, event.cfopId);
    await result.fold(
      (failure) async {
        emit(OrderReturnActionFailure(failure));
        // R4: idem — o 422 RETURN_INVALID de corrida chega SÓ aqui; o
        // usuário ajusta contra tetos atualizados, não defasados.
        await _reloadDetail(event.returnId, emit);
      },
      (invoiceResult) async {
        emit(OrderReturnBillingInvoiced(invoiceResult));
        // Fluxo do processo: a devolução faturada aparece na aba Faturadas
        // — troca de aba SEMPRE volta à página 1.
        _status = 'F';
        _request = _request.withPage(1);
        await _reloadList(emit);
      },
    );
  }
}
