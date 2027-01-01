import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/search/search_criterion.dart';
import '../../domain/entity/settlement_entity.dart';
import '../../domain/usecase/settlement_bills_getlist.dart';
import '../../domain/usecase/settlement_reversal.dart';
import '../../domain/usecase/settlement_settle.dart';
import '../../domain/usecase/settlement_settled_getlist.dart';
import '../../domain/usecase/settlement_statements_get.dart';

part 'settlement_event.dart';
part 'settlement_state.dart';

/// Orquestra a Baixa de Títulos — 2ª TELA DE PROCESSO do produto (Módulo
/// Software House, Onda 5): 3 abas (Em aberto × Baixados × Movimento).
/// Toda ação (baixa em lote, estorno) chama a API e RECARREGA a aba — o
/// saldo do título e os totais do extrato são DERIVADOS no servidor;
/// financeiro NÃO se apaga (estorno = lançamento inverso). Falhas carregam
/// o [Failure] INTEIRO no one-shot (Framework de Mensagens): a página
/// entrega à PONTE, que deriva o canal — os 409 de negócio viram dialog de
/// validação com a mensagem da API.
class SettlementBloc extends Bloc<SettlementEvent, SettlementState> {
  SettlementBloc({
    required this.billsGetlist,
    required this.settle,
    required this.settledGetlist,
    required this.reversal,
    required this.statementsGet,
    required this.sortPreference,
  }) : super(const SettlementBillsState(loading: true)) {
    on<SettlementBillsRequested>(_onBillsRequested);
    on<SettlementBillsSortRequested>(_onBillsSortRequested);
    on<SettlementBillToggled>(_onBillToggled);
    on<SettlementSettleRequested>(_onSettleRequested);
    on<SettlementSettledRequested>(_onSettledRequested);
    on<SettlementSettledSortRequested>(_onSettledSortRequested);
    on<SettlementReversalRequested>(_onReversalRequested);
    on<SettlementStatementsRequested>(_onStatementsRequested);
  }

  final SettlementBillsGetlist   billsGetlist;
  final SettlementSettle         settle;
  final SettlementSettledGetlist settledGetlist;
  final SettlementReversal       reversal;
  final SettlementStatementsGet  statementsGet;
  final ListSortPreference       sortPreference;

  /// O último pedido de CADA lista (filtro, página, critérios e ordem): a
  /// recarga pós-ação devolve o usuário exatamente onde estava. Títulos e
  /// baixas têm catálogos, critérios (D-BA8) e ordem INDEPENDENTES — trocar
  /// de aba preserva os dois; o Movimento (extrato) não pagina nem ordena.
  ListRequest _bills   = const ListRequest();
  ListRequest _settled = const ListRequest();
  List<ListSortOption> _billsSortOptions   = const [];
  List<ListSortOption> _settledSortOptions = const [];

  int     _stAccount = 0; // 0 = Caixa (default da aba Movimento)
  String? _stFrom;
  String? _stTo;

  /// UM contador para as três abas — vale o último pedido da TELA: a resposta
  /// de uma aba (ou de uma ordem anterior) não cobre o que foi pedido depois.
  int _turn = 0;

  /// Recarrega a aba que está na tela: é ela que uma baixa ou um estorno
  /// atualiza ao terminar, mesmo que o operador tenha trocado de aba no meio.
  late Future<void> Function(Emitter<SettlementState> emit) _reloadShown =
      _reloadBills;

  /// A leitura da ordem gravada de cada lista, uma por visita: toda carga da
  /// lista espera pela dela.
  Future<void>? _billsOpening;
  Future<void>? _settledOpening;

  Future<void> _openBillsWithSavedSort() => _billsOpening ??= sortPreference
      .sortOf(ListSortKeys.settlementsBills)
      .then((sort) =>
          _bills = _bills.withSort(sort).withPage(_bills.page));

  Future<void> _openSettledWithSavedSort() => _settledOpening ??= sortPreference
      .sortOf(ListSortKeys.settlementsSettled)
      .then((sort) =>
          _settled = _settled.withSort(sort).withPage(_settled.page));

  /// Seleção múltipla da aba Em aberto — vive no BLOC (não na página):
  /// sobrevive à navegação de página E à troca de filtro (o usuário pode
  /// marcar títulos em páginas diferentes para a MESMA baixa em lote).
  /// Guarda o título INTEIRO por chave (orderId-parcel): soma e dialog de
  /// baixa corretos mesmo com seleção fora da página visível. Limpam: as
  /// ações de baixa/estorno e o critério NOVO da pesquisa avançada (D-BA40);
  /// trocar a ORDEM não limpa — a lista é a mesma.
  final Map<String, SettlementBill> _selected = {};

