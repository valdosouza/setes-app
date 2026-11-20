import 'package:core/core.dart';

import '../../domain/entity/merchandise_entity.dart';

/// Listas de apoio do form de Produtos — endpoints do PRÓPRIO módulo
/// (/api/merchandise/*), o que a page pode consumir direto (padrão
/// ServiceLookupDatasource). Marca, medida e embalagem também se CRIAM na
/// hora (D-PR5/D-PR28): o POST devolve só { id, reused }, e o item volta
/// montado com esse id e o texto mandado (com `reused` a central já tinha a
/// mesma descrição — a tela mostra o que o usuário digitou). A cerca do
/// privilégio CATALOGAR é da API (403 PRIVILEGE_REQUIRED → a página leva à
/// ponte de feedback) e do PROD.E2.P5.
abstract class MerchandiseLookupDatasource {
  Future<List<MerchandiseLookup>> categories(String filter);
  Future<List<MerchandiseLookup>> financialPlans(String filter);
  Future<List<MerchandiseLookup>> brands(String filter);
  Future<List<MerchandiseLookup>> measures(String filter);
  Future<List<MerchandiseLookup>> packages(String filter);

  /// POST /api/merchandise/brands { description }.
  Future<MerchandiseLookup> createBrand(String description);

  /// POST /api/merchandise/measures { description, abbreviation (1–5) }.
  Future<MerchandiseLookup> createMeasure(
      String description, String abbreviation);

  /// POST /api/merchandise/packages { description, abbreviation (≤ 3) | null }.
  Future<MerchandiseLookup> createPackage(
      String description, String? abbreviation);
}

class MerchandiseLookupDatasourceImpl implements MerchandiseLookupDatasource {
  const MerchandiseLookupDatasourceImpl({required this.client});

  final ApiClient client;

  Future<List<MerchandiseLookup>> _lookup(String path, String filter) async {
    final query =
        filter.isNotEmpty ? '?filter=${Uri.encodeComponent(filter)}' : '';
    final json = await client.get('/api/merchandise/$path$query');
    final data = json['data'] as List<dynamic>? ?? [];
    return data
        .map((e) => MerchandiseLookup.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<MerchandiseLookup> _create(
      String path, String description, String? abbreviation,
      {bool sendAbbreviation = true}) async {
    final json = await client.post('/api/merchandise/$path', {
      'description': description,
      if (sendAbbreviation) 'abbreviation': abbreviation,
    });
    final data = json['data'] as Map<String, dynamic>? ?? const {};
    return MerchandiseLookup(
      id: jsonInt(data['id']) ?? 0,
      description: description,
      abbreviation: abbreviation,
    );
  }

  @override
  Future<List<MerchandiseLookup>> categories(String filter) =>
      _lookup('categories', filter);

  @override
  Future<List<MerchandiseLookup>> financialPlans(String filter) =>
      _lookup('financial-plans', filter);

  @override
  Future<List<MerchandiseLookup>> brands(String filter) =>
      _lookup('brands', filter);

  @override
  Future<List<MerchandiseLookup>> measures(String filter) =>
      _lookup('measures', filter);

  @override
  Future<List<MerchandiseLookup>> packages(String filter) =>
      _lookup('packages', filter);

  @override
  Future<MerchandiseLookup> createBrand(String description) =>
      _create('brands', description, null, sendAbbreviation: false);

  @override
  Future<MerchandiseLookup> createMeasure(
          String description, String abbreviation) =>
      _create('measures', description, abbreviation);

  @override
  Future<MerchandiseLookup> createPackage(
          String description, String? abbreviation) =>
      _create('packages', description, abbreviation);
}
