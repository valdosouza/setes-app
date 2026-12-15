import 'package:core/core.dart';
import 'package:equatable/equatable.dart';

/// Entidades do módulo merchandise — Cadastro de Produtos (MERCADORIA),
/// onda 1 (prompt_modulo_products.md §10.1/§16.4; PROD.E2.P2). Mercadoria =
/// tb_product com kind P (acabado) ou M (matéria-prima — D-PR4) + a
/// especialização fiscal tb_merchandise + a unidade-base (nível 1 de
/// tb_merchandise_trade_unit — D-PR15). Espelho do contrato de
/// setes-api `src/modules/merchandise/merchandise.interface.ts` (branch
/// merchandise): este módulo nunca enxerga serviço (kind 'S').

/// Linha da PESQUISA (GET /api/merchandise) — categoria e marca via JOIN.
class MerchandiseListItem extends Equatable {
  const MerchandiseListItem({
    required this.id,
    this.identifier = '',
    required this.description,
    this.kind = 'P',
    this.categoryId = 0,
    this.categoryDescription,
    this.brandId = 0,
    this.brandDescription,
    this.ncm,
    this.active = 'S',
  });

  final int     id;
  final String  identifier;
  final String  description;

  /// 'P' acabado · 'M' matéria-prima (D-PR4).
  final String  kind;
  final int     categoryId;
  final String? categoryDescription;
  final int     brandId;
  final String? brandDescription;
  final String? ncm;

  /// 'S' / 'N'.
  final String  active;

  factory MerchandiseListItem.fromJson(Map<String, dynamic> json) =>
      MerchandiseListItem(
        id:                  jsonInt(json['id']) ?? 0,
        identifier:          json['identifier'] as String? ?? '',
        description:         json['description'] as String? ?? '',
        kind:                json['kind'] as String? ?? 'P',
        categoryId:          jsonInt(json['categoryId']) ?? 0,
        categoryDescription: json['categoryDescription'] as String?,
        brandId:             jsonInt(json['brandId']) ?? 0,
        brandDescription:    json['brandDescription'] as String?,
        ncm:                 json['ncm'] as String?,
        active:              json['active'] as String? ?? 'S',
      );

  @override
  List<Object?> get props => [
        id, identifier, description, kind, categoryId, categoryDescription,
        brandId, brandDescription, ncm, active,
      ];
}

/// Unidade-base (nível 1, fator 1 — D-PR15) exibida e editada na aba
/// Principal. A ficha de um produto que nasceu fora da web (sync/legado)
/// chega SEM ela (`baseUnit: null`).
class MerchandiseBaseUnit extends Equatable {
  const MerchandiseBaseUnit({
    required this.measureId,
    this.measureAbbreviation,
    this.measureDescription,
    this.packageId,
    this.packageDescription,
    this.gtin,
  });

  final int     measureId;
  final String? measureAbbreviation;
  final String? measureDescription;
  final int?    packageId;
  final String? packageDescription;
  final String? gtin;

  /// Rótulo da unidade na tela: "UN — Unidade" (a abreviação é o uCom).
  String get measureDisplay => _pair(measureAbbreviation, measureDescription);

  factory MerchandiseBaseUnit.fromJson(Map<String, dynamic> json) =>
      MerchandiseBaseUnit(
        measureId:           jsonInt(json['measureId']) ?? 0,
        measureAbbreviation: json['measureAbbreviation'] as String?,
        measureDescription:  json['measureDescription'] as String?,
        packageId:           jsonInt(json['packageId']),
        packageDescription:  json['packageDescription'] as String?,
        gtin:                json['gtin'] as String?,
      );

  @override
  List<Object?> get props => [
        measureId, measureAbbreviation, measureDescription, packageId,
        packageDescription, gtin,
      ];
}

/// Linha da GRADE de preços (aba Preços): uma por tabela de preço viva;
/// [priceTag] null = sem preço nessa tabela; [aliqKickback] = % de comissão
/// do produto nesta tabela (D-PR9) — null = a do vendedor.
class MerchandisePrice extends Equatable {
  const MerchandisePrice({
    required this.priceListId,
    this.priceListDescription,
    this.priceTag,
    this.aliqKickback,
  });

  final int     priceListId;
  final String? priceListDescription;
  final double? priceTag;
  final double? aliqKickback;

  factory MerchandisePrice.fromJson(Map<String, dynamic> json) =>
      MerchandisePrice(
        priceListId:          jsonInt(json['priceListId']) ?? 0,
        priceListDescription: json['priceListDescription'] as String?,
        priceTag:             jsonDouble(json['priceTag']),
        aliqKickback:         jsonDouble(json['aliqKickback']),
      );