  /// D-BA40: critério NOVO dos títulos (aplicar, remover chip, limpar — e o
  /// descarte do recusado, Q-BA16) muda a lista vista ⇒ ZERA a seleção do
  /// lote, como no lote da OS. Reaplicar os MESMOS critérios não zera.
  void _setBillsCriteria(SearchCriteriaValues next) {
    if (next.toQueryJson() == _bills.criteria.toQueryJson()) return;
    _bills = _bills.withCriteria(next);
    _selected.clear();
  }

  /// Última página carregada da carteira — permite re-emitir a lista nos
  /// toggles de seleção sem nova consulta.
  PagedResult<SettlementBill>? _billsLoaded;

  SettlementBillsState _billsState({bool loading = false}) =>
      SettlementBillsState(
        items: loading ? const [] : _billsLoaded?.items ?? const [],
        loading: loading,
        request: _bills,
        sortOptions: _billsSortOptions,
        total: loading ? null : _billsLoaded?.total,
        selected: List.unmodifiable(_selected.values),
      );

  SettlementSettledState _settledState({
    List<SettlementSettled> items = const [],
    bool loading = false,
    int? total,
  }) =>
      SettlementSettledState(
        items: items,
        loading: loading,
        request: _settled,
        sortOptions: _settledSortOptions,
        total: total,
      );

