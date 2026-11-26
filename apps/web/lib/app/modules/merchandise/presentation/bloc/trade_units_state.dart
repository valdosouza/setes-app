part of 'trade_units_bloc.dart';

sealed class TradeUnitsState extends Equatable {
  const TradeUnitsState();

  @override
  List<Object?> get props => [];
}

class TradeUnitsLoading extends TradeUnitsState {
  const TradeUnitsLoading();
}

/// Ficha ou grade não carregou (404, rede…): a página mostra e volta.
class TradeUnitsLoadFailed extends TradeUnitsState {
  const TradeUnitsLoadFailed(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

/// Cabeçalho + grade gravada. [version] muda a cada leitura da API — a
/// página remonta as linhas só quando ela muda (falha de gravação preserva
/// o que foi digitado).
class TradeUnitsReady extends TradeUnitsState {
  const TradeUnitsReady({
    required this.header,
    required this.units,
    required this.version,
    this.saving = false,
  });

  final MerchandiseFull header;
  final MerchandiseTradeUnits units;
  final int version;
  final bool saving;

  @override
  List<Object?> get props => [header, units, version, saving];
}

/// Desfechos de um só uso (listener): a grade continua montada.
class TradeUnitsActionFailure extends TradeUnitsState {
  const TradeUnitsActionFailure(this.failure);
  final Failure failure;

  @override
  List<Object?> get props => [failure];
}

class TradeUnitsActionSuccess extends TradeUnitsState {
  const TradeUnitsActionSuccess();
}
