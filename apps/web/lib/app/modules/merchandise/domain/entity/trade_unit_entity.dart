import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

/// Unidades de venda do produto — sub-rota "Unidades e GTIN" (vinculada B,
/// prompt_modulo_products.md §12/§12.1; D-PR15/D-PR16/D-PR19; PROD.E2.P3).
/// Espelho de setes-api `merchandise.interface.ts` (`TradeUnitRow`,
/// `TradeUnitsView`, `TradeUnitInput`, `TradeUnitsInput`, branch
/// merchandise): um NÍVEL = unidade × fator em unidades-base × GTIN; o
/// nível 1 é a base (fator 1, nasce com a ficha).

/// Nível vivo (GET /api/merchandise/:id/trade-units → `levels[]`).
class MerchandiseTradeUnit extends Equatable {
  const MerchandiseTradeUnit({
    required this.level,
    required this.measureId,
    this.measureAbbreviation,
    this.measureDescription,
    this.packageId,
    this.packageDescription,
    required this.factor,
    this.gtin,
  });

  final int     level;
  final int     measureId;

  /// Abreviação da medida — é o uCom/uTrib da NF-e.
  final String? measureAbbreviation;
  final String? measureDescription;
  final int?    packageId;
  final String? packageDescription;

  /// Quantas unidades-base o nível contém (decimal > 0; a base = 1).
  final double  factor;

  /// GTIN como digitado (A-PR3); null = sem GTIN (nunca "SEM GTIN").
  final String? gtin;

  bool get isBase => level == 1;

  factory MerchandiseTradeUnit.fromJson(Map<String, dynamic> json) =>
      MerchandiseTradeUnit(
        level:               jsonInt(json['level']) ?? 0,
        measureId:           jsonInt(json['measureId']) ?? 0,
        measureAbbreviation: json['measureAbbreviation'] as String?,
        measureDescription:  json['measureDescription'] as String?,
        packageId:           jsonInt(json['packageId']),
        packageDescription:  json['packageDescription'] as String?,
        factor:              jsonDouble(json['factor']) ?? 0,
        gtin:                json['gtin'] as String?,
      );

  @override
  List<Object?> get props => [
        level, measureId, measureAbbreviation, measureDescription, packageId,
        packageDescription, factor, gtin,
      ];
}

/// A grade viva + as designações do produto (D-PR16): [taxableTradeLevel]
/// null = a própria unidade vendida; [defaultSaleTradeLevel] null = a base.
class MerchandiseTradeUnits extends Equatable {
  const MerchandiseTradeUnits({
    this.levels = const [],
    this.taxableTradeLevel,
    this.defaultSaleTradeLevel,
  });

  final List<MerchandiseTradeUnit> levels;
  final int? taxableTradeLevel;
  final int? defaultSaleTradeLevel;

  factory MerchandiseTradeUnits.fromJson(Map<String, dynamic> json) =>
      MerchandiseTradeUnits(
        levels: (json['levels'] as List<dynamic>? ?? const [])
            .map((e) =>
                MerchandiseTradeUnit.fromJson(e as Map<String, dynamic>))
            .toList(),
        taxableTradeLevel:     jsonInt(json['taxableTradeLevel']),
        defaultSaleTradeLevel: jsonInt(json['defaultSaleTradeLevel']),
      );

  @override
  List<Object?> get props => [levels, taxableTradeLevel, defaultSaleTradeLevel];
}

/// Designação no PUT, em TRÊS estados (A-PR2 CONFIRMADA): [keep] = a chave
/// vai AUSENTE (a API mantém a gravada — a designação nunca muda em
/// silêncio); [set] com null = volta ao padrão; [set] com n = o nível n.
class TradeLevelDesignation extends Equatable {
  const TradeLevelDesignation.keep()
      : isKept = true,
        level = null;

  const TradeLevelDesignation.set(this.level) : isKept = false;

  final bool isKept;
  final int? level;

  @override
  List<Object?> get props => [isKept, level];
}

/// Nível no PUT: [level] null = nível NOVO (a API numera a partir do maior
/// já usado; a chave vai presente com null — `merchandise.dto.ts:44`).
class MerchandiseTradeUnitInput extends Equatable {
  const MerchandiseTradeUnitInput({
    this.level,
    required this.measureId,
    this.packageId,
    required this.factor,
    this.gtin,
  });

  final int?    level;
  final int     measureId;
  final int?    packageId;
  final double  factor;
  final String? gtin;

  Map<String, dynamic> toJson() {
    final g = gtin?.trim() ?? '';
    return {
      'level':     level,
      'measureId': measureId,
      'packageId': packageId,
      'factor':    factor,
      'gtin':      g.isEmpty ? null : g,
    };
  }

  @override
  List<Object?> get props => [level, measureId, packageId, factor, gtin];
}

/// Corpo do PUT /api/merchandise/:id/trade-units: a grade INTEIRA (nível
/// ausente = soft delete na API) + as designações em três estados.
class MerchandiseTradeUnitsInput extends Equatable {
  const MerchandiseTradeUnitsInput({
    required this.levels,
    this.taxable = const TradeLevelDesignation.keep(),
    this.defaultSale = const TradeLevelDesignation.keep(),
  });

  final List<MerchandiseTradeUnitInput> levels;
  final TradeLevelDesignation taxable;
  final TradeLevelDesignation defaultSale;

  Map<String, dynamic> toJson() => {
        'levels': levels.map((l) => l.toJson()).toList(),
        if (!taxable.isKept) 'taxableTradeLevel': taxable.level,
        if (!defaultSale.isKept) 'defaultSaleTradeLevel': defaultSale.level,
      };

  @override
  List<Object?> get props => [levels, taxable, defaultSale];
}