  Future<void> _reloadBills(Emitter<SettlementState> emit) async {
    _reloadShown = _reloadBills;
    final turn = ++_turn;
    // a tela já mostra a aba e o filtro pedidos enquanto a ordem gravada chega
    emit(_billsState(loading: true));
    await _openBillsWithSavedSort();
    if (isClosed || turn != _turn) return;
    final result = await billsGetlist('open', '', _bills);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado é descartado + aviso + recarga.
        final pruned = _bills.criteria.withoutRejected(failure);
        if (pruned != null) {
          final page = _bills.page;
          _setBillsCriteria(pruned);
          _bills = _bills.withPage(page);
          emit(SettlementActionFailure(searchCriterionRemoved(failure)));
          return _reloadBills(emit);
        }
        emit(SettlementActionFailure(failure));
        _billsLoaded = null;
        emit(_billsState());
      },
      (paged) async {
        // Página esvaziou (ex.: baixa total sumiu com os títulos) → recua
        // para a última página existente em vez de mostrar lista vazia.
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _bills = _bills.withPage(paged.pageCount);
          return _reloadBills(emit);
        }
        // A resposta é a fonte da verdade (clamp/config da API — D4/D5).
        _bills = _bills.withApplied(paged);
        _billsSortOptions = paged.sortOptions;
        _billsLoaded = paged;
        // Atualiza o objeto guardado dos selecionados que reapareceram na
        // página (saldo pode ter mudado no servidor) — a seleção em si é
        // preservada.
        for (final bill in paged.items) {
          if (_selected.containsKey(bill.key)) _selected[bill.key] = bill;
        }
        emit(_billsState());
      },
    );
  }

  Future<void> _reloadSettled(Emitter<SettlementState> emit) async {
    _reloadShown = _reloadSettled;
    final turn = ++_turn;
    emit(_settledState(loading: true));
    await _openSettledWithSavedSort();
    if (isClosed || turn != _turn) return;
    final result = await settledGetlist(_settled);
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        // Q-BA16 (a): critério recusado é descartado + aviso + recarga.
        final pruned = _settled.criteria.withoutRejected(failure);
        if (pruned != null) {
          _settled = _settled.withCriteria(pruned).withPage(_settled.page);
          emit(SettlementActionFailure(searchCriterionRemoved(failure)));
          return _reloadSettled(emit);
        }
        emit(SettlementActionFailure(failure));
        emit(_settledState());
      },
      (paged) async {
        // Recuo da página vazia (ex.: filtro novo com menos resultados).
        if (paged.items.isEmpty && paged.total > 0 && paged.page > 1) {
          _settled = _settled.withPage(paged.pageCount);
          return _reloadSettled(emit);
        }
        _settled = _settled.withApplied(paged);
        _settledSortOptions = paged.sortOptions;
        emit(_settledState(items: paged.items, total: paged.total));
      },
    );
  }

  Future<void> _reloadStatements(Emitter<SettlementState> emit) async {
    _reloadShown = _reloadStatements;
    final turn = ++_turn;
    emit(const SettlementStatementsState(loading: true));
    final result = await statementsGet(_stAccount, _stFrom, _stTo);
    if (turn != _turn) return;
    result.fold(
      (failure) {
        emit(SettlementActionFailure(failure));
        emit(const SettlementStatementsState());
      },
      (report) => emit(SettlementStatementsState(report: report)),
    );
  }

  Future<void> _onBillsRequested(
      SettlementBillsRequested event, Emitter<SettlementState> emit) async {
    // Critério novo ZERA a seleção (D-BA40); null mantém os correntes.
    if (event.criteria != null) _setBillsCriteria(event.criteria!);
    // Filtro/critério novo e troca de tamanho voltam à página 1 (default
    // do evento); só a navegação da barra manda outra página. Filtro
    // rápido e página NÃO tocam a seleção.
    _bills = ListRequest(
      filter: event.filter ?? _bills.filter,
      page: event.page,
      pageSize: event.pageSize ?? _bills.pageSize,
      criteria: _bills.criteria,
      sort: _bills.sort,
    );
    await _reloadBills(emit);
  }

  /// Trocar a ordem volta à página 1 e MANTÉM a seleção (a lista é a mesma).
  /// Gravar não segura a tela, e a falha é silenciosa (a ordem segue valendo
  /// nesta visita).
  Future<void> _onBillsSortRequested(
      SettlementBillsSortRequested event, Emitter<SettlementState> emit) async {
    _bills = _bills.withSort(event.sort);
    unawaited(
        sortPreference.saveSort(ListSortKeys.settlementsBills, event.sort));
    await _reloadBills(emit);
  }

  /// Marca/desmarca o título — re-emite a página corrente SEM consulta.
  void _onBillToggled(
      SettlementBillToggled event, Emitter<SettlementState> emit) {
    final key = event.bill.key;
    if (_selected.remove(key) == null) _selected[key] = event.bill;
    emit(_billsState());
  }

  Future<void> _onSettleRequested(
      SettlementSettleRequested event, Emitter<SettlementState> emit) async {
    // Ação de BAIXA: limpa a seleção (como o estorno e o critério novo).
    _selected.clear();
    _turn++;
    emit(_billsState(loading: true));
    final result = await settle(event.input);
    await result.fold(
      (failure) async {
        emit(SettlementActionFailure(failure));
        await _reloadShown(emit);
      },
      (batch) async {
        emit(SettlementActionSuccess('forms.settlement.settledDone',
            args: ['${batch.settledCode}']));
        await _reloadShown(emit);
      },
    );
  }

  Future<void> _onSettledRequested(
      SettlementSettledRequested event, Emitter<SettlementState> emit) async {
    _settled = ListRequest(
      filter: event.filter ?? _settled.filter,
      page: event.page,
      pageSize: event.pageSize ?? _settled.pageSize,
      criteria: event.criteria ?? _settled.criteria,
      sort: _settled.sort,
    );
    await _reloadSettled(emit);
  }

  Future<void> _onSettledSortRequested(
      SettlementSettledSortRequested event, Emitter<SettlementState> emit) async {
    _settled = _settled.withSort(event.sort);
    unawaited(
        sortPreference.saveSort(ListSortKeys.settlementsSettled, event.sort));
    await _reloadSettled(emit);
  }

  Future<void> _onReversalRequested(
      SettlementReversalRequested event,
      Emitter<SettlementState> emit) async {
    // Ação de ESTORNO: devolve título à carteira — limpa a seleção (os
    // saldos guardados poderiam ficar defasados).
    _selected.clear();
    _turn++;
    emit(_settledState(loading: true));
    final result = await reversal(
        event.orderId, event.parcel, event.event, event.reason);
    await result.fold(
      (failure) async {
        // 409 "baixa não vigente" chega aqui — a ponte o apresenta como
        // dialog de validação com a mensagem da API.
        emit(SettlementActionFailure(failure));
        await _reloadShown(emit);
      },
      (rev) async {
        emit(SettlementActionSuccess('forms.settlement.reversed',
            args: ['${rev.settledCode}']));
        await _reloadShown(emit);
      },
    );
  }

  Future<void> _onStatementsRequested(
      SettlementStatementsRequested event,
      Emitter<SettlementState> emit) async {
    _stAccount = event.bankAccountId ?? _stAccount;
    if (event.dtFrom != null) _stFrom = event.dtFrom!.isEmpty ? null : event.dtFrom;
    if (event.dtTo != null) _stTo = event.dtTo!.isEmpty ? null : event.dtTo;
    await _reloadStatements(emit);
  }
}