  /// Grade do produto NOVO: linha a partir da tabela de preço viva
  /// (GET /api/merchandise/price-lists → {id, description}), sem valor.
  factory MerchandisePrice.fromPriceListJson(Map<String, dynamic> json) =>
      MerchandisePrice(
        priceListId:          jsonInt(json['id']) ?? 0,
        priceListDescription: json['description'] as String?,
      );

  @override
  List<Object?> get props =>
      [priceListId, priceListDescription, priceTag, aliqKickback];
}

/// Mercadoria COMPLETA (GET /api/merchandise/:id).
class MerchandiseFull extends MerchandiseListItem {
  const MerchandiseFull({
    required super.id,
    super.identifier,
    required super.description,
    super.kind,
    super.categoryId,
    super.categoryDescription,
    super.brandId,
    super.brandDescription,
    super.ncm,
    super.active,
    this.financialPlansId,
    this.financialPlansDescription,
    this.note,
    this.cest,
    this.origin = '0',
    this.purpose = '1',
    this.st = false,
    this.baseUnit,
    this.taxableTradeLevel,
    this.defaultSaleTradeLevel,
    this.prices = const [],
  });

  final int?    financialPlansId;
  final String? financialPlansDescription;
  final String? note;
  final String? cest;

  /// Origem da mercadoria — tabela A do CST, '0'…'8' (RF-NFE-09).
  final String  origin;

  /// Finalidade '0'…'7' — presunção do cadastro (sem regra fiscal com ID).
  final String  purpose;

  /// DERIVADO da presença do CEST pela API (R5-Q5) — só exibição; a tela
  /// diz "Passível de ST (CEST informado)" (RF-NFE-08).
  final bool    st;

  /// null = produto sem nível base (veio do legado/sync).
  final MerchandiseBaseUnit? baseUnit;

  /// Designações (D-PR16) — só leitura aqui; a sub-rota "Unidades e GTIN"
  /// (PROD.E2.P3) as edita.
  final int? taxableTradeLevel;
  final int? defaultSaleTradeLevel;
  final List<MerchandisePrice> prices;

