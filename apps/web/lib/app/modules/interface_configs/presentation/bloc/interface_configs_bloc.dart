import 'dart:async';

import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../shared/interface_config/entity/interface_config_entity.dart';
import '../../../../shared/interface_vitrine/interface_vitrine_entity.dart';
import '../../../../shared/search/search_criterion.dart';
import '../../domain/usecase/interface_configs_getconfigs.dart';
import '../../domain/usecase/interface_configs_getvitrine.dart';
import '../../domain/usecase/interface_configs_savevalue.dart';

part 'interface_configs_event.dart';
part 'interface_configs_state.dart';

/// Orquestra o painel de configurações do sistema (Framework de
/// Configurações, decisões 7 e 9): vitrine de interfaces ↔ configs da
/// interface aberta; salvar um valor recarrega a lista (a API invalida o
/// cache da config resolvida). O atalho da engrenagem (decisão 11) entra
/// por [InterfaceConfigsOpenByKey] — painel já filtrado na interface.
class InterfaceConfigsBloc
    extends Bloc<InterfaceConfigsEvent, InterfaceConfigsState> {
  InterfaceConfigsBloc({
    required this.getVitrine,
    required this.getConfigs,
    required this.saveValue,
    required this.sortPreference,
  }) : super(const InterfaceConfigsVitrineState(loading: true)) {
    on<InterfaceConfigsVitrineRequested>(_onVitrineRequested);
    on<InterfaceConfigsSortRequested>(_onSortRequested);
    on<InterfaceConfigsInterfaceOpened>(_onInterfaceOpened);
    on<InterfaceConfigsOpenByKey>(_onOpenByKey);
    on<InterfaceConfigsBackToVitrine>((event, emit) => _reloadVitrine(emit));
    on<InterfaceConfigsValueSaveRequested>(_onValueSaveRequested);
  }

  final InterfaceConfigsGetvitrine getVitrine;
  final InterfaceConfigsGetconfigs getConfigs;
  final InterfaceConfigsSavevalue saveValue;
  final ListSortPreference sortPreference;

  /// O último pedido aplicado — recarga ao voltar da lista de configs devolve o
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
      .sortOf(ListSortKeys.interfaceConfigs)
      .then((sort) =>
          _request = _request.withSort(sort).withPage(_request.page));

  InterfaceConfigsVitrineState _listState({
    List<InterfaceVitrineEntity> items = const [],
    bool loading = false,
    int? total,
  }) =>
      InterfaceConfigsVitrineState(
        items: items,
        loading: loading,
        request: _request,
        sortOptions: _sortOptions,
        total: total,
      );

  Future<void> _onVitrineRequested(InterfaceConfigsVitrineRequested event,
      Emitter<InterfaceConfigsState> emit) async {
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
      InterfaceConfigsSortRequested event, Emitter<InterfaceConfigsState> emit) async {
    _request = _request.withSort(event.sort);
    unawaited(sortPreference.saveSort(ListSortKeys.interfaceConfigs, event.sort));
    await _reloadVitrine(emit);
  }

  Future<void> _reloadVitrine(Emitter<InterfaceConfigsState> emit) async {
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
          emit(InterfaceConfigsActionFailure(searchCriterionRemoved(failure)));
          return _reloadVitrine(emit);
        }
        emit(InterfaceConfigsActionFailure(failure));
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

  Future<void> _onInterfaceOpened(InterfaceConfigsInterfaceOpened event,
      Emitter<InterfaceConfigsState> emit) async {
    _turn++;
    await _reloadConfigs(event.iface, emit);
  }

  /// Atalho contextual (decisão 11): a engrenagem da tela de LISTA conhece a
  /// CHAVE do módulo — a vitrine resolve a interface e abre já filtrado.
  /// A resolução NÃO pagina (precisa enxergar o catálogo inteiro) —
  /// pageSize=100 explícito mantém o alcance, como nos lookups da Onda 2.
  Future<void> _onOpenByKey(InterfaceConfigsOpenByKey event,
      Emitter<InterfaceConfigsState> emit) async {
    // pedido PRÓPRIO: não leva a ordem do usuário nem muda o pedido da lista
    final turn = ++_turn;
    emit(_listState(loading: true));
    final result = await getVitrine(const ListRequest(pageSize: 100));
    if (turn != _turn) return;
    await result.fold(
      (failure) async {
        emit(InterfaceConfigsActionFailure(failure));
        emit(_listState());
      },
      (paged) async {
        InterfaceVitrineEntity? match;
        for (final item in paged.items) {
          if (item.i18nKey == event.moduleKey) {
            match = item;
            break;
          }
        }
        if (match != null && match.acquired) {
          await _reloadConfigs(match, emit);
        } else {
          // Sem correspondência: mostra a vitrine na paginação padrão.
          await _reloadVitrine(emit);
        }
      },
    );
  }

  Future<void> _reloadConfigs(InterfaceVitrineEntity iface,
      Emitter<InterfaceConfigsState> emit) async {
    emit(InterfaceConfigsConfigsState(iface: iface, loading: true));
    final result = await getConfigs(iface.id);
    result.fold(
      (failure) {
        emit(InterfaceConfigsActionFailure(failure));
        emit(_listState());
      },
      (configs) =>
          emit(InterfaceConfigsConfigsState(iface: iface, configs: configs)),
    );
  }

  Future<void> _onValueSaveRequested(InterfaceConfigsValueSaveRequested event,
      Emitter<InterfaceConfigsState> emit) async {
    final current = state;
    if (current is! InterfaceConfigsConfigsState) return;

    emit(InterfaceConfigsConfigsState(
        iface: current.iface, configs: current.configs, saving: true));
    final result = await saveValue(
      interfaceId: current.iface.id,
      name: event.name,
      content: event.content,
      asUser: event.asUser,
    );
    await result.fold(
      (failure) async {
        emit(InterfaceConfigsActionFailure(failure));
        emit(InterfaceConfigsConfigsState(
            iface: current.iface, configs: current.configs));
      },
      (_) async {
        emit(const InterfaceConfigsActionSuccess('forms.interfaceConfigs.saved'));
        await _reloadConfigs(current.iface, emit);
      },
    );
  }
}
