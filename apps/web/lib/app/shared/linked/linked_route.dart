import 'dart:convert';

import 'linked_routes.dart';

/// TELAS VINCULADAS (D-PR25 — `prompt_modulo_products.md` §10.5;
/// `ARQUITETURA_MODULOS.md`, seção "Telas vinculadas"): as regras puras do
/// contrato `criteria` + `returnTo` e do deep link `?id=N`, sem Modular.

/// Teto do `returnTo` (escolha da ficha PROD.E2.P1 — rota interna é curta).
const int linkedReturnToMaxLength = 512;

/// Tetos do `criteria`: os MESMOS da API (`setes-api`
/// `src/shared/list/search-criteria.ts`, `MAX_CRITERIA_LENGTH`/`MAX_CRITERIA_KEYS`,
/// D-BA1) — fora deles o destino abre sem filtro em vez de tomar 400.
const int linkedCriteriaMaxLength = 2000;
const int linkedCriteriaMaxKeys = 20;

final RegExp _deepLinkId = RegExp(r'^[1-9][0-9]{0,14}$');
final RegExp _encodedSeparator = RegExp('%(2e|2f|5c)', caseSensitive: false);
final RegExp _control = RegExp(r'[\x00-\x1F\x7F]');

/// Devolve [raw] só se for rota INTERNA da casa (`/home/…`); qualquer outra
/// coisa (outro host, esquema, `//`, `..`, `\`, ponto/barra codificados no
/// caminho, controle, texto longo) → null. A query é aceita
/// (`/home/merchandise/?id=5`) — nela `%2F` é valor legítimo.
String? safeReturnTo(String? raw) {
  if (raw == null || raw.isEmpty || raw.length > linkedReturnToMaxLength) {
    return null;
  }
  if (raw.contains(r'\') || _control.hasMatch(raw)) return null;
  final cut = raw.indexOf(RegExp('[?#]'));
  final rawPath = cut < 0 ? raw : raw.substring(0, cut);
  if (!rawPath.startsWith('/home/') || rawPath.startsWith('//')) return null;
  if (_encodedSeparator.hasMatch(rawPath)) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  if (uri.pathSegments.any((s) => s == '.' || s == '..')) return null;
  if (rawPath.split('/').any((s) => s == '.' || s == '..')) return null;
  return raw;
}

/// Deep link da ficha (`/home/<m>/?id=N`, resolve também o F5): o `id` só
/// vale como inteiro positivo em decimal de até 15 dígitos — abaixo de 2^53,
/// o inteiro exato no Flutter web (o `int` é double do JS).
int? deepLinkId(Map<String, String> query) {
  final raw = query['id'];
  if (raw == null || !_deepLinkId.hasMatch(raw)) return null;
  return int.parse(raw);
}

/// Mesma limpeza do `SearchCriteriaValues.from`: tira o vazio (texto em
/// branco, faixa sem pontas, lista vazia, null) e apara o texto.
Map<String, Object?> _clean(Map<String, Object?> raw) {
  final out = <String, Object?>{};
  raw.forEach((key, value) {
    final keep = switch (value) {
      null => false,
      String s => s.trim().isNotEmpty,
      List<dynamic> l => l.isNotEmpty,
      Map<dynamic, dynamic> m => m.values.any((v) => v != null),
      _ => true,
    };
    if (keep) out[key] = value is String ? value.trim() : value;
  });
  return out;
}

/// URL da interface de destino da tela vinculada tipo C: a rota do módulo
/// (pela [routes], padrão o registro [LinkedRoutes]) + `criteria=<json>` no
/// vocabulário da Pesquisa Avançada do destino + `returnTo` (só se
/// [safeReturnTo] aceitar). Interface sem rota → null.
String? linkedInterfaceUrl(
  String i18nKey, {
  Map<String, Object?> criteria = const {},
  String? returnTo,
  Map<String, String>? routes,
}) {
  final route = (routes ?? LinkedRoutes.routes)[i18nKey];
  if (route == null) return null;
  final params = <String>[];
  final cleaned = _clean(criteria);
  if (cleaned.isNotEmpty) {
    params.add('criteria=${Uri.encodeComponent(jsonEncode(cleaned))}');
  }
  final back = safeReturnTo(returnTo);
  if (back != null) params.add('returnTo=${Uri.encodeComponent(back)}');
  return params.isEmpty ? route : '$route?${params.join('&')}';
}

/// O que a tela de destino recebe da origem: o critério inicial (cru, já
/// limpo — o destino converte em chip pela própria lista de critérios) e a
/// rota de volta.
class LinkedEntry {
  const LinkedEntry({this.criteria = const {}, this.returnTo});

  static const empty = LinkedEntry();

  final Map<String, Object?> criteria;
  final String? returnTo;

  bool get isEmpty => criteria.isEmpty && returnTo == null;
}

/// Lado do DESTINO: lê `criteria` e `returnTo` da query
/// (`Modular.args.queryParams`). `criteria` que não é objeto JSON, passa de
/// [linkedCriteriaMaxLength] caracteres ou de [linkedCriteriaMaxKeys] chaves
/// chega VAZIO (nunca exceção); `returnTo` passa pelo [safeReturnTo].
LinkedEntry readLinkedEntry(Map<String, String> query) {
  var criteria = const <String, Object?>{};
  final raw = query['criteria'];
  if (raw != null && raw.length <= linkedCriteriaMaxLength) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic> &&
          decoded.length <= linkedCriteriaMaxKeys) {
        criteria = _clean(decoded);
      }
    } on FormatException {
      // texto que não é JSON: abre sem filtro
    }
  }
  return LinkedEntry(criteria: criteria, returnTo: safeReturnTo(query['returnTo']));
}
