part of 'trade_units_bloc.dart';

sealed class TradeUnitsEvent extends Equatable {
  const TradeUnitsEvent();

  @override
  List<Object?> get props => [];
}

/// Abre a sub-rota do produto [merchandiseId].
class TradeUnitsRequested extends TradeUnitsEvent {
  const TradeUnitsRequested(this.merchandiseId);
  final int merchandiseId;

  @override
  List<Object?> get props => [merchandiseId];
}

/// Grava a grade inteira + as designações (um PUT).
class TradeUnitsSaveRequested extends TradeUnitsEvent {
  const TradeUnitsSaveRequested(this.input);
  final MerchandiseTradeUnitsInput input;

  @override
  List<Object?> get props => [input];
}
