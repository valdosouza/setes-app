/// Números digitados no padrão pt-BR ("1.234,56") — peça pura do módulo
/// merchandise (preço e comissão da ficha, fator da sub-rota "Unidades e
/// GTIN"; PROD.E2.P2/P3).
library;

/// "1.234,56" → 1234.56; vazio ou ilegível → null (o ponto é milhar).
double? parseDecimalPtBr(String text) {
  final t = text.trim();
  if (t.isEmpty) return null;
  return double.tryParse(t.replaceAll('.', '').replaceAll(',', '.'));
}

/// Casas decimais DIGITADAS (depois da vírgula) — o DTO da API recusa o que
/// passa da escala da coluna em vez de arredondar (`decimalField`).
int decimalPlacesPtBr(String text) {
  final t = text.trim();
  final comma = t.indexOf(',');
  return comma < 0 ? 0 : t.length - comma - 1;
}

/// double → texto pt-BR com até [maxPlaces] casas, sem zeros à direita
/// (12 → "12"; 1.5 → "1,5"; 0.000001 → "0,000001").
String formatDecimalPtBr(double value, {int maxPlaces = 6}) {
  var s = value.toStringAsFixed(maxPlaces);
  if (s.contains('.')) {
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }
  return s.replaceAll('.', ',');
}