  factory MerchandiseFull.fromJson(Map<String, dynamic> json) {
    final base = json['baseUnit'];
    return MerchandiseFull(
      id:                        jsonInt(json['id']) ?? 0,
      identifier:                json['identifier'] as String? ?? '',
      description:               json['description'] as String? ?? '',
      kind:                      json['kind'] as String? ?? 'P',
      categoryId:                jsonInt(json['categoryId']) ?? 0,
      categoryDescription:       json['categoryDescription'] as String?,
      brandId:                   jsonInt(json['brandId']) ?? 0,
      brandDescription:          json['brandDescription'] as String?,
      ncm:                       json['ncm'] as String?,
      active:                    json['active'] as String? ?? 'S',
      financialPlansId:          jsonInt(json['financialPlansId']),
      financialPlansDescription: json['financialPlansDescription'] as String?,
      note:                      json['note'] as String?,
      cest:                      json['cest'] as String?,
      origin:                    '${json['origin'] ?? '0'}',
      purpose:                   '${json['purpose'] ?? '1'}',
      st:                        json['st'] == true,
      baseUnit: base is Map<String, dynamic>
          ? MerchandiseBaseUnit.fromJson(base)
          : null,
      taxableTradeLevel:         jsonInt(json['taxableTradeLevel']),
      defaultSaleTradeLevel:     jsonInt(json['defaultSaleTradeLevel']),
      prices: (json['prices'] as List<dynamic>? ?? const [])
          .map((e) => MerchandisePrice.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  List<Object?> get props => [
        ...super.props, financialPlansId, financialPlansDescription, note,
        cest, origin, purpose, st, baseUnit, taxableTradeLevel,
        defaultSaleTradeLevel, prices,
      ];
}

/// Unidade-base no PAYLOAD: { measureId, packageId?, gtin? }.
class MerchandiseBaseUnitInput extends Equatable {
  const MerchandiseBaseUnitInput({
    required this.measureId,
    this.packageId,
    this.gtin,
  });

  final int     measureId;
  final int?    packageId;

  /// Só dígitos (cerca D-CJ12: a API não tira separador); null = sem GTIN.
  final String? gtin;

  Map<String, dynamic> toJson() => {
        'measureId': measureId,
        'packageId': packageId,
        'gtin':      gtin,
      };

  @override
  List<Object?> get props => [measureId, packageId, gtin];
}

/// Linha da grade no PAYLOAD: [priceTag] null = remover o preço da tabela;
/// a tela envia TODAS as linhas da grade; [aliqKickback] null = comissão do
/// vendedor (D-PR9).
class MerchandisePriceInput extends Equatable {
  const MerchandisePriceInput({
    required this.priceListId,
    this.priceTag,
    this.aliqKickback,
  });

  final int     priceListId;
  final double? priceTag;
  final double? aliqKickback;

  Map<String, dynamic> toJson() => {
        'priceListId':  priceListId,
        'priceTag':     priceTag,
        'aliqKickback': aliqKickback,
      };

  @override
  List<Object?> get props => [priceListId, priceTag, aliqKickback];
}

/// Body do POST/PUT — mesmo shape do `merchandiseDto` da API (Zod):
/// identifier ≤ 50 (em branco → null: a API usa o id), description 1..100,
/// kind P/M, categoryId e brandId obrigatórios, NCM 8 / CEST 7 só dígitos ou
/// null, origin '0'…'8', purpose '0'…'7', baseUnit obrigatória, prices[].
class MerchandiseInput extends Equatable {
  const MerchandiseInput({
    this.identifier,
    required this.description,
    this.kind = 'P',
    required this.categoryId,
    this.financialPlansId,
    required this.brandId,
    this.active = 'S',
    this.note,
    this.ncm,
    this.cest,
    this.origin = '0',
    this.purpose = '1',
    required this.baseUnit,
    this.prices = const [],
  });

  final String? identifier;
  final String  description;
  final String  kind;
  final int     categoryId;
  final int?    financialPlansId;
  final int     brandId;
  final String  active;
  final String? note;
  final String? ncm;
  final String? cest;
  final String  origin;
  final String  purpose;
  final MerchandiseBaseUnitInput baseUnit;
  final List<MerchandisePriceInput> prices;

  static String? _blankToNull(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Map<String, dynamic> toJson() => {
        'identifier':       _blankToNull(identifier),
        'description':      description,
        'kind':             kind,
        'categoryId':       categoryId,
        'financialPlansId': financialPlansId,
        'brandId':          brandId,
        'active':           active,
        'note':             _blankToNull(note),
        'ncm':              _blankToNull(ncm),
        'cest':             _blankToNull(cest),
        'origin':           origin,
        'purpose':          purpose,
        'baseUnit':         baseUnit.toJson(),
        'prices':           prices.map((p) => p.toJson()).toList(),
      };

  @override
  List<Object?> get props => [
        identifier, description, kind, categoryId, financialPlansId, brandId,
        active, note, ncm, cest, origin, purpose, baseUnit, prices,
      ];
}

/// Item das listas de apoio do form (GET /api/merchandise/{categories,
/// financial-plans,brands,measures,packages} → {id, description,
/// abbreviation?}). Os itens "criados na hora" (POST → {id, reused}) são
/// montados com o id da API e o texto mandado.
class MerchandiseLookup extends Equatable {
  const MerchandiseLookup({
    required this.id,
    this.description,
    this.abbreviation,
  });

  final int     id;
  final String? description;
  final String? abbreviation;

  /// Rótulo de categoria, plano e marca: a descrição (é por ela que a lista
  /// de apoio decide se o texto digitado já existe — "criar na hora").
  String get display => description ?? '';

  /// Rótulo de medida e embalagem: "UN — Unidade" (a abreviação da medida
  /// é o uCom/uTrib da NF-e); sem abreviação, a descrição.
  String get displayWithAbbreviation => _pair(abbreviation, description);

  factory MerchandiseLookup.fromJson(Map<String, dynamic> json) =>
      MerchandiseLookup(
        id:           jsonInt(json['id']) ?? 0,
        description:  json['description'] as String?,
        abbreviation: json['abbreviation'] as String?,
      );

  @override
  List<Object?> get props => [id, description, abbreviation];
}

/// Contagens dos cartões do painel de vínculos da ficha (D-PR25 §10.5 item 4;
/// PROD.E2.P4): `GET /api/merchandise/:id/links` — cada dono conta o seu na
/// API (`merchandise.interface.ts` `MerchandiseLinks`); o app nunca chama o
/// módulo vizinho.
class MerchandiseLinks extends Equatable {
  const MerchandiseLinks({required this.tradeUnits, required this.taxRules});

  /// Níveis vivos da grade "Unidades e GTIN" (a base conta).
  final int tradeUnits;

  /// Regras de tributação vivas com o produto no seletor.
  final int taxRules;

  factory MerchandiseLinks.fromJson(Map<String, dynamic> json) =>
      MerchandiseLinks(
        tradeUnits: jsonInt(json['tradeUnits']) ?? 0,
        taxRules:   jsonInt(json['taxRules']) ?? 0,
      );

  @override
  List<Object?> get props => [tradeUnits, taxRules];
}

/// "UN — Unidade" / só um dos dois / ''.
String _pair(String? first, String? second) {
  final a = first?.trim() ?? '';
  final b = second?.trim() ?? '';
  if (a.isEmpty) return b;
  if (b.isEmpty) return a;
  return '$a — $b';
}
