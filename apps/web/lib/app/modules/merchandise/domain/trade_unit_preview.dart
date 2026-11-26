/// PRÉVIA FISCAL da sub-rota "Unidades e GTIN" (prompt_modulo_products.md
/// §12.1; PROD.E2.P3) — peça pura, só exibição: o cadastro nunca calcula
/// nem congela nada para a nota (F1); quem decide é a NE-4 na emissão.
///
/// Por nível VENDIDO: uCom = abreviação da unidade, cEAN = GTIN ou o literal
/// "SEM GTIN" (só na tela — nunca vai no payload); do nível TRIBUTÁVEL
/// (a designação; vazia = o próprio vendido — D-PR16) saem uTrib e cEANTrib;
/// qTrib por 1 qCom = fator(vendido) ÷ fator(tributável) — leitura da casa
/// (RF-NFE-11, grau L).
///
/// Avisos SEM bloquear (decisão do Valdo, 2026-11-20): (a) um dos dois GTIN
/// existe e o outro não — a nota toma 885/886; (b) há nível com GTIN e a
/// tributável não é a MENOR unidade com GTIN — pela norma o cEANTrib é o
/// GTIN contido (I12; 893 no GTIN-14 789/790). RF-NFE-10/11/12.
library;

const String noGtinLiteral = 'SEM GTIN';

/// Linha da grade como a prévia a enxerga ([level] null = linha nova).
class TradeUnitPreviewLevel {
  const TradeUnitPreviewLevel({
    this.level,
    required this.abbreviation,
    required this.factor,
    this.gtin,
  });

  final int?    level;
  final String  abbreviation;
  final double? factor;
  final String? gtin;

  bool get hasGtin => (gtin?.trim() ?? '').isNotEmpty;
}

/// Como sairia na NF-e vendendo o nível [soldIndex] da grade.
class TradeUnitPreviewLine {
  const TradeUnitPreviewLine({
    required this.soldIndex,
    required this.taxableIndex,
    required this.uCom,
    required this.cEan,
    required this.uTrib,
    required this.cEanTrib,
    required this.qTribPerUnit,
    required this.gtinPairMismatch,
    required this.taxableNotSmallestGtin,
  });

  final int     soldIndex;
  final int     taxableIndex;
  final String  uCom;
  final String  cEan;
  final String  uTrib;
  final String  cEanTrib;

  /// qTrib quando qCom = 1; null com fator vazio/zero.
  final double? qTribPerUnit;

  /// Aviso (a): 885/886.
  final bool    gtinPairMismatch;

  /// Aviso (b): I12/893.
  final bool    taxableNotSmallestGtin;

  bool get hasWarning => gtinPairMismatch || taxableNotSmallestGtin;
}

/// Uma linha de prévia por nível da grade. [taxableLevel] = a designação
/// tributável (null, ou nível que não está na grade = o próprio vendido).
List<TradeUnitPreviewLine> tradeUnitPreview(
    List<TradeUnitPreviewLevel> levels, int? taxableLevel) {
  final designated = taxableLevel == null
      ? -1
      : levels.indexWhere((l) => l.level != null && l.level == taxableLevel);

  // menor unidade identificada por GTIN (o "GTIN contido")
  var smallestGtin = -1;
  for (var i = 0; i < levels.length; i++) {
    final f = levels[i].factor;
    if (!levels[i].hasGtin || f == null || f <= 0) continue;
    if (smallestGtin < 0 || f < levels[smallestGtin].factor!) smallestGtin = i;
  }

  return [
    for (var i = 0; i < levels.length; i++)
      _line(levels, i, designated < 0 ? i : designated, smallestGtin),
  ];
}

TradeUnitPreviewLine _line(
    List<TradeUnitPreviewLevel> levels, int sold, int taxable, int smallest) {
  final s = levels[sold];
  final t = levels[taxable];
  final sf = s.factor;
  final tf = t.factor;
  return TradeUnitPreviewLine(
    soldIndex:    sold,
    taxableIndex: taxable,
    uCom:         s.abbreviation,
    cEan:         s.hasGtin ? s.gtin!.trim() : noGtinLiteral,
    uTrib:        t.abbreviation,
    cEanTrib:     t.hasGtin ? t.gtin!.trim() : noGtinLiteral,
    qTribPerUnit: (sf == null || tf == null || sf <= 0 || tf <= 0)
        ? null
        : sf / tf,
    gtinPairMismatch:       s.hasGtin != t.hasGtin,
    taxableNotSmallestGtin: smallest >= 0 && taxable != smallest,
  );
}
