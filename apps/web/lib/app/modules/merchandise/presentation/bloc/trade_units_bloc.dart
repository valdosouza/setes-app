import 'package:core/core.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entity/merchandise_entity.dart';
import '../../domain/entity/trade_unit_entity.dart';
import '../../domain/usecase/merchandise_get.dart';
import '../../domain/usecase/merchandise_trade_units_get.dart';
import '../../domain/usecase/merchandise_trade_units_put.dart';

part 'trade_units_event.dart';
part 'trade_units_state.dart';

/// Orquestra a sub-rota "Unidades e GTIN" (vinculada B — §12.1;
/// PROD.E2.P3): carrega o cabeçalho (a ficha: código + descrição) e a
/// grade; salva a grade INTEIRA + as designações num PUT só e RELÊ a grade
/// (o PUT devolve só `{ ok }`, e a numeração dos níveis novos vem do maior
/// nível já usado — inclusive excluídos que o GET não traz). Designação só
/// de nível GRAVADO (decisão do Valdo, 2026-11-20): nunca um 2º PUT.
class TradeUnitsBloc extends Bloc<TradeUnitsEvent, TradeUnitsState> {
  TradeUnitsBloc({
    required this.getMerchandise,
    required this.getTradeUnits,
    required this.putTradeUnits,
  }) : super(const TradeUnitsLoading()) {
    on<TradeUnitsRequested>(_onRequested);
    on<TradeUnitsSaveRequested>(_onSaveRequested);
  }

  final MerchandiseGet getMerchandise;
  final MerchandiseTradeUnitsGet getTradeUnits;
  final MerchandiseTradeUnitsPut putTradeUnits;

  int _id = 0;
  MerchandiseFull? _header;
  MerchandiseTradeUnits _units = const MerchandiseTradeUnits();
  int _version = 0;

  Future<void> _onRequested(
      TradeUnitsRequested event, Emitter<TradeUnitsState> emit) async {
    _id = event.merchandiseId;
    emit(const TradeUnitsLoading());
    final header = await getMerchandise(_id);
    final failed = header.fold<Failure?>((f) => f, (h) {
      _header = h;
      return null;
    });
    if (failed != null) {
      emit(TradeUnitsLoadFailed(failed));
      return;
    }
    await _reload(emit);
  }

  Future<bool> _reload(Emitter<TradeUnitsState> emit) async {
    final result = await getTradeUnits(_id);
    return result.fold(
      (failure) {
        emit(TradeUnitsLoadFailed(failure));
        return false;
      },
      (units) {
        _units = units;
        _version++;
        emit(_ready());
        return true;
      },
    );
  }

  TradeUnitsReady _ready({bool saving = false}) => TradeUnitsReady(
        header: _header!,
        units: _units,
        version: _version,
        saving: saving,
      );

  Future<void> _onSaveRequested(
      TradeUnitsSaveRequested event, Emitter<TradeUnitsState> emit) async {
    emit(_ready(saving: true));
    final result = await putTradeUnits(_id, event.input);
    final failure = result.fold<Failure?>((f) => f, (_) => null);
    if (failure != null) {
      emit(TradeUnitsActionFailure(failure));
      emit(_ready()); // a grade digitada continua na tela
      return;
    }
    emit(const TradeUnitsActionSuccess());
    await _reload(emit);
  }
}
